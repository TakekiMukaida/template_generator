/*
 * gracevista-06 2026.07.30.2を凍結predecessorから1回だけ保存する。
 * 交通3枠の共通top ancestor groupを一体のままexact テキスト層へ移す。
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
    return Math.round(Number(value) * 1000) / 1000;
  }
  function boundsRecord(bounds) {
    return {
      left: roundNumber(bounds[0]),
      top: roundNumber(bounds[1]),
      right: roundNumber(bounds[2]),
      bottom: roundNumber(bounds[3])
    };
  }
  function sameBounds(before, after) {
    var keys = ["left", "top", "right", "bottom"];
    for (var index = 0; index < keys.length; index++) {
      if (Math.abs(before[keys[index]] - after[keys[index]]) > 0.001) return false;
    }
    return true;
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
  function findUniqueLayer(documentRef, name) {
    var matches = [];
    for (var index = 0; index < documentRef.layers.length; index++) {
      if (String(documentRef.layers[index].name || "") === name) {
        matches.push(documentRef.layers[index]);
      }
    }
    if (matches.length !== 1) {
      throw new Error("Expected one top layer " + name + ", found " + matches.length);
    }
    return matches[0];
  }
  function findUniqueFrame(documentRef, name, expectedLayerPath) {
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
        "Expected one frame " + expectedLayerPath + "/" + name +
        ", found " + matches.length
      );
    }
    return matches[0];
  }
  function findUniquePath(documentRef, name, expectedLayerPath) {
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
        "Expected one path " + expectedLayerPath + "/" + name +
        ", found " + matches.length
      );
    }
    return matches[0];
  }
  function countNamed(collection, name) {
    var count = 0;
    for (var index = 0; index < collection.length; index++) {
      if (String(collection[index].name || "") === name) count++;
    }
    return count;
  }
  function topGroup(frame) {
    var current = frame.parent;
    while (current.parent && current.parent.typename !== "Layer") {
      current = current.parent;
    }
    if (current.typename !== "GroupItem") {
      throw new Error("Expected top GroupItem for " + frame.name);
    }
    return current;
  }
  function frameRecord(frame) {
    return {
      contents: String(frame.contents || ""),
      layerPath: layerPath(frame),
      bounds: boundsRecord(frame.visibleBounds)
    };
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
  if (outputFile.exists) throw new Error("Refusing to overwrite output AI");

  var previousLevel = app.userInteractionLevel;
  var documentRef = null;
  var reopenedDocument = null;
  try {
    app.userInteractionLevel = UserInteractionLevel.DONTDISPLAYALERTS;
    documentRef = app.open(inputFile);
    var trafficNames = ["walking_time", "station_name", "route_display"];
    var trafficBefore = {};
    var trafficFrames = [];
    for (var trafficIndex = 0; trafficIndex < trafficNames.length; trafficIndex++) {
      var trafficFrame =
        findUniqueFrame(documentRef, trafficNames[trafficIndex], "間取り");
      trafficFrames.push(trafficFrame);
      trafficBefore[trafficNames[trafficIndex]] = frameRecord(trafficFrame);
    }
    var group = topGroup(trafficFrames[0]);
    for (var groupIndex = 1; groupIndex < trafficFrames.length; groupIndex++) {
      if (
        String(group.uuid || "") !==
        String(topGroup(trafficFrames[groupIndex]).uuid || "")
      ) throw new Error("Traffic frames do not share one top ancestor group");
    }
    var groupBefore = {
      uuid: String(group.uuid || ""),
      bounds: boundsRecord(group.visibleBounds),
      pageItemCount: Number(group.pageItems.length),
      layerPath: layerPath(group)
    };
    group.move(findUniqueLayer(documentRef, "テキスト"), ElementPlacement.PLACEATEND);
    var trafficAfter = {};
    for (var movedIndex = 0; movedIndex < trafficNames.length; movedIndex++) {
      var moved =
        findUniqueFrame(documentRef, trafficNames[movedIndex], "テキスト");
      trafficAfter[trafficNames[movedIndex]] = frameRecord(moved);
      if (
        trafficBefore[trafficNames[movedIndex]].contents !==
          trafficAfter[trafficNames[movedIndex]].contents ||
        !sameBounds(
          trafficBefore[trafficNames[movedIndex]].bounds,
          trafficAfter[trafficNames[movedIndex]].bounds
        )
      ) throw new Error("Traffic frame changed during group move");
    }
    var extraFrame = findUniqueFrame(documentRef, "extra_point", "テキスト");
    var extraBound =
      findUniquePath(documentRef, "extra_point", "__text_bounds_debug__");
    if (
      countNamed(documentRef.textFrames, "additional_selling_point_4") !== 0 ||
      countNamed(documentRef.pathItems, "additional_selling_point_4") !== 0
    ) throw new Error("Refusing duplicate fourth point rename");
    var fourthPointBefore = {
      contents: String(extraFrame.contents || ""),
      frameBounds: boundsRecord(extraFrame.visibleBounds),
      logicalBounds: boundsRecord(extraBound.geometricBounds)
    };
    extraFrame.name = "additional_selling_point_4";
    extraBound.name = "additional_selling_point_4";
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
    var reopenedTargets = {};
    var reopenedNames = [
      "walking_time",
      "station_name",
      "route_display",
      "additional_selling_point_4"
    ];
    for (var reopenedIndex = 0; reopenedIndex < reopenedNames.length; reopenedIndex++) {
      var reopenedName = reopenedNames[reopenedIndex];
      var reopenedFrame =
        findUniqueFrame(reopenedDocument, reopenedName, "テキスト");
      var reopenedBound = findUniquePath(
        reopenedDocument,
        reopenedName,
        "__text_bounds_debug__"
      );
      reopenedTargets[reopenedName] = {
        contents: String(reopenedFrame.contents || ""),
        frameBounds: boundsRecord(reopenedFrame.visibleBounds),
        logicalBounds: boundsRecord(reopenedBound.geometricBounds)
      };
    }
    if (
      countNamed(reopenedDocument.textFrames, "extra_point") !== 0 ||
      countNamed(reopenedDocument.pathItems, "extra_point") !== 0
    ) throw new Error("Old extra_point remains");
    var reopenedLayerFlags = {};
    for (var layerIndex = 0; layerIndex < hiddenLayers.length; layerIndex++) {
      var reopenedLayer =
        findUniqueLayer(reopenedDocument, hiddenLayers[layerIndex]);
      reopenedLayerFlags[hiddenLayers[layerIndex]] = {
        visible: Boolean(reopenedLayer.visible),
        printable: Boolean(reopenedLayer.printable)
      };
      if (reopenedLayer.visible || reopenedLayer.printable) {
        throw new Error("Hidden layer reopened visible/printable");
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
      trafficGroup: {
        before: groupBefore,
        afterLayerPath: "テキスト",
        layerOrderChanged: false,
        trafficBefore: trafficBefore,
        trafficAfter: trafficAfter
      },
      fourthPointRename: fourthPointBefore,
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
