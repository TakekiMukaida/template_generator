/* normal-03の間取り表示を、専有面積の固定ラベルと重ならない安全域へ収める。 */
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
      if (value.hasOwnProperty(key)) parts.push(stringify(key) + ":" + stringify(value[key]));
    }
    return "{" + parts.join(",") + "}";
  }

  function readJson(file) {
    file.encoding = "UTF-8";
    if (!file.open("r")) throw new Error("Cannot open config: " + file.fsName);
    var payload = parseJson(file.read());
    file.close();
    return payload;
  }

  function writeJson(file, payload) {
    if (!file.parent.exists && !file.parent.create()) {
      throw new Error("Cannot create report folder: " + file.parent.fsName);
    }
    file.encoding = "UTF-8";
    if (!file.open("w")) throw new Error("Cannot open report: " + file.fsName);
    file.write(stringify(payload));
    file.write("\n");
    file.close();
  }

  function resolvePath(value, baseFolder) {
    var raw = String(value || "");
    if (/^(\/|[A-Za-z]:[\\\/])/.test(raw)) return raw;
    return baseFolder.fsName + "/" + raw.replace(/^\.\//, "");
  }

  function boundsRecord(item) {
    var bounds = item.geometricBounds;
    return {
      left: Number(bounds[0]),
      top: Number(bounds[1]),
      right: Number(bounds[2]),
      bottom: Number(bounds[3]),
      width: Number(bounds[2]) - Number(bounds[0]),
      height: Number(bounds[1]) - Number(bounds[3])
    };
  }

  function near(left, right, tolerance) {
    return Math.abs(Number(left) - Number(right)) <= Number(tolerance);
  }

  function boundsMatch(item, expected, tolerance) {
    var actual = boundsRecord(item);
    return near(actual.left, expected.left, tolerance) &&
      near(actual.top, expected.top, tolerance) &&
      near(actual.right, expected.right, tolerance) &&
      near(actual.bottom, expected.bottom, tolerance);
  }

  function findRootLayer(documentRef, name) {
    var matches = [];
    for (var index = 0; index < documentRef.layers.length; index++) {
      if (String(documentRef.layers[index].name || "") === String(name)) {
        matches.push(documentRef.layers[index]);
      }
    }
    if (matches.length !== 1) {
      throw new Error("Expected one root layer " + name + ", found " + matches.length);
    }
    return matches[0];
  }

  function findDirectPath(layer, name) {
    var matches = [];
    for (var index = 0; index < layer.pathItems.length; index++) {
      var path = layer.pathItems[index];
      if (path.parent === layer && String(path.name || "") === String(name)) matches.push(path);
    }
    if (matches.length !== 1) {
      throw new Error("Expected one direct path " + name + ", found " + matches.length);
    }
    return matches[0];
  }

  function findTextFrame(documentRef, name) {
    var matches = [];
    for (var index = 0; index < documentRef.textFrames.length; index++) {
      if (String(documentRef.textFrames[index].name || "") === String(name)) {
        matches.push(documentRef.textFrames[index]);
      }
    }
    if (matches.length !== 1) {
      throw new Error("Expected one TextFrame " + name + ", found " + matches.length);
    }
    return matches[0];
  }

  function findTopLevelGroupByBounds(layer, expected, tolerance) {
    var matches = [];
    for (var index = 0; index < layer.groupItems.length; index++) {
      var group = layer.groupItems[index];
      if (group.parent === layer && boundsMatch(group, expected, tolerance)) matches.push(group);
    }
    if (matches.length !== 1) {
      throw new Error("Expected one fixed-label group, found " + matches.length);
    }
    return matches[0];
  }

  function findDirectPathByBounds(layer, expected, tolerance) {
    var matches = [];
    for (var index = 0; index < layer.pathItems.length; index++) {
      var path = layer.pathItems[index];
      if (path.parent === layer && boundsMatch(path, expected, tolerance)) matches.push(path);
    }
    if (matches.length !== 1) {
      throw new Error("Expected one fixed separator path, found " + matches.length);
    }
    return matches[0];
  }

  function transformRecord(frame) {
    var attrs = frame.textRange.characters[0].characterAttributes;
    return {
      horizontalScale: Number(attrs.horizontalScale),
      verticalScale: Number(attrs.verticalScale),
      baselineShift: Number(attrs.baselineShift)
    };
  }

  if (!invocationArguments || !invocationArguments.length) {
    throw new Error("Config path is required");
  }
  var configFile = new File(String(invocationArguments[0]));
  var config = readJson(configFile);
  var inputFile = new File(resolvePath(config.inputAi, configFile.parent));
  var outputFile = new File(resolvePath(config.outputAi, configFile.parent));
  var reportFile = new File(resolvePath(config.reportJson, configFile.parent));
  if (!inputFile.exists) throw new Error("Input AI not found: " + inputFile.fsName);
  if (outputFile.exists) throw new Error("Refusing to overwrite output AI: " + outputFile.fsName);

  var previousLevel = app.userInteractionLevel;
  var previousDialogs = app.displayDialogs;
  var documentRef = null;
  var report = {
    status: "fail",
    inputAi: inputFile.fsName,
    outputAi: outputFile.fsName,
    targetName: String(config.targetName),
    beforeBounds: null,
    afterBounds: null,
    beforeTransform: null,
    afterTransform: null,
    fixedLabel: null,
    fixedSeparator: null
  };
  try {
    app.userInteractionLevel = UserInteractionLevel.DONTDISPLAYALERTS;
    app.displayDialogs = DialogModes.NO;
    if (config.useOpenDocument === true) {
      if (app.documents.length !== 1) {
        throw new Error("Expected one open Illustrator document, found " + app.documents.length);
      }
      documentRef = app.activeDocument;
      if (String(documentRef.fullName.fsName) !== String(inputFile.fsName)) {
        throw new Error(
          "Open document mismatch: expected=" + inputFile.fsName +
          " actual=" + documentRef.fullName.fsName
        );
      }
    } else {
      documentRef = app.open(inputFile);
    }

    var boundsLayer = findRootLayer(documentRef, String(config.boundsLayer));
    boundsLayer.locked = false;
    boundsLayer.visible = true;
    var existingPath = findDirectPath(boundsLayer, String(config.targetName));
    existingPath.locked = false;
    existingPath.hidden = false;
    report.beforeBounds = boundsRecord(existingPath);
    existingPath.remove();

    var target = config.targetBounds;
    var replacement = boundsLayer.pathItems.rectangle(
      Number(target.top),
      Number(target.left),
      Number(target.right) - Number(target.left),
      Number(target.top) - Number(target.bottom)
    );
    replacement.name = String(config.targetName);
    replacement.note = String(config.targetNote);
    replacement.closed = true;
    replacement.clipping = false;
    replacement.guides = false;
    replacement.filled = false;
    replacement.stroked = false;
    replacement.opacity = 100;
    replacement.locked = false;
    replacement.hidden = false;
    report.afterBounds = boundsRecord(replacement);

    var sourceFrame = findTextFrame(documentRef, String(config.targetName));
    report.beforeTransform = transformRecord(sourceFrame);
    var frameAttributes = sourceFrame.textRange.characterAttributes;
    frameAttributes.horizontalScale = Number(config.horizontalScale);
    frameAttributes.verticalScale = Number(config.verticalScale);
    frameAttributes.baselineShift = 0;
    for (var characterIndex = 0;
         characterIndex < sourceFrame.textRange.characters.length;
         characterIndex++) {
      var characterAttributes =
        sourceFrame.textRange.characters[characterIndex].characterAttributes;
      characterAttributes.horizontalScale = Number(config.horizontalScale);
      characterAttributes.verticalScale = Number(config.verticalScale);
      characterAttributes.baselineShift = 0;
    }
    report.afterTransform = transformRecord(sourceFrame);

    var textLayer = findRootLayer(documentRef, String(config.textLayer));
    textLayer.locked = false;
    textLayer.visible = true;
    var fixedLabel = findTopLevelGroupByBounds(
      textLayer,
      config.fixedLabelBounds,
      Number(config.matchTolerance)
    );
    fixedLabel.name = String(config.fixedLabelName);
    report.fixedLabel = {
      name: String(fixedLabel.name),
      bounds: boundsRecord(fixedLabel)
    };
    var fixedSeparator = findDirectPathByBounds(
      textLayer,
      config.fixedSeparatorBounds,
      Number(config.matchTolerance)
    );
    fixedSeparator.name = String(config.fixedSeparatorName);
    report.fixedSeparator = {
      name: String(fixedSeparator.name),
      bounds: boundsRecord(fixedSeparator)
    };

    boundsLayer.printable = false;
    boundsLayer.visible = false;
    var saveOptions = new IllustratorSaveOptions();
    saveOptions.pdfCompatible = true;
    saveOptions.compressed = true;
    documentRef.saveAs(outputFile, saveOptions);
    report.status = "pass";
    writeJson(reportFile, report);
    documentRef.close(SaveOptions.DONOTSAVECHANGES);
    documentRef = null;
    return "normal-03 room_type clearance=pass output=" + outputFile.fsName;
  } catch (error) {
    report.error = String(error && error.message ? error.message : error);
    try { writeJson(reportFile, report); } catch (_) {}
    throw error;
  } finally {
    if (documentRef) {
      try { documentRef.close(SaveOptions.DONOTSAVECHANGES); } catch (_) {}
    }
    app.userInteractionLevel = previousLevel;
    app.displayDialogs = previousDialogs;
  }
}(arguments));
