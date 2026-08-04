// normal-01 v308を変更せず、pipe_update対応のv309候補AIを生成する。
(function (scriptArguments) {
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
      var arrayParts = [];
      for (var arrayIndex = 0; arrayIndex < value.length; arrayIndex += 1) {
        arrayParts.push(stringify(value[arrayIndex]));
      }
      return "[" + arrayParts.join(",") + "]";
    }
    var objectParts = [];
    for (var key in value) {
      if (value.hasOwnProperty(key)) {
        objectParts.push(stringify(key) + ":" + stringify(value[key]));
      }
    }
    return "{" + objectParts.join(",") + "}";
  }

  function readJson(file) {
    file.encoding = "UTF-8";
    if (!file.open("r")) throw new Error("Cannot open config: " + file.fsName);
    var payload = parseJson(file.read());
    file.close();
    return payload;
  }

  function ensureFolder(folder) {
    if (folder.exists) return;
    if (!folder.parent.exists) ensureFolder(folder.parent);
    if (!folder.create()) throw new Error("Cannot create folder: " + folder.fsName);
  }

  function writeJson(file, payload) {
    ensureFolder(file.parent);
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

  function round(value) {
    return Math.round(Number(value) * 1000) / 1000;
  }

  function boundsObject(item) {
    var bounds = item.visibleBounds;
    return {
      left: round(bounds[0]),
      top: round(bounds[1]),
      right: round(bounds[2]),
      bottom: round(bounds[3]),
      width: round(bounds[2] - bounds[0]),
      height: round(bounds[1] - bounds[3]),
      centerX: round((bounds[0] + bounds[2]) / 2),
      centerY: round((bounds[1] + bounds[3]) / 2)
    };
  }

  function combineBounds(current, next) {
    if (!next) return current;
    if (!current) return next;
    var left = Math.min(current.left, next.left);
    var top = Math.max(current.top, next.top);
    var right = Math.max(current.right, next.right);
    var bottom = Math.min(current.bottom, next.bottom);
    return {
      left: round(left),
      top: round(top),
      right: round(right),
      bottom: round(bottom),
      width: round(right - left),
      height: round(top - bottom),
      centerX: round((left + right) / 2),
      centerY: round((top + bottom) / 2)
    };
  }

  function collectLayerBounds(layer) {
    var combined = null;
    var itemIndex;
    for (itemIndex = 0; itemIndex < layer.pageItems.length; itemIndex += 1) {
      var item = layer.pageItems[itemIndex];
      try {
        if (item.parent === layer) combined = combineBounds(combined, boundsObject(item));
      } catch (_) {}
    }
    for (var layerIndex = 0; layerIndex < layer.layers.length; layerIndex += 1) {
      combined = combineBounds(combined, collectLayerBounds(layer.layers[layerIndex]));
    }
    return combined;
  }

  function translateLayerContents(layer, deltaX, deltaY) {
    var moved = 0;
    for (var itemIndex = layer.pageItems.length - 1; itemIndex >= 0; itemIndex -= 1) {
      var item = layer.pageItems[itemIndex];
      try {
        if (item.parent !== layer) continue;
        item.translate(deltaX, deltaY);
        moved += 1;
      } catch (_) {}
    }
    for (var layerIndex = 0; layerIndex < layer.layers.length; layerIndex += 1) {
      moved += translateLayerContents(layer.layers[layerIndex], deltaX, deltaY);
    }
    return moved;
  }

  function centerLayerAt(layer, centerX, centerY) {
    var before = collectLayerBounds(layer);
    if (!before) throw new Error("Layer has no visible artwork: " + layer.name);
    var deltaX = Number(centerX) - before.centerX;
    var deltaY = Number(centerY) - before.centerY;
    translateLayerContents(layer, deltaX, deltaY);
    return {
      before: before,
      after: collectLayerBounds(layer),
      deltaX: round(deltaX),
      deltaY: round(deltaY)
    };
  }

  function openDocumentRecords() {
    var records = [];
    for (var index = 0; index < app.documents.length; index += 1) {
      var documentRef = app.documents[index];
      var path = "";
      try { path = documentRef.fullName.fsName; } catch (_) {}
      records.push({
        name: String(documentRef.name || ""),
        path: path,
        saved: !!documentRef.saved,
        modified: !documentRef.saved
      });
    }
    return records;
  }

  function topLayerRecords(documentRef) {
    var records = [];
    for (var index = 0; index < documentRef.layers.length; index += 1) {
      var layer = documentRef.layers[index];
      records.push({
        index: index,
        name: String(layer.name || ""),
        visible: !!layer.visible,
        printable: !!layer.printable,
        locked: !!layer.locked,
        pageItemCount: Number(layer.pageItems.length),
        childLayerCount: Number(layer.layers.length)
      });
    }
    return records;
  }

  function findTopLayer(documentRef, name) {
    var matches = [];
    for (var index = 0; index < documentRef.layers.length; index += 1) {
      if (String(documentRef.layers[index].name || "") === String(name)) {
        matches.push(documentRef.layers[index]);
      }
    }
    if (matches.length !== 1) {
      throw new Error("Top layer must be exact-one: " + name + "=" + matches.length);
    }
    return matches[0];
  }

  function childLayersByName(parentLayer, name) {
    var matches = [];
    for (var index = 0; index < parentLayer.layers.length; index += 1) {
      if (String(parentLayer.layers[index].name || "") === String(name)) {
        matches.push(parentLayer.layers[index]);
      }
    }
    return matches;
  }

  function findChildLayer(parentLayer, name) {
    var matches = childLayersByName(parentLayer, name);
    if (matches.length !== 1) {
      throw new Error(
        "Child layer must be exact-one: " + parentLayer.name + "/" + name + "=" + matches.length
      );
    }
    return matches[0];
  }

  function directChildren(container) {
    var children = [];
    for (var index = 0; index < container.pageItems.length; index += 1) {
      try {
        if (container.pageItems[index].parent === container) {
          children.push(container.pageItems[index]);
        }
      } catch (_) {}
    }
    return children;
  }

  function duplicateDirectLayerItems(sourceLayer, targetContainer) {
    var duplicatedCount = 0;
    var itemIndex;
    for (itemIndex = sourceLayer.pageItems.length - 1; itemIndex >= 0; itemIndex -= 1) {
      var sourceItem = sourceLayer.pageItems[itemIndex];
      try { if (sourceItem.parent !== sourceLayer) continue; } catch (_) { continue; }
      var duplicate = sourceItem.duplicate(targetContainer, ElementPlacement.PLACEATBEGINNING);
      try { duplicate.locked = false; } catch (_) {}
      try { duplicate.hidden = false; } catch (_) {}
      duplicatedCount += 1;
    }
    for (var layerIndex = sourceLayer.layers.length - 1; layerIndex >= 0; layerIndex -= 1) {
      duplicatedCount += duplicateDirectLayerItems(sourceLayer.layers[layerIndex], targetContainer);
    }
    return duplicatedCount;
  }

  function collectArtwork(container, paths, textFrames) {
    var children = directChildren(container);
    for (var index = 0; index < children.length; index += 1) {
      var child = children[index];
      var typeName = String(child.typename || "");
      if (typeName === "PathItem") {
        paths.push(child);
      } else if (typeName === "CompoundPathItem") {
        for (var pathIndex = 0; pathIndex < child.pathItems.length; pathIndex += 1) {
          paths.push(child.pathItems[pathIndex]);
        }
      } else if (typeName === "GroupItem") {
        collectArtwork(child, paths, textFrames);
      } else if (typeName === "TextFrame") {
        textFrames.push(child);
      }
    }
  }

  function whiteColor() {
    var color = new CMYKColor();
    color.cyan = 0;
    color.magenta = 0;
    color.yellow = 0;
    color.black = 0;
    return color;
  }

  function normalizePipeUpdate(componentLayer) {
    var paths = [];
    var textFrames = [];
    collectArtwork(componentLayer, paths, textFrames);
    var background = null;
    var backgroundIndex = -1;
    var backgroundArea = -1;
    for (var index = 0; index < paths.length; index += 1) {
      if (!paths[index].filled) continue;
      var candidateBounds = boundsObject(paths[index]);
      var candidateArea = Math.abs(candidateBounds.width * candidateBounds.height);
      if (candidateArea > backgroundArea) {
        background = paths[index];
        backgroundIndex = index;
        backgroundArea = candidateArea;
      }
    }
    if (!background) throw new Error("pipe_update background was not found");
    var backgroundBounds = boundsObject(background);
    if (backgroundBounds.width < 20 || backgroundBounds.height < 20) {
      throw new Error("pipe_update background is smaller than expected");
    }
    var backgroundWasClipping = false;
    try { backgroundWasClipping = !!background.clipping; } catch (_) {}
    background.filled = false;
    background.stroked = false;

    var white = whiteColor();
    var fillChanges = 0;
    var strokeChanges = 0;
    for (index = 0; index < paths.length; index += 1) {
      if (index === backgroundIndex) continue;
      var currentPath = paths[index];
      try {
        if (currentPath.filled) {
          currentPath.fillColor = white;
          fillChanges += 1;
        }
        if (currentPath.stroked) {
          currentPath.strokeColor = white;
          strokeChanges += 1;
        }
      } catch (_) {}
    }
    for (var textIndex = 0; textIndex < textFrames.length; textIndex += 1) {
      textFrames[textIndex].textRange.characterAttributes.fillColor = white;
    }
    if (fillChanges + strokeChanges + textFrames.length < 1) {
      throw new Error("pipe_update foreground artwork was not found");
    }
    return {
      sourcePathCount: paths.length,
      sourceTextFrameCount: textFrames.length,
      transparentBackgroundBounds: backgroundBounds,
      transparentBackgroundArea: round(backgroundArea),
      backgroundWasClipping: backgroundWasClipping,
      foregroundFillChanges: fillChanges,
      foregroundStrokeChanges: strokeChanges
    };
  }

  function importPipeUpdate(documentRef, libraryGroup, sourceFile, libraryCenter) {
    var previousDocument = app.activeDocument;
    var sourceDocument = null;
    var componentLayer = libraryGroup.layers.add();
    componentLayer.name = "pipe_update";
    componentLayer.visible = true;
    componentLayer.printable = false;
    componentLayer.locked = false;
    try {
      sourceDocument = app.open(sourceFile);
      var importedCount = 0;
      for (var layerIndex = sourceDocument.layers.length - 1; layerIndex >= 0; layerIndex -= 1) {
        importedCount += duplicateDirectLayerItems(sourceDocument.layers[layerIndex], componentLayer);
      }
      if (importedCount < 1) throw new Error("pipe_update artwork import failed");
      app.activeDocument = previousDocument;
      var normalization = normalizePipeUpdate(componentLayer);
      var alignment = centerLayerAt(componentLayer, libraryCenter.x, libraryCenter.y);
      return {
        id: "pipe_update",
        importedTopLevelItemCount: importedCount,
        normalization: normalization,
        sourceArtworkBounds: alignment.before,
        libraryBounds: alignment.after,
        libraryCenter: libraryCenter
      };
    } finally {
      try {
        if (sourceDocument && sourceDocument.fullName.fsName === sourceFile.fsName) {
          sourceDocument.close(SaveOptions.DONOTSAVECHANGES);
        }
      } catch (_) {}
      try { app.activeDocument = previousDocument; } catch (_) {}
    }
  }

  function createCompactVariants(libraryGroup, componentIds, suffix, scalePercent) {
    var reports = [];
    for (var index = 0; index < componentIds.length; index += 1) {
      var componentId = String(componentIds[index]);
      var sourceLayer = findChildLayer(libraryGroup, componentId);
      if (childLayersByName(libraryGroup, componentId + suffix).length !== 0) {
        throw new Error("compact variant already exists: " + componentId);
      }
      var variantLayer = libraryGroup.layers.add();
      variantLayer.name = componentId + suffix;
      variantLayer.visible = true;
      variantLayer.printable = false;
      variantLayer.locked = false;
      var variantGroup = variantLayer.groupItems.add();
      variantGroup.name = componentId;
      var duplicatedCount = duplicateDirectLayerItems(sourceLayer, variantGroup);
      if (duplicatedCount < 1) throw new Error("compact variant duplication failed: " + componentId);
      variantGroup.resize(
        Number(scalePercent),
        Number(scalePercent),
        true,
        true,
        true,
        true,
        Number(scalePercent),
        Transformation.CENTER
      );
      reports.push({
        componentId: componentId,
        layerName: variantLayer.name,
        scalePercent: Number(scalePercent),
        bounds: collectLayerBounds(variantLayer)
      });
    }
    return reports;
  }

  function directNamedPathCount(layer, name) {
    var count = 0;
    for (var index = 0; index < layer.pathItems.length; index += 1) {
      try {
        if (layer.pathItems[index].parent === layer && String(layer.pathItems[index].name || "") === name) {
          count += 1;
        }
      } catch (_) {}
    }
    return count;
  }

  function addSlot(layer, slot) {
    if (directNamedPathCount(layer, String(slot.name)) !== 0) {
      throw new Error("slot already exists: " + slot.name);
    }
    var cyan = new CMYKColor();
    cyan.cyan = 100;
    cyan.magenta = 0;
    cyan.yellow = 0;
    cyan.black = 0;
    var left = Number(slot.center.x) - Number(slot.width) / 2;
    var top = Number(slot.center.y) + Number(slot.height) / 2;
    var rectangle = layer.pathItems.rectangle(
      top,
      left,
      Number(slot.width),
      Number(slot.height)
    );
    rectangle.name = String(slot.name);
    rectangle.note = "normal-01 v309 equipment named slot";
    rectangle.closed = true;
    rectangle.filled = false;
    rectangle.stroked = true;
    rectangle.strokeWidth = 0.5;
    rectangle.strokeColor = cyan;
    rectangle.opacity = 85;
    return {
      name: String(slot.name),
      center: slot.center,
      width: Number(slot.width),
      height: Number(slot.height)
    };
  }

  function clearLayer(layer) {
    layer.locked = false;
    layer.visible = true;
    for (var childIndex = layer.layers.length - 1; childIndex >= 0; childIndex -= 1) {
      layer.layers[childIndex].locked = false;
      layer.layers[childIndex].visible = true;
      layer.layers[childIndex].remove();
    }
    for (var itemIndex = layer.pageItems.length - 1; itemIndex >= 0; itemIndex -= 1) {
      var item = layer.pageItems[itemIndex];
      try { if (item.parent !== layer) continue; } catch (_) { continue; }
      try { item.locked = false; } catch (_) {}
      try { item.hidden = false; } catch (_) {}
      item.remove();
    }
  }

  function saveAi(documentRef, file) {
    ensureFolder(file.parent);
    if (file.exists && !file.remove()) throw new Error("Cannot replace AI: " + file.fsName);
    var options = new IllustratorSaveOptions();
    options.pdfCompatible = true;
    options.compressed = true;
    try { options.embedICCProfile = true; } catch (_) {}
    documentRef.saveAs(file, options);
  }

  function savePdf(documentRef, file) {
    ensureFolder(file.parent);
    if (file.exists && !file.remove()) throw new Error("Cannot replace PDF: " + file.fsName);
    var options = new PDFSaveOptions();
    options.preserveEditability = false;
    try { options.compatibility = PDFCompatibility.ACROBAT7; } catch (_) {}
    documentRef.saveAs(file, options);
  }

  function exportPng(documentRef, file, scalePercent) {
    ensureFolder(file.parent);
    if (file.exists && !file.remove()) throw new Error("Cannot replace PNG: " + file.fsName);
    var options = new ExportOptionsPNG24();
    options.antiAliasing = true;
    options.transparency = false;
    options.artBoardClipping = true;
    options.horizontalScale = Number(scalePercent);
    options.verticalScale = Number(scalePercent);
    documentRef.exportFile(file, ExportType.PNG24, options);
  }

  function duplicateComponentToSlot(libraryLayer, outputLayer, groupName, componentId, sourceId, slot) {
    var libraryGroup = findChildLayer(libraryLayer, groupName);
    var sourceLayer = findChildLayer(libraryGroup, sourceId);
    var outputGroups = childLayersByName(outputLayer, groupName);
    var outputGroup;
    if (outputGroups.length === 0) {
      outputGroup = outputLayer.layers.add();
      outputGroup.name = groupName;
    } else if (outputGroups.length === 1) {
      outputGroup = outputGroups[0];
    } else {
      throw new Error("output group is duplicated: " + groupName);
    }
    var destination = outputGroup.layers.add();
    destination.name = componentId;
    var duplicatedCount = duplicateDirectLayerItems(sourceLayer, destination);
    if (duplicatedCount < 1) throw new Error("output duplication failed: " + componentId);
    var alignment = centerLayerAt(destination, slot.center.x, slot.center.y);
    return {
      componentId: componentId,
      sourceComponentId: sourceId,
      group: groupName,
      slotName: slot.name,
      bounds: alignment.after,
      centerDelta: {
        x: round(alignment.after.centerX - Number(slot.center.x)),
        y: round(alignment.after.centerY - Number(slot.center.y))
      }
    };
  }

  function findDirectSlot(layer, name) {
    var matches = [];
    for (var index = 0; index < layer.pathItems.length; index += 1) {
      try {
        if (layer.pathItems[index].parent === layer && String(layer.pathItems[index].name || "") === name) {
          matches.push(layer.pathItems[index]);
        }
      } catch (_) {}
    }
    if (matches.length !== 1) throw new Error("slot must be exact-one: " + name + "=" + matches.length);
    var bounds = boundsObject(matches[0]);
    return {
      name: name,
      center: { x: bounds.centerX, y: bounds.centerY },
      width: bounds.width,
      height: bounds.height
    };
  }

  function buildReview(documentRef, libraryLayer, slotsLayer, outputLayer, config) {
    clearLayer(outputLayer);
    var reports = [];
    var exchangeSlots = findChildLayer(slotsLayer, "new_exchange");
    reports.push(duplicateComponentToSlot(
      libraryLayer,
      outputLayer,
      "new_exchange",
      "new_exchange_label",
      "new_exchange_label",
      findDirectSlot(exchangeSlots, "new_exchange.label")
    ));
    for (var exchangeIndex = 0; exchangeIndex < config.exchangeComponentIds.length; exchangeIndex += 1) {
      var exchangeComponentId = String(config.exchangeComponentIds[exchangeIndex]);
      reports.push(duplicateComponentToSlot(
        libraryLayer,
        outputLayer,
        "new_exchange",
        exchangeComponentId,
        exchangeComponentId + String(config.compactVariantSuffix),
        config.sevenItemSlots[exchangeIndex]
      ));
    }

    var replaceSlots = findChildLayer(slotsLayer, "new_replace");
    reports.push(duplicateComponentToSlot(
      libraryLayer,
      outputLayer,
      "new_replace",
      "new_replace_label",
      "new_replace_label",
      findDirectSlot(replaceSlots, "new_replace.label")
    ));
    reports.push(duplicateComponentToSlot(
      libraryLayer,
      outputLayer,
      "new_replace",
      "all_wallpaper",
      "all_wallpaper",
      findDirectSlot(replaceSlots, "new_replace.item.01")
    ));
    reports.push(duplicateComponentToSlot(
      libraryLayer,
      outputLayer,
      "new_replace",
      "flooring",
      "flooring",
      findDirectSlot(replaceSlots, "new_replace.item.02")
    ));

    var otherSlots = findChildLayer(slotsLayer, "other");
    reports.push(duplicateComponentToSlot(
      libraryLayer,
      outputLayer,
      "other",
      "other_label",
      "other_label",
      findDirectSlot(otherSlots, "other.label")
    ));
    reports.push(duplicateComponentToSlot(
      libraryLayer,
      outputLayer,
      "other",
      "house_cleaning",
      "house_cleaning",
      findDirectSlot(otherSlots, "other.item.01")
    ));
    return reports;
  }

  function auditSavedBase(file, config, beforeDocuments) {
    var documentRef = null;
    try {
      documentRef = app.open(file);
      var libraryLayer = findTopLayer(documentRef, config.layers.library);
      var slotsLayer = findTopLayer(documentRef, config.layers.slots);
      var outputLayer = findTopLayer(documentRef, config.layers.output);
      var exchangeLibrary = findChildLayer(libraryLayer, "new_exchange");
      var exchangeSlots = findChildLayer(slotsLayer, "new_exchange");
      var issues = [];
      if (libraryLayer.visible) issues.push("library must be hidden");
      if (libraryLayer.printable) issues.push("library must be non-printing");
      if (slotsLayer.visible) issues.push("slots must be hidden");
      if (slotsLayer.printable) issues.push("slots must be non-printing");
      if (outputLayer.pageItems.length !== 0 || outputLayer.layers.length !== 0) {
        issues.push("output must be empty");
      }
      for (var componentIndex = 0; componentIndex < config.exchangeComponentIds.length; componentIndex += 1) {
        var componentId = String(config.exchangeComponentIds[componentIndex]);
        if (childLayersByName(exchangeLibrary, componentId).length !== 1) {
          issues.push("base component count: " + componentId);
        }
        if (childLayersByName(exchangeLibrary, componentId + config.compactVariantSuffix).length !== 1) {
          issues.push("compact component count: " + componentId);
        }
      }
      for (var slotIndex = 0; slotIndex < config.sevenItemSlots.length; slotIndex += 1) {
        var slotName = String(config.sevenItemSlots[slotIndex].name);
        if (directNamedPathCount(exchangeSlots, slotName) !== 1) {
          issues.push("slot count: " + slotName);
        }
      }
      var libraryBounds = collectLayerBounds(libraryLayer);
      var artboardRect = documentRef.artboards[0].artboardRect;
      if (!libraryBounds || libraryBounds.left <= Number(artboardRect[2])) {
        issues.push("library artwork must remain right of the artboard");
      }
      var currentPath = documentRef.fullName.fsName;
      if (currentPath !== file.fsName) issues.push("saved base path mismatch");
      return {
        status: issues.length === 0 ? "pass" : "fail",
        issues: issues,
        inputAi: currentPath,
        beforeDocuments: beforeDocuments,
        libraryBounds: libraryBounds,
        outputItemCount: Number(outputLayer.pageItems.length),
        outputLayerCount: Number(outputLayer.layers.length)
      };
    } finally {
      try {
        if (documentRef && documentRef.fullName.fsName === file.fsName) {
          documentRef.close(SaveOptions.DONOTSAVECHANGES);
        }
      } catch (_) {}
    }
  }

  var configFile = scriptArguments && scriptArguments.length
    ? new File(String(scriptArguments[0]))
    : new File(new File($.fileName).parent.fsName + "/build.config.json");
  var config = readJson(configFile);
  var inputFile = new File(resolvePath(config.inputAi, configFile.parent));
  var pipeUpdateSourceFile = new File(resolvePath(config.pipeUpdateSourceAi, configFile.parent));
  var baseOutputFile = new File(resolvePath(config.outputs.baseAi, configFile.parent));
  var reviewPdfFile = new File(resolvePath(config.outputs.reviewPdf, configFile.parent));
  var reviewPngFile = new File(resolvePath(config.outputs.reviewPng, configFile.parent));
  var emptyPngFile = new File(resolvePath(config.outputs.emptyPng, configFile.parent));
  var reportFile = new File(resolvePath(config.outputs.reportJson, configFile.parent));
  if (!inputFile.exists) throw new Error("Input AI is missing: " + inputFile.fsName);
  if (!pipeUpdateSourceFile.exists) {
    throw new Error("pipe_update source AI is missing: " + pipeUpdateSourceFile.fsName);
  }

  var previousLevel = app.userInteractionLevel;
  var previousDialogs = app.displayDialogs;
  var beforeDocuments = openDocumentRecords();
  var documentRef = null;
  var phase = "initialize";
  try {
    app.userInteractionLevel = UserInteractionLevel.DONTDISPLAYALERTS;
    try { app.displayDialogs = DialogModes.NO; } catch (_) {}
    phase = "open_input";
    documentRef = app.open(inputFile);
    phase = "resolve_layers";
    var libraryLayer = findTopLayer(documentRef, config.layers.library);
    var slotsLayer = findTopLayer(documentRef, config.layers.slots);
    var outputLayer = findTopLayer(documentRef, config.layers.output);
    var exchangeLibrary = findChildLayer(libraryLayer, "new_exchange");
    var exchangeSlots = findChildLayer(slotsLayer, "new_exchange");
    if (childLayersByName(exchangeLibrary, "pipe_update").length !== 0) {
      throw new Error("Input AI already contains pipe_update");
    }

    libraryLayer.visible = true;
    libraryLayer.printable = false;
    slotsLayer.visible = true;
    slotsLayer.printable = false;
    clearLayer(outputLayer);

    phase = "import_pipe_update";
    var pipeUpdateReport = importPipeUpdate(
      documentRef,
      exchangeLibrary,
      pipeUpdateSourceFile,
      config.pipeUpdateLibraryCenter
    );
    phase = "create_compact_variants";
    var variantReports = createCompactVariants(
      exchangeLibrary,
      config.exchangeComponentIds,
      String(config.compactVariantSuffix),
      Number(config.compactScalePercent)
    );
    phase = "create_seven_item_slots";
    var slotReports = [];
    for (var slotIndex = 0; slotIndex < config.sevenItemSlots.length; slotIndex += 1) {
      slotReports.push(addSlot(exchangeSlots, config.sevenItemSlots[slotIndex]));
    }

    libraryLayer.visible = false;
    libraryLayer.printable = false;
    slotsLayer.visible = false;
    slotsLayer.printable = false;
    outputLayer.visible = true;
    outputLayer.printable = true;
    phase = "build_review";
    var reviewOutput = buildReview(documentRef, libraryLayer, slotsLayer, outputLayer, config);
    app.redraw();
    phase = "save_review_pdf";
    savePdf(documentRef, reviewPdfFile);
    phase = "export_review_png";
    exportPng(documentRef, reviewPngFile, Number(config.pngScalePercent));

    phase = "clear_review_output";
    clearLayer(outputLayer);
    documentRef.activeLayer = findTopLayer(documentRef, config.baseRenderLayer);
    var topLayersBeforeBaseSave = topLayerRecords(documentRef);
    app.redraw();
    phase = "save_base_ai";
    saveAi(documentRef, baseOutputFile);
    app.redraw();
    phase = "export_empty_png";
    exportPng(documentRef, emptyPngFile, Number(config.pngScalePercent));
    try { documentRef.close(SaveOptions.DONOTSAVECHANGES); } catch (_) {}
    documentRef = null;

    phase = "reopen_base_audit";
    var reopenedAudit = auditSavedBase(baseOutputFile, config, beforeDocuments);
    var afterDocuments = openDocumentRecords();
    var report = {
      status: reopenedAudit.status === "pass" ? "pass" : "fail",
      phase: "complete",
      inputAi: inputFile.fsName,
      pipeUpdateSourceAi: pipeUpdateSourceFile.fsName,
      outputs: {
        baseAi: baseOutputFile.fsName,
        reviewPdf: reviewPdfFile.fsName,
        reviewPng: reviewPngFile.fsName,
        emptyPng: emptyPngFile.fsName
      },
      beforeDocuments: beforeDocuments,
      afterDocuments: afterDocuments,
      pipeUpdate: pipeUpdateReport,
      compactVariants: variantReports,
      slots: slotReports,
      reviewOutput: reviewOutput,
      topLayersBeforeBaseSave: topLayersBeforeBaseSave,
      reopenedAudit: reopenedAudit,
      runtimeReady: false,
      releaseReady: false
    };
    writeJson(reportFile, report);
    if (report.status !== "pass") {
      throw new Error("Reopened v309 audit failed: " + reopenedAudit.issues.join("; "));
    }
    return "normal-01 v309 equipment build pass";
  } catch (error) {
    try {
      writeJson(reportFile, {
        status: "fail",
        phase: phase,
        inputAi: inputFile.fsName,
        error: String(error),
        errorLine: error && error.line ? Number(error.line) : null,
        beforeDocuments: beforeDocuments,
        afterDocuments: openDocumentRecords(),
        runtimeReady: false,
        releaseReady: false
      });
    } catch (_) {}
    if (config.captureFailureReport) {
      return "normal-01 v309 equipment build failed: " + phase;
    }
    throw error;
  } finally {
    try {
      if (documentRef) {
        documentRef.close(SaveOptions.DONOTSAVECHANGES);
      }
    } catch (_) {}
    try { app.userInteractionLevel = previousLevel; } catch (_) {}
    try { app.displayDialogs = previousDialogs; } catch (_) {}
  }
}(arguments));
