/*
 * Prepare an untouched Illustrator file as a runtime base template.
 *
 * Usage from AppleScript:
 *   tell application id "com.adobe.illustrator" to do javascript
 *     (POSIX file ".../prepare_ai_base_template.jsx")
 *     with arguments {".../prepare_ai_base_template.config.json"}
 *
 * Composite source TextFrames may be split only when the config declares an
 * explicit operation and the resulting independent frames preserve the
 * same-content raster contract.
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
    if (!file.open("r")) throw new Error("Cannot open config: " + file.fsName);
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

  function normalizeText(value) {
    return String(value || "").replace(/\r\n/g, "\n").replace(/\r/g, "\n");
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

  function overlapArea(left, right) {
    var width = Math.max(0, Math.min(left.right, right.right) - Math.max(left.left, right.left));
    var height = Math.max(0, Math.min(left.top, right.top) - Math.max(left.bottom, right.bottom));
    return width * height;
  }

  function centerDistance(left, right) {
    var leftX = (left.left + left.right) / 2;
    var leftY = (left.top + left.bottom) / 2;
    var rightX = (right.left + right.right) / 2;
    var rightY = (right.top + right.bottom) / 2;
    var deltaX = leftX - rightX;
    var deltaY = leftY - rightY;
    return Math.sqrt(deltaX * deltaX + deltaY * deltaY);
  }

  function logicalBounds(spec) {
    var source = spec.bounds || spec;
    return {
      left: Number(source.left),
      top: Number(source.top),
      right: Number(source.right),
      bottom: Number(source.bottom)
    };
  }

  function findTextFrame(doc, spec) {
    var token = normalizeText(spec.token);
    var exact = spec.exact === true;
    var target = logicalBounds(spec);
    var best = null;
    var bestOverlap = -1;
    var bestDistance = Number.MAX_VALUE;
    for (var index = 0; index < doc.textFrames.length; index++) {
      var frame = doc.textFrames[index];
      var contents = normalizeText(frame.contents);
      if (token && (exact ? contents !== token : contents.indexOf(token) < 0)) continue;
      var frameBounds;
      try { frameBounds = boundsObject(frame); } catch (_) { continue; }
      var overlap = overlapArea(target, frameBounds);
      var distance = centerDistance(target, frameBounds);
      if (overlap > bestOverlap + 0.001 ||
          (Math.abs(overlap - bestOverlap) <= 0.001 && distance < bestDistance)) {
        best = frame;
        bestOverlap = overlap;
        bestDistance = distance;
      }
    }
    if (!best) throw new Error("Text frame not found: " + spec.name + " token=" + spec.token);
    return best;
  }

  function findNamedTextFrame(doc, name) {
    var target = String(name || "");
    for (var index = 0; index < doc.textFrames.length; index++) {
      if (String(doc.textFrames[index].name || "") === target) return doc.textFrames[index];
    }
    return null;
  }

  function removeCharactersAfter(frame, keepCount) {
    var keep = Math.max(0, Math.floor(Number(keepCount) || 0));
    while (frame.characters.length > keep) {
      frame.characters[frame.characters.length - 1].remove();
    }
  }

  function removeLeadingCharacters(frame, count) {
    var remaining = Math.max(0, Math.floor(Number(count) || 0));
    while (remaining > 0 && frame.characters.length > 0) {
      frame.characters[0].remove();
      remaining--;
    }
  }

  function normalizeFrameScaleToFontSizePreservingBounds(frame, targetBounds) {
    for (var characterIndex = 0; characterIndex < frame.characters.length; characterIndex++) {
      var attributes = frame.characters[characterIndex].characterAttributes;
      var size = Number(attributes.size);
      var horizontalScale = Number(attributes.horizontalScale);
      var verticalScale = Number(attributes.verticalScale);
      if (!(size > 0) || !(horizontalScale > 0) || !(verticalScale > 0)) {
        throw new Error("Invalid character scale values in split frame");
      }
      attributes.size = size * verticalScale / 100;
      attributes.horizontalScale = horizontalScale * 100 / verticalScale;
      attributes.verticalScale = 100;
      attributes.baselineShift = 0;
    }
    var normalizedBounds = boundsObject(frame);
    frame.translate(
      targetBounds.left - normalizedBounds.left,
      targetBounds.top - normalizedBounds.top
    );
  }

  function splitTextFrameIntoNumberAndSuffix(doc, spec) {
    var frame = findTextFrame(doc, spec);
    var splitAt = Math.max(1, Math.floor(Number(spec.splitAt) || 1));
    if (splitAt >= frame.characters.length) {
      throw new Error("Invalid text-frame split index: " + spec.token);
    }
    var originalBounds = boundsObject(frame);
    var numberFrame = frame.duplicate();
    var suffixFrame = frame.duplicate();
    removeCharactersAfter(numberFrame, splitAt);
    removeLeadingCharacters(suffixFrame, splitAt);

    // Removing the leading run re-anchors point text. Restore the suffix to
    // the original combined frame's right and bottom edges before rewriting
    // scale-based glyph size, then preserve those restored visual bounds.
    var isolatedSuffixBounds = boundsObject(suffixFrame);
    suffixFrame.translate(
      originalBounds.right - isolatedSuffixBounds.right,
      originalBounds.bottom - isolatedSuffixBounds.bottom
    );
    var targetSuffixBounds = boundsObject(suffixFrame);
    if (spec.normalizeSuffixScaleToFontSize === true) {
      normalizeFrameScaleToFontSizePreservingBounds(suffixFrame, targetSuffixBounds);
    }
    var suffixOffsetX = Number(spec.suffixOffsetX || 0);
    var suffixOffsetY = Number(spec.suffixOffsetY || 0);
    if (!isFinite(suffixOffsetX) || !isFinite(suffixOffsetY)) {
      throw new Error("Invalid suffix frame offset: " + spec.token);
    }
    if (Math.abs(suffixOffsetX) > 0.0001 || Math.abs(suffixOffsetY) > 0.0001) {
      suffixFrame.translate(suffixOffsetX, suffixOffsetY);
    }
    numberFrame.name = String(spec.numberName || "room_type");
    suffixFrame.name = String(spec.suffixName || "room_type_suffix");
    frame.remove();
    return 1;
  }

  function applyTextFrameSplits(doc, config) {
    var splits = config.textFrameSplits || [];
    var splitCount = 0;
    for (var splitIndex = 0; splitIndex < splits.length; splitIndex++) {
      var split = splits[splitIndex] || {};
      if (split.operation !== "number_and_suffix") {
        throw new Error("Unsupported text-frame split operation: " + split.operation);
      }
      splitCount += splitTextFrameIntoNumberAndSuffix(doc, split);
    }
    return splitCount;
  }

  function normalizeCharacterScaleToFontSize(character) {
    var attributes = character.characterAttributes;
    var size = Number(attributes.size);
    var horizontalScale = Number(attributes.horizontalScale);
    var verticalScale = Number(attributes.verticalScale);
    var baselineShift = Number(attributes.baselineShift);
    if (!(size > 0) || !(horizontalScale > 0) || !(verticalScale > 0)) {
      throw new Error("Invalid character scale values");
    }
    if (isFinite(baselineShift) && Math.abs(baselineShift) > 0.001) {
      throw new Error(
        "normalize_scale_to_font_size cannot preserve non-zero baselineShift: " +
        baselineShift + "pt. Split independently positioned text or declare a supported vertical-offset capability."
      );
    }

    // Preserve rendered size only when there is no independent vertical
    // offset to lose. A font-size conversion cannot reproduce baselineShift.
    attributes.size = size * verticalScale / 100;
    attributes.horizontalScale = horizontalScale * 100 / verticalScale;
    attributes.verticalScale = 100;
    attributes.baselineShift = 0;
  }

  function applyCharacterStyleRewrites(doc, config) {
    var rewrites = config.characterStyleRewrites || [];
    var rewritten = 0;
    for (var rewriteIndex = 0; rewriteIndex < rewrites.length; rewriteIndex++) {
      var rewrite = rewrites[rewriteIndex] || {};
      var frame = findNamedTextFrame(doc, rewrite.name);
      if (!frame) throw new Error("Text frame not found for style rewrite: " + rewrite.name);
      var start = Math.max(0, Math.floor(Number(rewrite.start) || 0));
      var end = Math.min(
        frame.characters.length,
        Math.max(start, Math.floor(Number(rewrite.end) || frame.characters.length))
      );
      if (end <= start) throw new Error("Empty character style rewrite: " + rewrite.name);
      for (var characterIndex = start; characterIndex < end; characterIndex++) {
        if (rewrite.operation === "normalize_scale_to_font_size") {
          normalizeCharacterScaleToFontSize(frame.characters[characterIndex]);
        } else {
          throw new Error("Unsupported character style rewrite operation: " + rewrite.operation);
        }
        rewritten++;
      }
    }
    return rewritten;
  }

  function findRasterItem(doc, spec) {
    var target = logicalBounds(spec);
    var best = null;
    var bestOverlap = -1;
    var bestDistance = Number.MAX_VALUE;
    for (var index = 0; index < doc.rasterItems.length; index++) {
      var item = doc.rasterItems[index];
      var itemBounds;
      try { itemBounds = boundsObject(item); } catch (_) { continue; }
      var overlap = overlapArea(target, itemBounds);
      var distance = centerDistance(target, itemBounds);
      if (overlap > bestOverlap + 0.001 ||
          (Math.abs(overlap - bestOverlap) <= 0.001 && distance < bestDistance)) {
        best = item;
        bestOverlap = overlap;
        bestDistance = distance;
      }
    }
    if (!best) throw new Error("Raster item not found: " + spec.name);
    return best;
  }

  function removeTopLayer(doc, name) {
    for (var index = doc.layers.length - 1; index >= 0; index--) {
      if (String(doc.layers[index].name || "") !== name) continue;
      try { doc.layers[index].locked = false; } catch (_) {}
      try { doc.layers[index].visible = true; } catch (_) {}
      doc.layers[index].remove();
    }
  }

  function renameTopLayer(doc, sourceName, targetName) {
    var source = String(sourceName || "");
    var target = String(targetName || "");
    if (!source || !target || source === target) return false;
    for (var index = 0; index < doc.layers.length; index++) {
      if (String(doc.layers[index].name || "") !== source) continue;
      doc.layers[index].name = target;
      return true;
    }
    throw new Error("Top layer not found for rename: " + source);
  }

  function findTopLayer(doc, name) {
    var target = String(name || "");
    for (var index = 0; index < doc.layers.length; index++) {
      if (String(doc.layers[index].name || "") === target) return doc.layers[index];
    }
    return null;
  }

  function movePlanGroupsToCleanupLayer(doc, config) {
    var specs = config.planCleanupGroups || [];
    if (!specs.length) return 0;
    var sourceLayer = findTopLayer(doc, config.planSourceLayerName);
    if (!sourceLayer) throw new Error("Plan source layer not found: " + config.planSourceLayerName);
    var cleanupName = String(config.planCleanupLayerName || "図面");
    var cleanupLayer = findTopLayer(doc, cleanupName);
    if (!cleanupLayer) {
      cleanupLayer = doc.layers.add();
      cleanupLayer.name = cleanupName;
      var placement = String(config.planCleanupLayerPlacement || "AFTER").toUpperCase();
      try {
        cleanupLayer.move(
          sourceLayer,
          placement === "BEFORE" ? ElementPlacement.PLACEBEFORE : ElementPlacement.PLACEAFTER
        );
      } catch (_) {}
    }
    var moved = 0;
    for (var specIndex = 0; specIndex < specs.length; specIndex++) {
      var target = logicalBounds(specs[specIndex]);
      var best = null;
      var bestDistance = Number.MAX_VALUE;
      for (var groupIndex = 0; groupIndex < sourceLayer.groupItems.length; groupIndex++) {
        var group = sourceLayer.groupItems[groupIndex];
        if (group.parent !== sourceLayer) continue;
        var groupBounds;
        try { groupBounds = boundsObject(group); } catch (_) { continue; }
        var distance = centerDistance(target, groupBounds);
        if (distance < bestDistance) {
          best = group;
          bestDistance = distance;
        }
      }
      if (!best) throw new Error("Plan cleanup group not found at index " + specIndex);
      best.move(cleanupLayer, ElementPlacement.PLACEATEND);
      moved++;
    }
    return moved;
  }

  function nameConfiguredGroups(doc, config) {
    var specs = config.namedGroups || [];
    var named = 0;
    for (var specIndex = 0; specIndex < specs.length; specIndex++) {
      var spec = specs[specIndex];
      var sourceLayer = findTopLayer(doc, spec.sourceLayerName || config.planSourceLayerName);
      if (!sourceLayer) throw new Error("Named-group source layer not found at index " + specIndex);
      var target = logicalBounds(spec);
      var best = null;
      var bestDistance = Number.MAX_VALUE;
      for (var groupIndex = 0; groupIndex < sourceLayer.groupItems.length; groupIndex++) {
        var group = sourceLayer.groupItems[groupIndex];
        if (group.parent !== sourceLayer) continue;
        var groupBounds;
        try { groupBounds = boundsObject(group); } catch (_) { continue; }
        var distance = centerDistance(target, groupBounds);
        if (distance < bestDistance) {
          best = group;
          bestDistance = distance;
        }
      }
      if (!best) throw new Error("Named group not found at index " + specIndex);
      moveItemToDestinationLayer(doc, best, spec);
      best.name = String(spec.name || "");
      best.note = String(spec.note || "auto-flyer named group");
      named++;
    }
    return named;
  }

  function moveItemToDestinationLayer(doc, item, spec) {
    var layerName = String(spec.destinationLayerName || "");
    if (!layerName) return false;
    var destination = findTopLayer(doc, layerName);
    if (!destination) {
      destination = doc.layers.add();
      destination.name = layerName;
      var placement = String(spec.destinationLayerPlacement || "").toUpperCase();
      var reference = findTopLayer(doc, spec.destinationLayerReference || "");
      if (reference && (placement === "BEFORE" || placement === "AFTER")) {
        try {
          destination.move(
            reference,
            placement === "BEFORE" ? ElementPlacement.PLACEBEFORE : ElementPlacement.PLACEAFTER
          );
        } catch (_) {}
      } else if (placement === "BOTTOM") {
        var bottomLayer = doc.layers[doc.layers.length - 1];
        if (bottomLayer && bottomLayer !== destination) {
          try { destination.move(bottomLayer, ElementPlacement.PLACEAFTER); } catch (_) {}
        }
      }
    }
    item.move(destination, ElementPlacement.PLACEATEND);
    return true;
  }

  function unlockAncestorChain(item) {
    var current = item;
    while (current) {
      var currentType = String(current.typename || "");
      if (currentType === "Document") break;
      try { current.locked = false; } catch (_) {}
      if (currentType === "Layer") break;
      try { current = current.parent; } catch (_) { break; }
    }
  }

  function nameNearestClippedAncestor(item, name) {
    var current;
    try { current = item.parent; } catch (_) { return false; }
    while (current) {
      var currentType = String(current.typename || "");
      if (currentType === "Layer" || currentType === "Document") break;
      if (currentType === "GroupItem" && current.clipped === true) {
        current.name = String(name || "");
        return true;
      }
      try { current = current.parent; } catch (_) { break; }
    }
    return false;
  }

  function sendConfiguredLayersToBack(doc, names) {
    var configured = names || [];
    for (var index = 0; index < configured.length; index++) {
      var layer = findTopLayer(doc, configured[index]);
      if (!layer) throw new Error("Layer not found for send-to-back: " + configured[index]);
      var bottomLayer = doc.layers[doc.layers.length - 1];
      if (bottomLayer && bottomLayer !== layer) {
        layer.move(bottomLayer, ElementPlacement.PLACEAFTER);
      }
    }
  }

  function addDebugRect(layer, spec, guideType) {
    var bounds = logicalBounds(spec);
    var rect = layer.pathItems.rectangle(
      bounds.top,
      bounds.left,
      bounds.right - bounds.left,
      bounds.top - bounds.bottom
    );
    rect.name = String(spec.name || (guideType === "plan" ? "plan" : ""));
    rect.note = guideType === "plan" ?
      "auto-flyer plan placement bounds" :
      "auto-flyer logical bounds";
    var fillColor = new CMYKColor();
    fillColor.cyan = 0;
    fillColor.magenta = guideType === "plan" ? 23 : 20.975;
    fillColor.yellow = guideType === "plan" ? 66 : 9.381;
    fillColor.black = 0;
    var strokeColor = new CMYKColor();
    strokeColor.cyan = 0;
    strokeColor.magenta = 96.057;
    strokeColor.yellow = 94.693;
    strokeColor.black = 0;
    rect.filled = true;
    rect.fillColor = fillColor;
    rect.stroked = true;
    rect.strokeColor = strokeColor;
    rect.strokeWidth = 2;
    rect.opacity = 25;
    rect.guides = false;
    rect.clipping = false;
  }

  function waitForDocument(tries, interval) {
    for (var index = 0; index < tries; index++) {
      try {
        if (!app.documents.length) throw new Error("No document");
        var doc = app.activeDocument;
        var count = doc.pageItems.length;
        return doc;
      } catch (_) { $.sleep(interval); }
    }
    throw new Error("Document did not become ready");
  }

  if (!scriptArguments.length) throw new Error("Config path argument is required");
  var configFile = new File(scriptArguments[0]);
  if (!configFile.exists) throw new Error("Config not found: " + configFile.fsName);
  var config = readJson(configFile);
  var inputFile = new File(resolvePath(config.inputAi, configFile.parent));
  var outputFile = new File(resolvePath(config.outputAi, configFile.parent));
  if (!inputFile.exists) throw new Error("Input AI not found: " + inputFile.fsName);
  if (!outputFile.parent.exists) outputFile.parent.create();

  var previousInteractionLevel = app.userInteractionLevel;
  var previousDialogs = app.displayDialogs;
  var doc = null;
  try {
    try { app.userInteractionLevel = UserInteractionLevel.DONTDISPLAYALERTS; } catch (_) {}
    try { app.displayDialogs = DialogModes.NO; } catch (_) {}
    app.open(inputFile);
    doc = waitForDocument(2500, 200);
    removeTopLayer(doc, "__text_bounds_debug__");
    removeTopLayer(doc, "__plan_bounds_debug__");
    if (config.planCleanupGroups && config.planCleanupGroups.length) {
      movePlanGroupsToCleanupLayer(doc, config);
    } else if (config.planSourceLayerName) {
      renameTopLayer(doc, config.planSourceLayerName, config.planCleanupLayerName || "図面");
    }
    nameConfiguredGroups(doc, config);
    sendConfiguredLayersToBack(doc, config.sendLayersToBack);
    var splitTextFrameCount = applyTextFrameSplits(doc, config);

    for (var clearIndex = 0; clearIndex < doc.textFrames.length; clearIndex++) {
      var existingFrame = doc.textFrames[clearIndex];
      if (String(existingFrame.note || "") !== "auto-flyer source text frame") continue;
      existingFrame.name = "";
      existingFrame.note = "";
    }

    var textLayer = doc.layers.add();
    textLayer.name = "__text_bounds_debug__";
    var textSlots = config.textSlots || [];
    for (var textIndex = 0; textIndex < textSlots.length; textIndex++) {
      var textSpec = textSlots[textIndex];
      var frame = findTextFrame(doc, textSpec);
      moveItemToDestinationLayer(doc, frame, textSpec);
      frame.name = String(textSpec.name);
      frame.note = "auto-flyer source text frame";
      addDebugRect(textLayer, textSpec, "text");
    }
    var rewrittenCharacterCount = applyCharacterStyleRewrites(doc, config);

    var imageSlots = config.imageSlots || [];
    for (var imageIndex = 0; imageIndex < imageSlots.length; imageIndex++) {
      var imageSpec = imageSlots[imageIndex];
      var raster = findRasterItem(doc, imageSpec);
      if (imageSpec.unlockAncestorChain === true) unlockAncestorChain(raster);
      moveItemToDestinationLayer(doc, raster, imageSpec);
      raster.name = String(imageSpec.name);
      if (imageSpec.nameNearestClippedAncestor === true) {
        nameNearestClippedAncestor(raster, imageSpec.name);
      }
      raster.note = "auto-flyer replaceable image slot";
    }

    if (config.planBounds) {
      var planLayer = doc.layers.add();
      planLayer.name = "__plan_bounds_debug__";
      var planSpec = config.planBounds;
      if (!planSpec.name) planSpec.name = "plan";
      addDebugRect(planLayer, planSpec, "plan");
    }

    if (outputFile.exists) outputFile.remove();
    var saveOptions = new IllustratorSaveOptions();
    saveOptions.pdfCompatible = true;
    saveOptions.compressed = true;
    doc.saveAs(outputFile, saveOptions);
    return "prepared textSlots=" + textSlots.length +
      " imageSlots=" + imageSlots.length +
      " splitTextFrames=" + splitTextFrameCount +
      " rewrittenCharacters=" + rewrittenCharacterCount +
      " output=" + outputFile.fsName;
  } finally {
    try { if (doc) doc.close(SaveOptions.DONOTSAVECHANGES); } catch (_) {}
    try { app.userInteractionLevel = previousInteractionLevel; } catch (_) {}
    try { app.displayDialogs = previousDialogs; } catch (_) {}
  }
})(
  typeof PREPARE_AI_BASE_TEMPLATE_ARGUMENTS !== "undefined" ?
    PREPARE_AI_BASE_TEMPLATE_ARGUMENTS :
    (typeof arguments !== "undefined" ? arguments : [])
);
