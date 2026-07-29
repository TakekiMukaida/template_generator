/*
 * gracevista-5 2026.07.29.1を凍結predecessorから新規生成する。
 * bus 3枠と4件目selling pointをgeneric extension exact keyへ改名し、
 * debug/library/slot layerをhidden + nonprintingにする。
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

  function renameExactPair(documentRef, oldName, newName) {
    var frame = findUniqueTextFrame(documentRef, oldName, "テキスト");
    var bound = findUniquePathItem(documentRef, oldName, "__text_bounds_debug__");
    if (
      countNamed(documentRef.textFrames, newName) !== 0 ||
      countNamed(documentRef.pathItems, newName) !== 0
    ) {
      throw new Error("Refusing duplicate target rename: " + newName);
    }
    var before = {
      contents: String(frame.contents || ""),
      frameBounds: boundsRecord(frame.visibleBounds),
      logicalBounds: boundsRecord(bound.geometricBounds)
    };
    frame.name = newName;
    bound.name = newName;
    return before;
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

    var renames = {
      bus_ride_time_display: renameExactPair(
        documentRef,
        "primary_access_time",
        "bus_ride_time_display"
      ),
      bus_stop_quoted: renameExactPair(
        documentRef,
        "secondary_station_name",
        "bus_stop_quoted"
      ),
      bus_stop_walking_time: renameExactPair(
        documentRef,
        "secondary_walking_time",
        "bus_stop_walking_time"
      ),
      additional_selling_point_4: renameExactPair(
        documentRef,
        "extra_point",
        "additional_selling_point_4"
      )
    };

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

    saveAi(documentRef, outputFile);
    documentRef.close(SaveOptions.DONOTSAVECHANGES);
    documentRef = null;

    reopenedDocument = app.open(outputFile);
    var renamedNames = [
      "bus_ride_time_display",
      "bus_stop_quoted",
      "bus_stop_walking_time",
      "additional_selling_point_4"
    ];
    var oldNames = [
      "primary_access_time",
      "secondary_station_name",
      "secondary_walking_time",
      "extra_point"
    ];
    var reopenedTargets = {};
    for (var targetIndex = 0; targetIndex < renamedNames.length; targetIndex++) {
      var targetName = renamedNames[targetIndex];
      var targetFrame = findUniqueTextFrame(reopenedDocument, targetName, "テキスト");
      var targetBound = findUniquePathItem(
        reopenedDocument,
        targetName,
        "__text_bounds_debug__"
      );
      reopenedTargets[targetName] = {
        contents: String(targetFrame.contents || ""),
        frameBounds: boundsRecord(targetFrame.visibleBounds),
        logicalBounds: boundsRecord(targetBound.geometricBounds)
      };
      if (countNamed(reopenedDocument.textFrames, oldNames[targetIndex]) !== 0) {
        throw new Error("Old text target remains: " + oldNames[targetIndex]);
      }
      if (countNamed(reopenedDocument.pathItems, oldNames[targetIndex]) !== 0) {
        throw new Error("Old logical bound remains: " + oldNames[targetIndex]);
      }
    }

    var reopenedLayerFlags = {};
    for (var layerIndex = 0; layerIndex < hiddenLayers.length; layerIndex++) {
      var reopenedLayer = findUniqueLayer(reopenedDocument, hiddenLayers[layerIndex]);
      reopenedLayerFlags[hiddenLayers[layerIndex]] = {
        visible: Boolean(reopenedLayer.visible),
        printable: Boolean(reopenedLayer.printable)
      };
      if (reopenedLayer.visible || reopenedLayer.printable) {
        throw new Error("Hidden layer reopened visible or printable: " + hiddenLayers[layerIndex]);
      }
    }

    var report = {
      status: "pass",
      inputAi: inputFile.fsName,
      outputAi: outputFile.fsName,
      inputSaved: false,
      saveCount: 1,
      closedAfterSave: true,
      reopened: true,
      renames: renames,
      reopenedTargets: reopenedTargets,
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
