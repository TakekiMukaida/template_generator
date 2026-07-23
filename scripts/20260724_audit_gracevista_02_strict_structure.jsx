/* Read-only strict static audit for the release-candidate GraceVista-02 AI. */
(function (invocationArguments) {
  if (typeof DialogModes === "undefined") { var DialogModes = { NO: 3 }; }

  function parseJson(text) {
    var cleaned = String(text || "").replace(/^\uFEFF/, "");
    if (typeof JSON !== "undefined" && JSON.parse) return JSON.parse(cleaned);
    return eval("(" + cleaned + ")");
  }

  function readJson(file) {
    file.encoding = "UTF-8";
    if (!file.open("r")) throw new Error("Cannot read JSON: " + file.fsName);
    var result = parseJson(file.read());
    file.close();
    return result;
  }

  function escapeJson(text) {
    return String(text).replace(/\\/g, "\\\\").replace(/"/g, '\\"')
      .replace(/\r/g, "\\r").replace(/\n/g, "\\n").replace(/\t/g, "\\t");
  }

  function stringify(value) {
    if (value === null || value === undefined) return "null";
    if (typeof value === "string") return '"' + escapeJson(value) + '"';
    if (typeof value === "number") return isFinite(value) ? String(value) : "null";
    if (typeof value === "boolean") return value ? "true" : "false";
    if (value instanceof Array) {
      var values = [];
      for (var index = 0; index < value.length; index++) values.push(stringify(value[index]));
      return "[" + values.join(",") + "]";
    }
    var entries = [];
    for (var key in value) {
      if (value.hasOwnProperty(key)) entries.push(stringify(key) + ":" + stringify(value[key]));
    }
    return "{" + entries.join(",") + "}";
  }

  function writeJson(file, value) {
    file.encoding = "UTF-8";
    if (!file.open("w")) throw new Error("Cannot write JSON: " + file.fsName);
    file.write(stringify(value));
    file.close();
  }

  function resolvePath(value, baseFolder) {
    var raw = String(value || "");
    if (/^(\/|[A-Za-z]:[\\\/])/.test(raw)) return raw;
    return baseFolder.fsName + "/" + raw.replace(/^\.\//, "");
  }

  function round(value) { return Math.round(Number(value) * 1000) / 1000; }

  function boundsObject(item) {
    var bounds = item.visibleBounds;
    return {
      left: round(bounds[0]), top: round(bounds[1]),
      right: round(bounds[2]), bottom: round(bounds[3]),
      width: round(bounds[2] - bounds[0]), height: round(bounds[1] - bounds[3])
    };
  }

  function findTopLayer(documentRef, name) {
    for (var index = 0; index < documentRef.layers.length; index++) {
      if (String(documentRef.layers[index].name || "") === String(name)) return documentRef.layers[index];
    }
    return null;
  }

  function layerPath(item) {
    var names = [];
    var current = item.parent;
    while (current) {
      var typeName = String(current.typename || "");
      if (typeName === "Layer") names.unshift(String(current.name || ""));
      if (typeName === "Document") break;
      current = current.parent;
    }
    return names.join("/");
  }

  function countNamed(collection, name) {
    var matches = [];
    for (var index = 0; index < collection.length; index++) {
      if (String(collection[index].name || "") === String(name)) matches.push(collection[index]);
    }
    return matches;
  }

  function unique(values) {
    var seen = {};
    var result = [];
    for (var index = 0; index < values.length; index++) {
      var key = String(values[index]);
      if (seen[key]) continue;
      seen[key] = true;
      result.push(values[index]);
    }
    return result;
  }

  if (!invocationArguments || !invocationArguments.length) throw new Error("Config path is required");
  var auditConfigFile = new File(String(invocationArguments[0]));
  var auditConfig = readJson(auditConfigFile);
  var inputFile = new File(resolvePath(auditConfig.inputAi, auditConfigFile.parent));
  var authorConfigFile = new File(resolvePath(auditConfig.authorConfig, auditConfigFile.parent));
  var outputFile = new File(resolvePath(auditConfig.outputJson, auditConfigFile.parent));
  var authorConfig = readJson(authorConfigFile);
  if (!inputFile.exists) throw new Error("Input AI not found: " + inputFile.fsName);

  var previousLevel = app.userInteractionLevel;
  var documentRef = null;
  try {
    app.userInteractionLevel = UserInteractionLevel.DONTDISPLAYALERTS;
    app.displayDialogs = DialogModes.NO;
    documentRef = app.open(inputFile);
    var issues = [];
    var expectedNames = [];
    for (var textIndex = 0; textIndex < authorConfig.textTargets.length; textIndex++) {
      expectedNames.push(authorConfig.textTargets[textIndex].name);
    }
    for (var roomIndex = 0; roomIndex < authorConfig.roomNameTargets.length; roomIndex++) {
      expectedNames.push(authorConfig.roomNameTargets[roomIndex].name);
    }

    var textRecords = [];
    var fonts = [];
    for (var nameIndex = 0; nameIndex < expectedNames.length; nameIndex++) {
      var name = expectedNames[nameIndex];
      var frames = countNamed(documentRef.textFrames, name);
      if (frames.length !== 1) {
        issues.push("TextFrame " + name + " count=" + frames.length);
        continue;
      }
      var frame = frames[0];
      var font = "";
      try { font = String(frame.characters[0].characterAttributes.textFont.name || ""); } catch (_) {}
      if (font) fonts.push(font);
      var record = {
        name: name,
        layerPath: layerPath(frame),
        kind: String(frame.kind),
        contents: String(frame.contents || ""),
        bounds: boundsObject(frame),
        font: font
      };
      textRecords.push(record);
      var expectedTextLayer = authorConfig.textLayerByName && authorConfig.textLayerByName[name] ? String(authorConfig.textLayerByName[name]) : String(authorConfig.textLayer);
      if (record.layerPath !== expectedTextLayer) {
        issues.push("TextFrame " + name + " is not on exact layer " + expectedTextLayer);
      }
    }

    var textDebugLayer = findTopLayer(documentRef, "__text_bounds_debug__");
    if (!textDebugLayer) issues.push("Missing __text_bounds_debug__ layer");
    if (textDebugLayer && textDebugLayer.visible !== false) issues.push("__text_bounds_debug__ must be hidden");
    if (textDebugLayer && textDebugLayer.printable !== false) issues.push("__text_bounds_debug__ must be non-printing");
    var boundRecords = [];
    if (textDebugLayer) {
      for (var boundIndex = 0; boundIndex < expectedNames.length; boundIndex++) {
        var boundName = expectedNames[boundIndex];
        var paths = countNamed(textDebugLayer.pathItems, boundName);
        if (paths.length !== 1) {
          issues.push("Text bound " + boundName + " count=" + paths.length);
          continue;
        }
        var path = paths[0];
        if (path.pathPoints.length !== 4 || path.guides || path.clipping || !path.closed) {
          issues.push("Text bound " + boundName + " is not a closed non-guide rectangle");
        }
        boundRecords.push({name: boundName, bounds: boundsObject(path)});
      }
      if (textDebugLayer.pathItems.length !== expectedNames.length) {
        issues.push("Unexpected text-bound count=" + textDebugLayer.pathItems.length);
      }
    }

    var imageRecords = [];
    for (var imageIndex = 0; imageIndex < authorConfig.imageSlots.length; imageIndex++) {
      var imageName = authorConfig.imageSlots[imageIndex].name;
      var rasters = countNamed(documentRef.rasterItems, imageName + "__placeholder");
      var groups = countNamed(documentRef.groupItems, imageName);
      var clips = countNamed(documentRef.pathItems, imageName + "__clip");
      if (rasters.length !== 1) issues.push("RasterItem " + imageName + " count=" + rasters.length);
      if (groups.length !== 1) issues.push("Clipping GroupItem " + imageName + " count=" + groups.length);
      if (groups.length === 1 && groups[0].clipped !== true) issues.push("GroupItem " + imageName + " is not clipped");
      if (groups.length === 1 && layerPath(groups[0]) !== String(auditConfig.imageLayer)) {
        issues.push("GroupItem " + imageName + " is not on exact layer " + auditConfig.imageLayer);
      }
      if (clips.length !== 1 || (clips.length === 1 && clips[0].clipping !== true)) {
        issues.push("Clipping PathItem " + imageName + " count=" + clips.length);
      }
      imageRecords.push({
        name: imageName,
        rasterCount: rasters.length,
        clippedGroupCount: groups.length,
        clipCount: clips.length,
        rasterBounds: rasters.length === 1 ? boundsObject(rasters[0]) : null,
        groupBounds: groups.length === 1 ? boundsObject(groups[0]) : null
      });
    }

    var planDebugLayer = findTopLayer(documentRef, "__plan_bounds_debug__");
    var planPaths = planDebugLayer ? countNamed(planDebugLayer.pathItems, "plan") : [];
    if (!planDebugLayer) issues.push("Missing __plan_bounds_debug__ layer");
    if (planDebugLayer && planDebugLayer.visible !== false) issues.push("__plan_bounds_debug__ must be hidden");
    if (planDebugLayer && planDebugLayer.printable !== false) issues.push("__plan_bounds_debug__ must be non-printing");
    if (planPaths.length !== 1) issues.push("Plan bound count=" + planPaths.length);
    if (!findTopLayer(documentRef, authorConfig.planCleanupLayer)) issues.push("Missing plan cleanup layer");
    if (authorConfig.allowPlanSourceLayer !== true && findTopLayer(documentRef, authorConfig.planSourceLayer)) issues.push("Legacy plan layer was not renamed");
    var fixedEquipmentLayer = findTopLayer(documentRef, auditConfig.fixedEquipmentLayer);
    if (!fixedEquipmentLayer) issues.push("Missing fixed equipment layer " + auditConfig.fixedEquipmentLayer);
    if (fixedEquipmentLayer && fixedEquipmentLayer.visible !== true) issues.push("Fixed equipment layer must be visible");
    if (fixedEquipmentLayer && fixedEquipmentLayer.printable !== true) issues.push("Fixed equipment layer must be printable");

    var artboard = documentRef.artboards[0].artboardRect;
    var width = round(artboard[2] - artboard[0]);
    var height = round(artboard[1] - artboard[3]);
    if (documentRef.artboards.length !== 1) issues.push("Artboard count=" + documentRef.artboards.length);
    if (Math.abs(width - 841.89) > 0.02 || Math.abs(height - 595.276) > 0.02) {
      issues.push("Unexpected artboard size=" + width + "x" + height);
    }

    var topLayers = [];
    for (var layerIndex = 0; layerIndex < documentRef.layers.length; layerIndex++) {
      topLayers.push(String(documentRef.layers[layerIndex].name || ""));
    }
    var report = {
      schemaVersion: 1,
      status: issues.length ? "fail" : "pass",
      inputAi: inputFile.fsName,
      document: {
        artboardCount: documentRef.artboards.length,
        widthPt: width,
        heightPt: height,
        pageItemCount: documentRef.pageItems.length,
        textFrameCount: documentRef.textFrames.length,
        rasterItemCount: documentRef.rasterItems.length,
        placedItemCount: documentRef.placedItems.length
      },
      expectedDynamicTextFrameCount: expectedNames.length,
      namedTextFrames: textRecords,
      textBounds: boundRecords,
      imageSlots: imageRecords,
      plan: {
        guideCount: planPaths.length,
        cleanupLayer: authorConfig.planCleanupLayer,
        cleanupLayerExists: !!findTopLayer(documentRef, authorConfig.planCleanupLayer)
      },
      debugLayers: {
        text: {
          visible: textDebugLayer ? textDebugLayer.visible === true : null,
          printable: textDebugLayer ? textDebugLayer.printable === true : null
        },
        plan: {
          visible: planDebugLayer ? planDebugLayer.visible === true : null,
          printable: planDebugLayer ? planDebugLayer.printable === true : null
        }
      },
      fixedTextFrames: authorConfig.fixedTextTargets,
      fonts: unique(fonts),
      topLayers: topLayers,
      issues: issues
    };
    writeJson(outputFile, report);
    if (issues.length) throw new Error("Static audit failed: " + issues.join("; "));
    return "PASS text=" + expectedNames.length + " bounds=" + boundRecords.length +
      " images=" + imageRecords.length + " plan=1";
  } finally {
    try { if (documentRef) documentRef.close(SaveOptions.DONOTSAVECHANGES); } catch (_) {}
    try { app.userInteractionLevel = previousLevel; } catch (_) {}
  }
})(typeof arguments !== "undefined" ? arguments : []);
