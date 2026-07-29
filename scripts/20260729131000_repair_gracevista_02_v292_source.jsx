/*
 * gracevista-2 2026.07.29.2を凍結predecessorから新規生成する。
 * 入力AIは保存せず、固定マーカー3個の除去とpoint2 tracking=0だけを行う。
 */
(function (invocationArguments) {
  if (typeof DialogModes === "undefined") { var DialogModes = { NO: 3 }; }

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
      var entries = [];
      for (var index = 0; index < value.length; index++) {
        entries.push(stringify(value[index]));
      }
      return "[" + entries.join(",") + "]";
    }
    var parts = [];
    for (var key in value) {
      if (value.hasOwnProperty(key)) {
        parts.push(stringify(key) + ":" + stringify(value[key]));
      }
    }
    return "{" + parts.join(",") + "}";
  }

  function readJson(file) {
    file.encoding = "UTF-8";
    if (!file.open("r")) throw new Error("Cannot open config: " + file.fsName);
    var result = parseJson(file.read());
    file.close();
    return result;
  }

  function writeJson(file, payload) {
    if (!file.parent.exists && !file.parent.create()) {
      throw new Error("Cannot create report folder: " + file.parent.fsName);
    }
    file.encoding = "UTF-8";
    if (!file.open("w")) throw new Error("Cannot write report: " + file.fsName);
    file.write(stringify(payload));
    file.close();
  }

  function resolvePath(value, baseFolder) {
    var raw = String(value || "");
    if (/^(\/|[A-Za-z]:[\\\/])/.test(raw)) return raw;
    return baseFolder.fsName + "/" + raw.replace(/^\.\//, "");
  }

  function roundNumber(value) {
    var number = Number(value);
    return isFinite(number) ? Math.round(number * 1000) / 1000 : null;
  }

  function boundsRecord(bounds) {
    return {
      left: roundNumber(bounds[0]),
      top: roundNumber(bounds[1]),
      right: roundNumber(bounds[2]),
      bottom: roundNumber(bounds[3]),
      width: roundNumber(Number(bounds[2]) - Number(bounds[0])),
      height: roundNumber(Number(bounds[1]) - Number(bounds[3]))
    };
  }

  function layerPath(item) {
    var names = [];
    var current = item.parent;
    while (current && current.typename !== "Document") {
      if (current.typename === "Layer") names.unshift(String(current.name || ""));
      current = current.parent;
    }
    return names.join("/");
  }

  function near(left, right, tolerance) {
    return Math.abs(Number(left) - Number(right)) <= tolerance;
  }

  function matchesMarker(path, markerCenters, tolerance) {
    if (
      layerPath(path) !== "テキスト" ||
      path.pathPoints.length !== 4 ||
      !path.filled ||
      path.stroked
    ) return false;
    var bounds = path.visibleBounds;
    var width = Number(bounds[2]) - Number(bounds[0]);
    var height = Number(bounds[1]) - Number(bounds[3]);
    if (!near(width, 7.297, tolerance) || !near(height, 7.296, tolerance)) {
      return false;
    }
    var centerX = (Number(bounds[0]) + Number(bounds[2])) / 2;
    var centerY = (Number(bounds[1]) + Number(bounds[3])) / 2;
    for (var index = 0; index < markerCenters.length; index++) {
      if (
        near(centerX, Number(markerCenters[index].x), tolerance) &&
        near(centerY, Number(markerCenters[index].y), tolerance)
      ) return true;
    }
    return false;
  }

  function findUniqueTextFrame(documentRef, name, expectedLayerPath) {
    var matches = [];
    for (var index = 0; index < documentRef.textFrames.length; index++) {
      var frame = documentRef.textFrames[index];
      if (
        String(frame.name || "") === name &&
        layerPath(frame) === expectedLayerPath
      ) matches.push(frame);
    }
    if (matches.length !== 1) {
      throw new Error(
        "Expected one text frame " + expectedLayerPath + "/" + name +
        ", found " + matches.length
      );
    }
    return matches[0];
  }

  function findUniquePathItem(documentRef, name, expectedLayerPath) {
    var matches = [];
    for (var index = 0; index < documentRef.pathItems.length; index++) {
      var path = documentRef.pathItems[index];
      if (
        String(path.name || "") === name &&
        layerPath(path) === expectedLayerPath
      ) matches.push(path);
    }
    if (matches.length !== 1) {
      throw new Error(
        "Expected one path item " + expectedLayerPath + "/" + name +
        ", found " + matches.length
      );
    }
    return matches[0];
  }

  function unlockAndRemove(item) {
    try { item.layer.locked = false; } catch (_) {}
    try { item.layer.visible = true; } catch (_) {}
    try { item.locked = false; } catch (_) {}
    try { item.hidden = false; } catch (_) {}
    item.remove();
  }

  function saveAi(documentRef, outputFile) {
    if (outputFile.exists) {
      throw new Error("Refusing to overwrite output AI: " + outputFile.fsName);
    }
    if (!outputFile.parent.exists && !outputFile.parent.create()) {
      throw new Error("Cannot create output folder: " + outputFile.parent.fsName);
    }
    var options = new IllustratorSaveOptions();
    options.pdfCompatible = true;
    options.compressed = true;
    try { options.embedICCProfile = true; } catch (_) {}
    documentRef.saveAs(outputFile, options);
  }

  if (!invocationArguments || !invocationArguments.length) {
    throw new Error("Config path is required");
  }

  var configFile = new File(String(invocationArguments[0]));
  var config = readJson(configFile);
  var inputFile = new File(resolvePath(config.inputAi, configFile.parent));
  var outputFile = new File(resolvePath(config.outputAi, configFile.parent));
  var reportFile = new File(resolvePath(config.reportJson, configFile.parent));
  var markerCenters = config.markerCenters || [];
  var tolerance = Number(config.tolerancePt || 0.2);
  if (!inputFile.exists) throw new Error("Input AI not found: " + inputFile.fsName);
  if (outputFile.exists) {
    throw new Error("Refusing to overwrite output AI: " + outputFile.fsName);
  }
  if (markerCenters.length !== 3) {
    throw new Error("Exactly three marker centers are required");
  }

  var previousLevel = app.userInteractionLevel;
  var documentRef = null;
  try {
    app.userInteractionLevel = UserInteractionLevel.DONTDISPLAYALERTS;
    documentRef = app.open(inputFile);
    var matches = [];
    var pathIndex;
    for (pathIndex = 0; pathIndex < documentRef.pathItems.length; pathIndex++) {
      var path = documentRef.pathItems[pathIndex];
      if (matchesMarker(path, markerCenters, tolerance)) matches.push(path);
    }
    if (matches.length !== 3) {
      throw new Error(
        "Expected three fixed recommendation markers, found " + matches.length
      );
    }

    var removed = [];
    for (pathIndex = matches.length - 1; pathIndex >= 0; pathIndex--) {
      var matchedPath = matches[pathIndex];
      removed.push({
        layerPath: layerPath(matchedPath),
        visibleBounds: boundsRecord(matchedPath.visibleBounds)
      });
      unlockAndRemove(matchedPath);
    }

    var point2Frame = findUniqueTextFrame(documentRef, "point2", "テキスト");
    var point2TrackingBefore = roundNumber(
      point2Frame.textRange.characterAttributes.tracking
    );
    point2Frame.textRange.characterAttributes.tracking = 0;

    var accessTargets = [
      "bus_ride_time_display",
      "bus_stop_quoted",
      "bus_stop_walking_time"
    ];
    for (var accessIndex = 0; accessIndex < accessTargets.length; accessIndex++) {
      findUniqueTextFrame(documentRef, accessTargets[accessIndex], "テキスト");
      findUniquePathItem(
        documentRef,
        accessTargets[accessIndex],
        "__text_bounds_debug__"
      );
    }

    saveAi(documentRef, outputFile);
    writeJson(reportFile, {
      status: "pass",
      inputAi: inputFile.fsName,
      outputAi: outputFile.fsName,
      inputSaved: false,
      removedCount: removed.length,
      removedMarkers: removed,
      replacement: "point text templateValuePattern prefix: ▪ ",
      recommendationTypography: {
        target: "point2",
        trackingBefore: point2TrackingBefore,
        trackingAfter: roundNumber(
          point2Frame.textRange.characterAttributes.tracking
        )
      },
      accessTargetsPreserved: accessTargets
    });
    documentRef.close(SaveOptions.DONOTSAVECHANGES);
    documentRef = null;
    return reportFile.fsName;
  } finally {
    if (documentRef) {
      try { documentRef.close(SaveOptions.DONOTSAVECHANGES); } catch (_) {}
    }
    try { app.userInteractionLevel = previousLevel; } catch (_) {}
  }
}(arguments));
