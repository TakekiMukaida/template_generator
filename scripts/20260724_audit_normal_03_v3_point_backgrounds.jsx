/* Audit normal-03 point text, fixed white backgrounds, and the adjacent blue band. */
(function (invocationArguments) {
  function parseJson(text) {
    var cleaned = String(text || "").replace(/^\uFEFF/, "");
    if (typeof JSON !== "undefined" && JSON.parse) return JSON.parse(cleaned);
    return eval("(" + cleaned + ")");
  }

  function escapeJson(text) {
    return String(text)
      .replace(/\\/g, "\\\\")
      .replace(/"/g, '\\"')
      .replace(/\r/g, "\\r")
      .replace(/\n/g, "\\n")
      .replace(/\t/g, "\\t");
  }

  function stringify(value) {
    if (value === null || value === undefined) return "null";
    if (typeof value === "string") return '"' + escapeJson(value) + '"';
    if (typeof value === "number") return isFinite(value) ? String(value) : "null";
    if (typeof value === "boolean") return value ? "true" : "false";
    if (value instanceof Array) {
      var values = [];
      for (var arrayIndex = 0; arrayIndex < value.length; arrayIndex++) {
        values.push(stringify(value[arrayIndex]));
      }
      return "[" + values.join(",") + "]";
    }
    var entries = [];
    for (var key in value) {
      if (value.hasOwnProperty(key)) {
        entries.push(stringify(key) + ":" + stringify(value[key]));
      }
    }
    return "{" + entries.join(",") + "}";
  }

  function readJson(file) {
    file.encoding = "UTF-8";
    if (!file.open("r")) throw new Error("Cannot open JSON: " + file.fsName);
    var payload = parseJson(file.read());
    file.close();
    return payload;
  }

  function writeJson(file, payload) {
    if (!file.parent.exists && !file.parent.create()) {
      throw new Error("Cannot create output directory: " + file.parent.fsName);
    }
    file.encoding = "UTF-8";
    if (!file.open("w")) throw new Error("Cannot write JSON: " + file.fsName);
    file.write(stringify(payload));
    file.close();
  }

  function resolvePath(value, baseFolder) {
    var raw = String(value || "");
    if (/^(\/|[A-Za-z]:[\\\/])/.test(raw)) return raw;
    return baseFolder.fsName + "/" + raw.replace(/^\.\//, "");
  }

  function round(value) {
    return Math.round(Number(value) * 1000) / 1000;
  }

  function boundsRecord(values) {
    return {
      left: round(values[0]),
      top: round(values[1]),
      right: round(values[2]),
      bottom: round(values[3]),
      width: round(values[2] - values[0]),
      height: round(values[1] - values[3])
    };
  }

  function close(actual, expected, tolerance) {
    return Math.abs(Number(actual) - Number(expected)) <= Number(tolerance);
  }

  function namedPathItems(documentRef, name) {
    var matches = [];
    for (var index = 0; index < documentRef.pathItems.length; index++) {
      if (String(documentRef.pathItems[index].name || "") === String(name)) {
        matches.push(documentRef.pathItems[index]);
      }
    }
    return matches;
  }

  function namedTextFrames(documentRef, name) {
    var matches = [];
    for (var index = 0; index < documentRef.textFrames.length; index++) {
      if (String(documentRef.textFrames[index].name || "") === String(name)) {
        matches.push(documentRef.textFrames[index]);
      }
    }
    return matches;
  }

  if (!invocationArguments || !invocationArguments.length) {
    throw new Error("Config path is required");
  }
  var configFile = new File(String(invocationArguments[0]));
  var config = readJson(configFile);
  var inputFile = new File(resolvePath(config.inputAi, configFile.parent));
  var contractFile = new File(resolvePath(config.contractJson, configFile.parent));
  var outputFile = new File(resolvePath(config.outputJson, configFile.parent));
    var contract = readJson(contractFile);
    var pointContract = contract.pointHighlights;
    var sourceParityMode = Boolean(contract.sourceParityMode);
    var documentRef = null;
  var issues = [];
  var records = [];
  try {
    documentRef = app.open(inputFile);
    var bandCandidates = [];
    for (var pathIndex = 0; pathIndex < documentRef.pathItems.length; pathIndex++) {
      var pathItem = documentRef.pathItems[pathIndex];
      var pathBounds;
      try {
        pathBounds = boundsRecord(pathItem.visibleBounds);
        if (
          pathItem.filled &&
          pathBounds.width > 600 &&
          close(pathBounds.top, pointContract.blueBandTop, 0.1)
        ) {
          bandCandidates.push(pathItem);
        }
      } catch (_) {}
    }
    if (bandCandidates.length !== 1) {
      issues.push("blue band candidate count=" + bandCandidates.length);
    }
    var blueBand = bandCandidates.length === 1 ?
      boundsRecord(bandCandidates[0].visibleBounds) : null;

    for (var itemIndex = 0; itemIndex < pointContract.items.length; itemIndex++) {
      var expected = pointContract.items[itemIndex];
      var backgrounds = namedPathItems(
        documentRef,
        expected.fixedBackgroundName
      );
      var textFrames = namedTextFrames(documentRef, expected.targetName);
      var logicalBounds = namedPathItems(documentRef, expected.targetName);
      if (backgrounds.length !== 1) {
        issues.push(
          expected.fixedBackgroundName + " count=" + backgrounds.length
        );
      }
      if (textFrames.length !== 1) {
        issues.push(expected.targetName + " TextFrame count=" + textFrames.length);
      }
      if (logicalBounds.length !== 1) {
        issues.push(expected.targetName + " logical bounds count=" + logicalBounds.length);
      }
      if (
        backgrounds.length !== 1 ||
        textFrames.length !== 1 ||
        logicalBounds.length !== 1
      ) {
        continue;
      }

      var backgroundBounds = boundsRecord(backgrounds[0].visibleBounds);
      var targetBounds = boundsRecord(logicalBounds[0].visibleBounds);
      var textVisibleBounds = boundsRecord(textFrames[0].visibleBounds);
      var declared = expected.visibleBounds;
      var dimensions = ["left", "top", "right", "bottom"];
      for (var dimensionIndex = 0; dimensionIndex < dimensions.length; dimensionIndex++) {
        var dimension = dimensions[dimensionIndex];
        if (!close(backgroundBounds[dimension], declared[dimension], 0.1)) {
          issues.push(
            expected.fixedBackgroundName + " " + dimension + "=" +
              backgroundBounds[dimension] + " expected=" + declared[dimension]
          );
        }
      }
      var containsLogicalBounds =
        backgroundBounds.left <= targetBounds.left &&
        backgroundBounds.top >= targetBounds.top &&
        backgroundBounds.right >= targetBounds.right &&
        backgroundBounds.bottom <= targetBounds.bottom;
      var sourceParityTextMatches = null;
      if (sourceParityMode) {
        var sourceTextBounds = expected.sourceTextVisibleBounds;
        var sourceTolerance = Number(
          pointContract.sourceReferenceVisibleBoundsTolerancePt || 0.1
        );
        sourceParityTextMatches = Boolean(sourceTextBounds);
        if (!sourceTextBounds) {
          issues.push(expected.targetName + " sourceTextVisibleBounds is missing");
        } else {
          for (
            var sourceDimensionIndex = 0;
            sourceDimensionIndex < dimensions.length;
            sourceDimensionIndex++
          ) {
            var sourceDimension = dimensions[sourceDimensionIndex];
            if (!close(
              textVisibleBounds[sourceDimension],
              sourceTextBounds[sourceDimension],
              sourceTolerance
            )) {
              sourceParityTextMatches = false;
              issues.push(
                expected.targetName + " text " + sourceDimension + "=" +
                  textVisibleBounds[sourceDimension] + " expected=" +
                  sourceTextBounds[sourceDimension]
              );
            }
          }
        }
      } else if (!containsLogicalBounds) {
        issues.push(expected.fixedBackgroundName + " does not contain logical bounds");
      }
      var bottomPadding = targetBounds.bottom - backgroundBounds.bottom;
      if (
        !sourceParityMode &&
        bottomPadding < pointContract.minimumBottomPaddingPt
      ) {
        issues.push(
          expected.fixedBackgroundName + " bottom padding=" + round(bottomPadding)
        );
      }
      var bandClearance = blueBand ?
        backgroundBounds.bottom - blueBand.top : null;
      if (
        bandClearance !== null &&
        bandClearance < pointContract.minimumBandClearancePt
      ) {
        issues.push(
          expected.fixedBackgroundName + " band clearance=" + round(bandClearance)
        );
      }
      records.push({
        targetName: expected.targetName,
        fixedBackgroundName: expected.fixedBackgroundName,
        backgroundBounds: backgroundBounds,
        logicalBounds: targetBounds,
        textVisibleBounds: textVisibleBounds,
        containsLogicalBounds: containsLogicalBounds,
        sourceParityTextMatches: sourceParityTextMatches,
        bottomPaddingPt: round(bottomPadding),
        bandClearancePt: round(bandClearance)
      });
    }

    writeJson(outputFile, {
      schemaVersion: 1,
      status: issues.length ? "fail" : "pass",
      inputAi: inputFile.fsName,
      contractJson: contractFile.fsName,
      blueBand: blueBand,
      items: records,
      issues: issues
    });
    return "point background audit=" + (issues.length ? "fail" : "pass") +
      " issues=" + issues.length;
  } finally {
    try {
      if (documentRef) documentRef.close(SaveOptions.DONOTSAVECHANGES);
    } catch (_) {}
  }
}(arguments));
