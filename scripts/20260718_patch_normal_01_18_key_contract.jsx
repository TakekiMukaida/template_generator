/*
 * Rebuild normal-01 as a demo-standard-compatible 18-key template.
 *
 * This script edits only a copied AI and writes a new-version output. Generated
 * text-bounds JSON is produced later by export_text_bounds.jsx and is never hand-edited.
 */
(function (invocationArguments) {
  var scriptArguments = [];
  try {
    for (var argumentIndex = 0; argumentIndex < invocationArguments.length; argumentIndex++) {
      scriptArguments.push(String(invocationArguments[argumentIndex]));
    }
  } catch (_) {}

  function parseJson(text) {
    var cleaned = String(text || "").replace(/^\uFEFF/, "");
    if (typeof JSON !== "undefined" && JSON.parse) return JSON.parse(cleaned);
    return eval("(" + cleaned + ")");
  }

  function readJson(file) {
    file.encoding = "UTF-8";
    if (!file.open("r")) throw new Error("Cannot open JSON: " + file.fsName);
    var value = parseJson(file.read());
    file.close();
    return value;
  }

  function resolvePath(pathText, baseFolder) {
    var raw = String(pathText || "");
    if (!raw) return "";
    if (/^(\/|[A-Za-z]:[\\\/])/.test(raw)) return raw;
    return baseFolder.fsName + "/" + raw.replace(/^\.\//, "");
  }

  function ensureParentFolder(file) {
    if (!file.parent.exists && !file.parent.create()) {
      throw new Error("Cannot create output folder: " + file.parent.fsName);
    }
  }

  function appendLog(file, message) {
    file.encoding = "UTF-8";
    if (!file.open("a")) return;
    file.writeln(message);
    file.close();
  }

  function normalizeText(value) {
    return String(value || "").replace(/\r\n/g, "\n").replace(/\r/g, "\n");
  }

  function toIllustratorText(value) {
    return normalizeText(value).replace(/\n/g, "\r");
  }

  function boundsObject(item) {
    var bounds = item.visibleBounds;
    return {
      left: Number(bounds[0]),
      top: Number(bounds[1]),
      right: Number(bounds[2]),
      bottom: Number(bounds[3])
    };
  }

  function normalizeBounds(spec) {
    return {
      left: Number(spec.left),
      top: Number(spec.top),
      right: Number(spec.right),
      bottom: Number(spec.bottom)
    };
  }

  function width(bounds) {
    return bounds.right - bounds.left;
  }

  function height(bounds) {
    return bounds.top - bounds.bottom;
  }

  function centerDistance(left, right) {
    var deltaX = (left.left + left.right - right.left - right.right) / 2;
    var deltaY = (left.top + left.bottom - right.top - right.bottom) / 2;
    return Math.sqrt(deltaX * deltaX + deltaY * deltaY);
  }

  function overlapArea(left, right) {
    var overlapWidth = Math.max(0, Math.min(left.right, right.right) - Math.max(left.left, right.left));
    var overlapHeight = Math.max(0, Math.min(left.top, right.top) - Math.max(left.bottom, right.bottom));
    return overlapWidth * overlapHeight;
  }

  function findTopLayer(doc, name) {
    for (var index = 0; index < doc.layers.length; index++) {
      if (String(doc.layers[index].name || "") === String(name || "")) return doc.layers[index];
    }
    return null;
  }

  function findOrCreateTopLayer(doc, name) {
    var layer = findTopLayer(doc, name);
    if (layer) return layer;
    layer = doc.layers.add();
    layer.name = name;
    return layer;
  }

  function removeTopLayer(doc, name) {
    for (var index = doc.layers.length - 1; index >= 0; index--) {
      var layer = doc.layers[index];
      if (String(layer.name || "") !== name) continue;
      try { layer.locked = false; } catch (_) {}
      try { layer.visible = true; } catch (_) {}
      layer.remove();
    }
  }

  function unlockAncestorChain(item) {
    var current = item;
    for (var depth = 0; current && depth < 30; depth++) {
      try { current.locked = false; } catch (_) {}
      try { current.hidden = false; } catch (_) {}
      if (String(current.typename || "") === "Document") break;
      try { current = current.parent; } catch (_) { break; }
    }
  }

  function findNamedTextFrame(doc, name) {
    for (var index = 0; index < doc.textFrames.length; index++) {
      if (String(doc.textFrames[index].name || "") === String(name || "")) {
        return doc.textFrames[index];
      }
    }
    throw new Error("TextFrame not found: " + name);
  }

  function findNamedTextFrames(doc, name) {
    var matches = [];
    for (var index = 0; index < doc.textFrames.length; index++) {
      if (String(doc.textFrames[index].name || "") === String(name || "")) {
        matches.push(doc.textFrames[index]);
      }
    }
    return matches;
  }

  function findSlot(config, name) {
    var slots = config.textSlots || [];
    for (var index = 0; index < slots.length; index++) {
      if (slots[index].name === name) return slots[index];
    }
    throw new Error("Text slot not configured: " + name);
  }

  function setJustification(frame, justification) {
    try { frame.textRange.paragraphAttributes.justification = justification; } catch (_) {}
    for (var index = 0; index < frame.paragraphs.length; index++) {
      try { frame.paragraphs[index].paragraphAttributes.justification = justification; } catch (_) {}
    }
  }

  function setUniformCharacterStyle(frame, size) {
    for (var index = 0; index < frame.characters.length; index++) {
      var attributes = frame.characters[index].characterAttributes;
      if (size > 0) attributes.size = size;
      attributes.horizontalScale = 100;
      attributes.verticalScale = 100;
      attributes.baselineShift = 0;
    }
  }

  function alignFrame(frame, targetSpec, horizontalMode, verticalMode) {
    var target = normalizeBounds(targetSpec);
    var current = boundsObject(frame);
    var deltaX = 0;
    var deltaY = 0;
    if (horizontalMode === "LEFT") deltaX = target.left - current.left;
    else if (horizontalMode === "RIGHT") deltaX = target.right - current.right;
    else deltaX = (target.left + target.right - current.left - current.right) / 2;
    if (verticalMode === "TOP") deltaY = target.top - current.top;
    else if (verticalMode === "BOTTOM") deltaY = target.bottom - current.bottom;
    else deltaY = (target.top + target.bottom - current.top - current.bottom) / 2;
    frame.translate(deltaX, deltaY);
  }

  function moveToLayer(item, layer) {
    unlockAncestorChain(item);
    layer.locked = false;
    layer.visible = true;
    item.move(layer, ElementPlacement.PLACEATEND);
  }

  function setCanonicalFrame(frame, name, text, layer, slot, justification, size) {
    unlockAncestorChain(frame);
    frame.contents = toIllustratorText(text);
    frame.name = name;
    frame.note = "auto-flyer source text frame";
    frame.opacity = 100;
    setUniformCharacterStyle(frame, size || 0);
    setJustification(frame, justification);
    moveToLayer(frame, layer);
    alignFrame(
      frame,
      slot,
      justification === Justification.RIGHT ? "RIGHT" :
        (justification === Justification.LEFT ? "LEFT" : "CENTER"),
      "MIDDLE"
    );
    return frame;
  }

  function renameCanonicalFrame(frame, name, layer) {
    unlockAncestorChain(frame);
    frame.name = name;
    frame.note = "auto-flyer source text frame";
    frame.opacity = 100;
    moveToLayer(frame, layer);
    return frame;
  }

  function removeCharactersAfter(frame, keepCount) {
    while (frame.characters.length > keepCount) {
      frame.characters[frame.characters.length - 1].remove();
    }
  }

  function removeLeadingCharacters(frame, count) {
    var remaining = Number(count || 0);
    while (remaining > 0 && frame.characters.length > 0) {
      frame.characters[0].remove();
      remaining--;
    }
  }

  function splitStyledFrame(source, splitAt, leftName, rightName, layer) {
    var originalBounds = boundsObject(source);
    if (!(splitAt > 0) || splitAt >= source.characters.length) {
      throw new Error(
        "Invalid structural splitAt for " + source.name + ": " + splitAt +
        " characters=" + source.characters.length + " contents=" + normalizeText(source.contents)
      );
    }
    var leftFrame = source.duplicate();
    var rightFrame = source.duplicate();
    removeCharactersAfter(leftFrame, splitAt);
    removeLeadingCharacters(rightFrame, splitAt);
    alignFrame(leftFrame, originalBounds, "LEFT", "TOP");
    alignFrame(rightFrame, originalBounds, "RIGHT", "TOP");
    renameCanonicalFrame(leftFrame, leftName, layer);
    renameCanonicalFrame(rightFrame, rightName, layer);
    source.remove();
    return {left: leftFrame, right: rightFrame};
  }

  function configureRouteFrames(doc, splitAt, layer) {
    var sources = findNamedTextFrames(doc, "walk_route");
    if (sources.length === 1) {
      return splitStyledFrame(sources[0], splitAt, "railway", "line", layer);
    }
    if (sources.length !== 2) {
      throw new Error("Expected one unsplit or two prepared walk_route frames, actual=" + sources.length);
    }
    sources.sort(function (left, right) {
      return boundsObject(left).left - boundsObject(right).left;
    });
    return {
      left: renameCanonicalFrame(sources[0], "railway", layer),
      right: renameCanonicalFrame(sources[1], "line", layer)
    };
  }

  function configureLifeInformationFrames(doc, displayMap, layer, config) {
    var sources = findNamedTextFrames(doc, "life_information_full");
    if (sources.length === 2) {
      sources.sort(function (left, right) {
        return boundsObject(left).left - boundsObject(right).left;
      });
      var preparedName = renameCanonicalFrame(sources[0], "life_information_name", layer);
      var preparedDistance = renameCanonicalFrame(sources[1], "life_information_distance", layer);
      setJustification(preparedName, Justification.LEFT);
      setJustification(preparedDistance, Justification.RIGHT);
      return {name: preparedName, distance: preparedDistance};
    }
    if (sources.length !== 1) {
      throw new Error("Expected one unsplit or two prepared life_information_full frames, actual=" + sources.length);
    }
    var source = sources[0];
    var nameFrame = source.duplicate();
    var distanceFrame = source.duplicate();
    source.remove();
    setCanonicalFrame(
      nameFrame,
      "life_information_name",
      displayMap.life_information_name,
      layer,
      findSlot(config, "life_information_name"),
      Justification.LEFT,
      6.688
    );
    alignFrame(nameFrame, findSlot(config, "life_information_name"), "LEFT", "TOP");
    setCanonicalFrame(
      distanceFrame,
      "life_information_distance",
      displayMap.life_information_distance,
      layer,
      findSlot(config, "life_information_distance"),
      Justification.RIGHT,
      6.688
    );
    alignFrame(distanceFrame, findSlot(config, "life_information_distance"), "RIGHT", "TOP");
    return {name: nameFrame, distance: distanceFrame};
  }

  function preserveFixedStationLabel(doc, spec) {
    var target = normalizeBounds(spec);
    var matches = [];
    for (var index = 0; index < doc.textFrames.length; index++) {
      var frame = doc.textFrames[index];
      if (normalizeText(frame.contents) !== normalizeText(spec.contents)) continue;
      var bounds;
      try { bounds = boundsObject(frame); } catch (_) { continue; }
      if (overlapArea(target, bounds) <= 0) continue;
      matches.push(frame);
    }
    if (matches.length !== 1) {
      throw new Error("Expected one structurally located fixed station label, actual=" + matches.length);
    }
    var fixedLayer = findOrCreateTopLayer(doc, spec.layerName || "背景_固定テキスト");
    fixedLayer.locked = false;
    fixedLayer.visible = true;
    var fixedFrame = matches[0];
    unlockAncestorChain(fixedFrame);
    fixedFrame.name = String(spec.name || "station_name_suffix");
    fixedFrame.note = "auto-flyer fixed text frame";
    fixedFrame.move(fixedLayer, ElementPlacement.PLACEATBEGINNING);
    return fixedFrame;
  }

  function mergeRoomTypeFrames(numberFrame, suffixFrame, text, layer, style) {
    unlockAncestorChain(numberFrame);
    unlockAncestorChain(suffixFrame);
    numberFrame.contents = toIllustratorText(text);
    renameCanonicalFrame(numberFrame, "room_type", layer);
    setJustification(numberFrame, Justification.LEFT);
    for (var index = 0; index < numberFrame.characters.length; index++) {
      var attributes = numberFrame.characters[index].characterAttributes;
      var isSuffix = index > 0;
      attributes.size = Number(isSuffix ? style.suffixFontSize : style.numberFontSize);
      attributes.horizontalScale = Number(isSuffix ? style.suffixHorizontalScale : style.numberHorizontalScale);
      attributes.verticalScale = Number(isSuffix ? style.suffixVerticalScale : style.numberVerticalScale);
      attributes.baselineShift = Number(isSuffix ? style.suffixBaselineShift : style.numberBaselineShift);
      attributes.tracking = Number(isSuffix ? style.suffixTracking : style.numberTracking);
    }
    suffixFrame.remove();
    return numberFrame;
  }

  function appendRoomSizeUnit(frame, text, layer, style) {
    unlockAncestorChain(frame);
    frame.contents = toIllustratorText(text);
    renameCanonicalFrame(frame, "room_size", layer);
    if (frame.characters.length > 0) {
      var unit = frame.characters[frame.characters.length - 1].characterAttributes;
      unit.size = Number(style.fontSize);
      unit.horizontalScale = Number(style.horizontalScale);
      unit.verticalScale = Number(style.verticalScale);
      unit.baselineShift = Number(style.baselineShift);
      unit.tracking = Number(style.tracking);
    }
    return frame;
  }

  function resolveLayer(item) {
    var current = item;
    for (var depth = 0; current && depth < 30; depth++) {
      if (String(current.typename || "") === "Layer") return current;
      try { current = current.parent; } catch (_) { break; }
    }
    return null;
  }

  function findNearestGroup(doc, targetSpec) {
    var target = normalizeBounds(targetSpec);
    var targetArea = Math.max(1, width(target) * height(target));
    var best = null;
    var bestScore = -Number.MAX_VALUE;
    for (var index = 0; index < doc.groupItems.length; index++) {
      var group = doc.groupItems[index];
      var candidate;
      try { candidate = boundsObject(group); } catch (_) { continue; }
      var candidateArea = Math.max(1, width(candidate) * height(candidate));
      var overlapScore = overlapArea(target, candidate) / targetArea;
      var sizePenalty = Math.abs(Math.log(candidateArea / targetArea));
      var distancePenalty = centerDistance(target, candidate) / 100;
      var score = overlapScore * 10 - sizePenalty - distancePenalty;
      if (score > bestScore) {
        best = group;
        bestScore = score;
      }
    }
    if (!best || bestScore < 4) throw new Error("Outline group not found for configured bounds");
    return best;
  }

  function removePathItemsInside(doc, targetSpec, layerName) {
    var target = normalizeBounds(targetSpec);
    var removed = 0;
    for (var index = doc.pathItems.length - 1; index >= 0; index--) {
      var item = doc.pathItems[index];
      var layer = resolveLayer(item);
      if (layerName && (!layer || String(layer.name || "") !== layerName)) continue;
      var bounds;
      try { bounds = boundsObject(item); } catch (_) { continue; }
      if (bounds.left < target.left || bounds.right > target.right ||
          bounds.top > target.top || bounds.bottom < target.bottom) continue;
      unlockAncestorChain(item);
      item.remove();
      removed++;
    }
    return removed;
  }

  function removeTextFramesInside(doc, targetSpec, contents) {
    var target = normalizeBounds(targetSpec);
    var normalizedContents = normalizeText(contents);
    var removed = 0;
    for (var index = doc.textFrames.length - 1; index >= 0; index--) {
      var frame = doc.textFrames[index];
      if (normalizeText(frame.contents) !== normalizedContents) continue;
      var bounds;
      try { bounds = boundsObject(frame); } catch (_) { continue; }
      if (overlapArea(target, bounds) <= 0) continue;
      unlockAncestorChain(frame);
      frame.remove();
      removed++;
    }
    return removed;
  }

  function addInvisibleRect(layer, spec, note) {
    var bounds = normalizeBounds(spec);
    var rect = layer.pathItems.rectangle(
      bounds.top,
      bounds.left,
      width(bounds),
      height(bounds)
    );
    rect.name = String(spec.name || "");
    rect.note = note;
    rect.filled = false;
    rect.stroked = false;
    rect.guides = false;
    rect.clipping = false;
    return rect;
  }

  function assertCanonicalTextFrames(doc, names, derivedNames) {
    var counts = {};
    for (var index = 0; index < doc.textFrames.length; index++) {
      var name = String(doc.textFrames[index].name || "");
      if (!name) continue;
      counts[name] = (counts[name] || 0) + 1;
    }
    for (var nameIndex = 0; nameIndex < names.length; nameIndex++) {
      var canonicalName = names[nameIndex];
      if (counts[canonicalName] !== 1) {
        throw new Error(
          "Expected exactly one TextFrame named " + canonicalName + ", actual=" +
          String(counts[canonicalName] || 0)
        );
      }
    }
    for (var derivedIndex = 0; derivedIndex < derivedNames.length; derivedIndex++) {
      var derivedName = derivedNames[derivedIndex];
      if (counts[derivedName] !== 1) {
        throw new Error(
          "Expected exactly one template-derived TextFrame named " + derivedName + ", actual=" +
          String(counts[derivedName] || 0)
        );
      }
    }
    var legacyNames = [
      "completion_date_and_is_it_done",
      "completion_date_status",
      "railway_and_line",
      "walk_route",
      "station_name_with_brackets",
      "station_name_quoted",
      "walking_time_normal",
      "room_type_suffix",
      "life_information_full",
      "point2_bullet",
      "point3_bullet",
      "room_name_inline"
    ];
    for (var legacyIndex = 0; legacyIndex < legacyNames.length; legacyIndex++) {
      if (counts[legacyNames[legacyIndex]]) {
        throw new Error("Legacy TextFrame name remains: " + legacyNames[legacyIndex]);
      }
    }
  }

  function exportThumbnail(doc, outputFile) {
    ensureParentFolder(outputFile);
    var options = new ExportOptionsJPEG();
    options.antiAliasing = true;
    options.artBoardClipping = true;
    options.qualitySetting = 85;
    options.horizontalScale = 100;
    options.verticalScale = 100;
    doc.exportFile(outputFile, ExportType.JPEG, options);
  }

  if (!scriptArguments.length) throw new Error("Config path argument is required");
  var configFile = new File(scriptArguments[0]);
  if (!configFile.exists) throw new Error("Config not found: " + configFile.fsName);
  var config = readJson(configFile);
  var inputFile = new File(resolvePath(config.inputAi, configFile.parent));
  var outputFile = new File(resolvePath(config.outputAi, configFile.parent));
  var thumbnailFile = new File(resolvePath(config.thumbnailJpeg, configFile.parent));
  var payloadFile = new File(resolvePath(config.sourceReferencePayload, configFile.parent));
  var logFile = new File(outputFile.parent.fsName + "/patch_normal_01.log");
  if (!inputFile.exists) throw new Error("Input AI not found: " + inputFile.fsName);
  if (!payloadFile.exists) throw new Error("Source reference payload not found: " + payloadFile.fsName);
  ensureParentFolder(outputFile);
  ensureParentFolder(logFile);
  var sourcePayload = readJson(payloadFile);
  var displayMap = sourcePayload.displayTextMap || {};
  var canonicalNames = [];
  for (var slotIndex = 0; slotIndex < config.textSlots.length; slotIndex++) {
    canonicalNames.push(String(config.textSlots[slotIndex].name));
  }
  var derivedNames = [];
  var derivedSlots = config.templateDerivedTextSlots || [];
  for (var derivedSlotIndex = 0; derivedSlotIndex < derivedSlots.length; derivedSlotIndex++) {
    derivedNames.push(String(derivedSlots[derivedSlotIndex].name));
  }

  var previousInteractionLevel = app.userInteractionLevel;
  var previousDialogs = app.displayDialogs;
  var doc = null;
  try {
    try { app.userInteractionLevel = UserInteractionLevel.DONTDISPLAYALERTS; } catch (_) {}
    try { app.displayDialogs = DialogModes.NO; } catch (_) {}
    appendLog(logFile, "start normal-01 18-key patch");
    app.open(inputFile);
    doc = app.activeDocument;
    removeTopLayer(doc, "__text_bounds_debug__");
    removeTopLayer(doc, "__plan_bounds_debug__");

    var textLayer = findOrCreateTopLayer(doc, config.textLayerName || "テキスト");
    var backgroundLayer = findOrCreateTopLayer(doc, config.backgroundLayerName || "背景");
    textLayer.locked = false;
    textLayer.visible = true;
    backgroundLayer.locked = false;
    backgroundLayer.visible = true;

    var completionSource = findNamedTextFrame(doc, "completion_date_status");
    appendLog(logFile, "step completion start");
    var completionDateFrame = completionSource;
    var isItDoneFrame = completionSource.duplicate();
    renameCanonicalFrame(completionDateFrame, "completion_date", textLayer);
    alignFrame(completionDateFrame, findSlot(config, "completion_date"), "LEFT", "TOP");
    isItDoneFrame.contents = toIllustratorText(displayMap.is_it_done);
    setJustification(isItDoneFrame, Justification.LEFT);
    renameCanonicalFrame(isItDoneFrame, "is_it_done", textLayer);
    alignFrame(isItDoneFrame, findSlot(config, "is_it_done"), "LEFT", "TOP");
    isItDoneFrame.opacity = 0;
    appendLog(logFile, "step completion done");

    appendLog(logFile, "step route start");
    var routeFrames = configureRouteFrames(doc, Number(config.routeSplitAt), textLayer);
    setJustification(routeFrames.left, Justification.RIGHT);
    setJustification(routeFrames.right, Justification.LEFT);
    appendLog(logFile, "step route done");

    appendLog(logFile, "step life start");
    configureLifeInformationFrames(doc, displayMap, textLayer, config);
    appendLog(logFile, "step life done");

    appendLog(logFile, "step property version start");
    var propertyVersionOutline = findNearestGroup(doc, config.propertyVersionOutlineBounds);
    unlockAncestorChain(propertyVersionOutline);
    propertyVersionOutline.name = "property_version__renovation_outline";
    propertyVersionOutline.note = "normal-01 original RENOVATION outline";
    propertyVersionOutline.move(backgroundLayer, ElementPlacement.PLACEATBEGINNING);

    var addressFrame = findNamedTextFrame(doc, "address");
    renameCanonicalFrame(addressFrame, "address", textLayer);
    var propertyVersionFrame = findNamedTextFrame(doc, "point1").duplicate();
    setCanonicalFrame(
      propertyVersionFrame,
      "property_version",
      displayMap.property_version,
      textLayer,
      findSlot(config, "property_version"),
      Justification.CENTER,
      32
    );
    try { propertyVersionFrame.textRange.characterAttributes.textFont = app.textFonts.getByName("TimesNewRomanPSMT"); } catch (_) {}
    propertyVersionFrame.opacity = 0;
    appendLog(logFile, "step property version done");

    appendLog(logFile, "step property type start");
    var propertyTypeOutline = findNearestGroup(doc, config.propertyTypeOutlineBounds);
    unlockAncestorChain(propertyTypeOutline);
    propertyTypeOutline.name = "property_type__renovation_outline";
    propertyTypeOutline.note = "normal-01 original RENOVATION property-type outline";
    propertyTypeOutline.move(backgroundLayer, ElementPlacement.PLACEATBEGINNING);
    var propertyTypeFrame = findNamedTextFrame(doc, "point1").duplicate();
    setCanonicalFrame(
      propertyTypeFrame,
      "property_type",
      normalizeText(displayMap.property_type).replace(/\n/g, ""),
      textLayer,
      findSlot(config, "property_type"),
      Justification.CENTER,
      9.5
    );
    propertyTypeFrame.opacity = 0;
    appendLog(logFile, "step property type done");

    appendLog(logFile, "step room type start");
    mergeRoomTypeFrames(
      findNamedTextFrame(doc, "room_type"),
      findNamedTextFrame(doc, "room_type_suffix"),
      displayMap.room_type,
      textLayer,
      config.roomTypeStyle
    );
    appendLog(logFile, "step room type done");

    appendLog(logFile, "step room size start");
    renameCanonicalFrame(
      findNamedTextFrame(doc, "room_size"),
      "room_size",
      textLayer
    );
    appendLog(logFile, "step room size done");

    appendLog(logFile, "step station start");
    preserveFixedStationLabel(doc, config.fixedStationLabel);
    renameCanonicalFrame(
      findNamedTextFrame(doc, "station_name_quoted"),
      "station_name",
      textLayer
    );
    renameCanonicalFrame(
      findNamedTextFrame(doc, "walking_time_normal"),
      "walking_time",
      textLayer
    );
    appendLog(logFile, "step station done");

    appendLog(logFile, "step remaining frames start");
    renameCanonicalFrame(
      findNamedTextFrame(doc, "price"),
      "price",
      textLayer
    );
    renameCanonicalFrame(
      findNamedTextFrame(doc, "detail"),
      "detail",
      textLayer
    );
    renameCanonicalFrame(
      findNamedTextFrame(doc, "point3_bullet"),
      "point3",
      textLayer
    );
    renameCanonicalFrame(
      findNamedTextFrame(doc, "point2_bullet"),
      "point2",
      textLayer
    );
    renameCanonicalFrame(
      findNamedTextFrame(doc, "point1"),
      "point1",
      textLayer
    );
    renameCanonicalFrame(
      findNamedTextFrame(doc, "room_name_inline"),
      "room_name",
      textLayer
    );
    appendLog(logFile, "step remaining frames done");

    appendLog(logFile, "step assertions start");
    assertCanonicalTextFrames(doc, canonicalNames, derivedNames);
    appendLog(logFile, "step assertions done");

    var debugLayer = doc.layers.add();
    debugLayer.name = "__text_bounds_debug__";
    for (var debugIndex = 0; debugIndex < config.textSlots.length; debugIndex++) {
      addInvisibleRect(debugLayer, config.textSlots[debugIndex], "auto-flyer logical bounds");
    }
    for (var derivedDebugIndex = 0; derivedDebugIndex < derivedSlots.length; derivedDebugIndex++) {
      addInvisibleRect(debugLayer, derivedSlots[derivedDebugIndex], "auto-flyer template-derived logical bounds");
    }
    var planLayer = doc.layers.add();
    planLayer.name = "__plan_bounds_debug__";
    addInvisibleRect(planLayer, config.planBounds, "auto-flyer plan placement bounds");
    appendLog(logFile, "step save start");

    if (outputFile.exists) outputFile.remove();
    var saveOptions = new IllustratorSaveOptions();
    saveOptions.pdfCompatible = true;
    saveOptions.compressed = true;
    doc.saveAs(outputFile, saveOptions);
    exportThumbnail(doc, thumbnailFile);
    appendLog(logFile, "saved output=" + outputFile.fsName);
    appendLog(logFile, "canonicalTextFrames=" + canonicalNames.length);
    appendLog(logFile, "templateDerivedTextFrames=" + derivedNames.length);
    return "normal-01 prepared canonicalTextFrames=" + canonicalNames.length +
      " templateDerivedTextFrames=" + derivedNames.length + " output=" + outputFile.fsName;
  } catch (error) {
    appendLog(logFile, "[ERROR] " + (error && error.message ? error.message : error));
    throw error;
  } finally {
    try { if (doc) doc.close(SaveOptions.DONOTSAVECHANGES); } catch (_) {}
    try { app.userInteractionLevel = previousInteractionLevel; } catch (_) {}
    try { app.displayDialogs = previousDialogs; } catch (_) {}
  }
})(
  typeof NORMAL_01_18_KEY_PATCH_ARGUMENTS !== "undefined" ?
    NORMAL_01_18_KEY_PATCH_ARGUMENTS :
    (typeof arguments !== "undefined" ? arguments : [])
);
