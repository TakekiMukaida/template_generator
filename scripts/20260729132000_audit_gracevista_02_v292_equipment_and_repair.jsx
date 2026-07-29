/* Read-only Gate 1 audit for equipment contracts and the two source repairs. */
(function (invocationArguments) {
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

  function writeJson(file, value) {
    if (!file.parent.exists && !file.parent.create()) {
      throw new Error("Cannot create output folder: " + file.parent.fsName);
    }
    file.encoding = "UTF-8";
    if (!file.open("w")) throw new Error("Cannot write JSON: " + file.fsName);
    file.write(stringify(value));
    file.close();
  }

  function findTopLayers(documentRef, name) {
    var matches = [];
    for (var index = 0; index < documentRef.layers.length; index++) {
      if (String(documentRef.layers[index].name || "") === String(name)) {
        matches.push(documentRef.layers[index]);
      }
    }
    return matches;
  }

  function layerPath(item) {
    var names = [];
    var current = item.typename === "Layer" ? item : item.parent;
    while (current && current.typename !== "Document") {
      if (current.typename === "Layer") names.unshift(String(current.name || ""));
      current = current.parent;
    }
    return names.join("/");
  }

  function collectLayers(container, records) {
    for (var index = 0; index < container.layers.length; index++) {
      var layer = container.layers[index];
      records.push({
        name: String(layer.name || ""),
        path: layerPath(layer),
        visible: layer.visible === true,
        printable: layer.printable === true,
        pageItemCount: layer.pageItems.length
      });
      collectLayers(layer, records);
    }
  }

  function countExact(values, target) {
    var count = 0;
    for (var index = 0; index < values.length; index++) {
      if (String(values[index]) === String(target)) count++;
    }
    return count;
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

  function near(left, right, tolerance) {
    return Math.abs(Number(left) - Number(right)) <= tolerance;
  }

  function isFormerFixedMarker(path, centers) {
    if (
      layerPath(path) !== "テキスト" ||
      path.pathPoints.length !== 4 ||
      !path.filled ||
      path.stroked
    ) return false;
    var bounds = path.visibleBounds;
    var width = Number(bounds[2]) - Number(bounds[0]);
    var height = Number(bounds[1]) - Number(bounds[3]);
    if (!near(width, 7.297, 0.2) || !near(height, 7.296, 0.2)) return false;
    var centerX = (Number(bounds[0]) + Number(bounds[2])) / 2;
    var centerY = (Number(bounds[1]) + Number(bounds[3])) / 2;
    for (var index = 0; index < centers.length; index++) {
      if (
        near(centerX, Number(centers[index].x), 0.2) &&
        near(centerY, Number(centers[index].y), 0.2)
      ) return true;
    }
    return false;
  }

  if (!invocationArguments || invocationArguments.length < 4) {
    throw new Error("Usage: input.ai equipment-contract.json output.json ai-sha256");
  }
  var inputFile = new File(String(invocationArguments[0]));
  var contractFile = new File(String(invocationArguments[1]));
  var outputFile = new File(String(invocationArguments[2]));
  var inputSha256 = String(invocationArguments[3]);
  if (!inputFile.exists) throw new Error("Input AI not found: " + inputFile.fsName);
  var contract = readJson(contractFile);

  var componentIds = [];
  var slotNames = [];
  var groupIds = ["new_exchange", "new_replace", "other"];
  for (var groupIndex = 0; groupIndex < groupIds.length; groupIndex++) {
    var group = contract.groups[groupIds[groupIndex]];
    componentIds.push(group.labelComponentId);
    componentIds = componentIds.concat(group.orderedItemComponentIds);
    slotNames.push(group.labelSlot);
    slotNames = slotNames.concat(group.itemSlots);
  }
  componentIds = unique(componentIds);
  slotNames = unique(slotNames);

  var previousLevel = app.userInteractionLevel;
  var documentRef = null;
  try {
    app.userInteractionLevel = UserInteractionLevel.DONTDISPLAYALERTS;
    documentRef = app.open(inputFile);
    var issues = [];
    var layers = [];
    collectLayers(documentRef, layers);

    var libraryLayers = findTopLayers(documentRef, "__equipment_library__");
    var slotLayers = findTopLayers(documentRef, "__equipment_slots__");
    var outputLayers = findTopLayers(documentRef, "__equipment_output__");
    if (libraryLayers.length !== 1) {
      issues.push("__equipment_library__ count=" + libraryLayers.length);
    }
    if (slotLayers.length !== 1) {
      issues.push("__equipment_slots__ count=" + slotLayers.length);
    }
    if (outputLayers.length !== 1) {
      issues.push("__equipment_output__ count=" + outputLayers.length);
    }

    var componentRecords = [];
    for (var componentIndex = 0; componentIndex < componentIds.length; componentIndex++) {
      var componentId = componentIds[componentIndex];
      var matchingLayerPaths = [];
      for (var layerIndex = 0; layerIndex < layers.length; layerIndex++) {
        if (
          layers[layerIndex].name === componentId &&
          layers[layerIndex].path.indexOf("__equipment_library__/") === 0
        ) matchingLayerPaths.push(layers[layerIndex].path);
      }
      componentRecords.push({id: componentId, layerPaths: matchingLayerPaths});
      if (matchingLayerPaths.length !== 1) {
        issues.push("equipment component " + componentId + " count=" + matchingLayerPaths.length);
      }
    }

    var slotItemNames = [];
    for (var itemIndex = 0; itemIndex < documentRef.pageItems.length; itemIndex++) {
      var item = documentRef.pageItems[itemIndex];
      if (layerPath(item).indexOf("__equipment_slots__/") !== 0) continue;
      if (String(item.name || "")) slotItemNames.push(String(item.name || ""));
    }
    var slotRecords = [];
    for (var slotIndex = 0; slotIndex < slotNames.length; slotIndex++) {
      var slotName = slotNames[slotIndex];
      var slotCount = countExact(slotItemNames, slotName);
      slotRecords.push({name: slotName, count: slotCount});
      if (slotCount !== 1) {
        issues.push("equipment slot " + slotName + " count=" + slotCount);
      }
    }

    var formerMarkerCount = 0;
    var markerCenters = [
      {x: 127.8185, y: -101.981},
      {x: 309.8385, y: -101.981},
      {x: 461.5045, y: -101.981}
    ];
    for (var pathIndex = 0; pathIndex < documentRef.pathItems.length; pathIndex++) {
      if (isFormerFixedMarker(documentRef.pathItems[pathIndex], markerCenters)) {
        formerMarkerCount++;
      }
    }
    if (formerMarkerCount !== 0) {
      issues.push("fixed recommendation marker count=" + formerMarkerCount);
    }

    var point2Matches = [];
    for (var textIndex = 0; textIndex < documentRef.textFrames.length; textIndex++) {
      var frame = documentRef.textFrames[textIndex];
      if (
        String(frame.name || "") === "point2" &&
        layerPath(frame).indexOf("__text_bounds_debug__") !== 0 &&
        layerPath(frame).indexOf("__plan_bounds_debug__") !== 0
      ) {
        point2Matches.push(frame);
      }
    }
    var point2Tracking = null;
    if (point2Matches.length !== 1) {
      issues.push("source point2 count=" + point2Matches.length);
    } else {
      point2Tracking = Number(
        point2Matches[0].textRange.characterAttributes.tracking
      );
      if (point2Tracking !== 0) issues.push("point2 tracking=" + point2Tracking);
    }

    var outputItemCount = outputLayers.length === 1 ?
      outputLayers[0].pageItems.length : null;
    if (outputItemCount !== 0) {
      issues.push("__equipment_output__ must be empty");
    }
    writeJson(outputFile, {
      schemaVersion: 1,
      status: issues.length === 0 ? "pass" : "fail",
      inputAi: inputFile.fsName,
      inputSha256: inputSha256,
      equipment: {
        componentCount: componentIds.length,
        expectedComponentCount: 12,
        components: componentRecords,
        namedSlotCount: slotNames.length,
        expectedNamedSlotCount: 28,
        slots: slotRecords,
        outputItemCount: outputItemCount
      },
      repair: {
        fixedRecommendationMarkerCount: formerMarkerCount,
        point2Count: point2Matches.length,
        point2Tracking: point2Tracking
      },
      issues: issues
    });
    if (issues.length) {
      throw new Error("Equipment/repair audit failed: " + issues.join("; "));
    }
    return "PASS equipment components=" + componentIds.length +
      " slots=" + slotNames.length + " markers=0 point2Tracking=0";
  } finally {
    try { if (documentRef) documentRef.close(SaveOptions.DONOTSAVECHANGES); } catch (_) {}
    try { app.userInteractionLevel = previousLevel; } catch (_) {}
  }
}(arguments));
