/*
 * gracevista-4 2026.07.29.1を凍結predecessorから新規生成する。
 * bus表示をgeneric extension exact keyへ改名し、life_information_fullを
 * canonical name/distance 2 frameとfixed bulletへsource-faithfulに分割する。
 */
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

  function findUniqueTextFrame(documentRef, name, expectedLayerPath) {
    var matches = [];
    for (var index = 0; index < documentRef.textFrames.length; index++) {
      var frame = documentRef.textFrames[index];
      if (
        String(frame.name || "") === String(name) &&
        layerPath(frame) === expectedLayerPath
      ) matches.push(frame);
    }
    if (matches.length !== 1) {
      throw new Error(
        "Expected one TextFrame " + expectedLayerPath + "/" + name +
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
        String(path.name || "") === String(name) &&
        layerPath(path) === expectedLayerPath
      ) matches.push(path);
    }
    if (matches.length !== 1) {
      throw new Error(
        "Expected one PathItem " + expectedLayerPath + "/" + name +
        ", found " + matches.length
      );
    }
    return matches[0];
  }

  function findUniqueLayer(documentRef, name) {
    var matches = [];
    for (var index = 0; index < documentRef.layers.length; index++) {
      if (String(documentRef.layers[index].name || "") === String(name)) {
        matches.push(documentRef.layers[index]);
      }
    }
    if (matches.length !== 1) {
      throw new Error("Expected one top layer " + name + ", found " + matches.length);
    }
    return matches[0];
  }

  function countNamed(collection, name) {
    var count = 0;
    for (var index = 0; index < collection.length; index++) {
      if (String(collection[index].name || "") === String(name)) count++;
    }
    return count;
  }

  function splitSourceLines(contents) {
    var rawLines = String(contents || "").replace(/\r\n/g, "\n")
      .replace(/\r/g, "\n").split("\n");
    var lines = [];
    for (var index = 0; index < rawLines.length; index++) {
      if (rawLines[index] !== "") lines.push(rawLines[index]);
    }
    if (lines.length !== 8) {
      throw new Error("Expected eight interleaved life-information lines, found " + lines.length);
    }
    var names = [];
    var distances = [];
    for (var lineIndex = 0; lineIndex < lines.length; lineIndex += 2) {
      if (!/^\s*\u25A0\s+/.test(lines[lineIndex])) {
        throw new Error("Expected fixed square bullet at source line " + lineIndex);
      }
      names.push(lines[lineIndex].replace(/^\s*\u25A0\s+/, ""));
      distances.push(lines[lineIndex + 1].replace(/^\s+/, ""));
    }
    return {names: names, distances: distances};
  }

  function repeatText(value, count) {
    var values = [];
    for (var index = 0; index < count; index++) values.push(value);
    return values;
  }

  function setDoubleLeading(frame, leading) {
    frame.textRange.characterAttributes.autoLeading = false;
    frame.textRange.characterAttributes.leading = leading * 2;
  }

  function setPointPosition(frame, x, y) {
    frame.position = [Number(x), Number(y)];
  }

  function renameExactPair(documentRef, oldName, newName) {
    var frame = findUniqueTextFrame(documentRef, oldName, "テキスト");
    var bound = findUniquePathItem(
      documentRef,
      oldName,
      "__text_bounds_debug__"
    );
    if (
      countNamed(documentRef.textFrames, newName) !== 0 ||
      countNamed(documentRef.pathItems, newName) !== 0
    ) {
      throw new Error("Refusing duplicate target rename: " + newName);
    }
    frame.name = newName;
    bound.name = newName;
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
  if (!inputFile.exists) throw new Error("Input AI not found: " + inputFile.fsName);
  if (outputFile.exists) {
    throw new Error("Refusing to overwrite output AI: " + outputFile.fsName);
  }

  var previousLevel = app.userInteractionLevel;
  var documentRef = null;
  var reopenedDocument = null;
  try {
    app.userInteractionLevel = UserInteractionLevel.DONTDISPLAYALERTS;
    documentRef = app.open(inputFile);

    renameExactPair(
      documentRef,
      "primary_access_time",
      "bus_ride_time_display"
    );
    renameExactPair(
      documentRef,
      "secondary_station_name",
      "bus_stop_quoted"
    );
    renameExactPair(
      documentRef,
      "secondary_walking_time",
      "bus_stop_walking_time"
    );

    var sourceFrame = findUniqueTextFrame(
      documentRef,
      "life_information_full",
      "テキスト"
    );
    if (String(sourceFrame.kind) !== "TextType.POINTTEXT") {
      throw new Error("life_information_full must be point text");
    }
    var sourceBound = findUniquePathItem(
      documentRef,
      "life_information_full",
      "__text_bounds_debug__"
    );
    var sourceLines = splitSourceLines(sourceFrame.contents);
    var sourcePosition = [Number(sourceFrame.position[0]), Number(sourceFrame.position[1])];
    var sourceLeading = Number(sourceFrame.textRange.characterAttributes.leading);
    if (!isFinite(sourceLeading) || sourceLeading <= 0) {
      sourceLeading = Number(sourceFrame.textRange.characterAttributes.size) * 1.2;
    }
    var nameOffsetX = Number(config.nameOffsetXPt);
    var distanceOffsetX = Number(config.distanceOffsetXPt);

    var bulletFrame = sourceFrame.duplicate();
    bulletFrame.name = "life_information_bullets_fixed";
    bulletFrame.contents = repeatText("\u25A0", sourceLines.names.length).join("\r");
    setDoubleLeading(bulletFrame, sourceLeading);
    setPointPosition(bulletFrame, sourcePosition[0], sourcePosition[1]);

    var nameFrame = sourceFrame.duplicate();
    nameFrame.name = "life_information_name";
    nameFrame.contents = sourceLines.names.join("\r");
    setDoubleLeading(nameFrame, sourceLeading);
    setPointPosition(
      nameFrame,
      sourcePosition[0] + nameOffsetX,
      sourcePosition[1]
    );

    var distanceFrame = sourceFrame.duplicate();
    distanceFrame.name = "life_information_distance";
    distanceFrame.contents = sourceLines.distances.join("\r");
    setDoubleLeading(distanceFrame, sourceLeading);
    setPointPosition(
      distanceFrame,
      sourcePosition[0] + distanceOffsetX,
      sourcePosition[1] - sourceLeading
    );

    var nameBound = sourceBound.duplicate();
    nameBound.name = "life_information_name";
    var distanceBound = sourceBound.duplicate();
    distanceBound.name = "life_information_distance";

    sourceFrame.remove();
    sourceBound.remove();

    var hiddenLayers = [
      "__text_bounds_debug__",
      "__plan_bounds_debug__",
      "__equipment_library__",
      "__equipment_slots__"
    ];
    for (var hiddenIndex = 0; hiddenIndex < hiddenLayers.length; hiddenIndex++) {
      var hiddenLayer = findUniqueLayer(documentRef, hiddenLayers[hiddenIndex]);
      hiddenLayer.visible = false;
      hiddenLayer.printable = false;
    }

    if (countNamed(documentRef.textFrames, "life_information_full") !== 0) {
      throw new Error("life_information_full TextFrame remains");
    }
    if (countNamed(documentRef.pathItems, "life_information_full") !== 0) {
      throw new Error("life_information_full bound remains");
    }

    saveAi(documentRef, outputFile);
    documentRef.close(SaveOptions.DONOTSAVECHANGES);
    documentRef = null;

    reopenedDocument = app.open(outputFile);
    var expectedTextNames = [
      "bus_ride_time_display",
      "bus_stop_quoted",
      "bus_stop_walking_time",
      "life_information_name",
      "life_information_distance",
      "life_information_bullets_fixed"
    ];
    var reopenedFrames = {};
    for (var expectedIndex = 0; expectedIndex < expectedTextNames.length; expectedIndex++) {
      var expectedName = expectedTextNames[expectedIndex];
      var expectedFrame = findUniqueTextFrame(
        reopenedDocument,
        expectedName,
        "テキスト"
      );
      reopenedFrames[expectedName] = {
        contents: String(expectedFrame.contents || ""),
        layerPath: layerPath(expectedFrame),
        bounds: boundsRecord(expectedFrame.visibleBounds)
      };
    }
    var reopenedBounds = {};
    var dynamicNames = [
      "bus_ride_time_display",
      "bus_stop_quoted",
      "bus_stop_walking_time",
      "life_information_name",
      "life_information_distance"
    ];
    for (var boundIndex = 0; boundIndex < dynamicNames.length; boundIndex++) {
      var dynamicName = dynamicNames[boundIndex];
      reopenedBounds[dynamicName] = boundsRecord(
        findUniquePathItem(
          reopenedDocument,
          dynamicName,
          "__text_bounds_debug__"
        ).geometricBounds
      );
    }
    var reopenedLayerFlags = {};
    for (var layerIndex = 0; layerIndex < hiddenLayers.length; layerIndex++) {
      var reopenedLayer = findUniqueLayer(reopenedDocument, hiddenLayers[layerIndex]);
      reopenedLayerFlags[hiddenLayers[layerIndex]] = {
        visible: Boolean(reopenedLayer.visible),
        printable: Boolean(reopenedLayer.printable)
      };
    }
    var report = {
      status: "pass",
      inputAi: inputFile.fsName,
      outputAi: outputFile.fsName,
      inputSaved: false,
      saveCount: 1,
      reopened: true,
      sourceLeadingPt: roundNumber(sourceLeading),
      doubleLeadingPt: roundNumber(sourceLeading * 2),
      verticalOffsetPt: roundNumber(sourceLeading),
      fixedBulletCount: sourceLines.names.length,
      sourceLines: sourceLines,
      reopenedFrames: reopenedFrames,
      reopenedBounds: reopenedBounds,
      reopenedLayerFlags: reopenedLayerFlags
    };
    writeJson(reportFile, report);
    reopenedDocument.close(SaveOptions.DONOTSAVECHANGES);
    reopenedDocument = null;
    return reportFile.fsName;
  } finally {
    if (documentRef) {
      try { documentRef.close(SaveOptions.DONOTSAVECHANGES); } catch (_) {}
    }
    if (reopenedDocument) {
      try { reopenedDocument.close(SaveOptions.DONOTSAVECHANGES); } catch (_) {}
    }
    try { app.userInteractionLevel = previousLevel; } catch (_) {}
  }
}(arguments));
