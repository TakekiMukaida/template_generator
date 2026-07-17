/*
 * Build normal-03-v1 2026.07.18.1 from the immutable 2026.07.17.1 AI.
 *
 * The script edits only the configured input copy and writes a new output AI.
 * Generated bounds/metadata JSON remain downstream products and are never
 * read or patched here.
 */
(function (invocationArguments) {
  if (typeof DialogModes === "undefined") { var DialogModes = {NO: 3}; }

  function parseJson(text) {
    var cleaned = String(text || "").replace(/^\uFEFF/, "");
    if (typeof JSON !== "undefined" && JSON.parse) return JSON.parse(cleaned);
    return eval("(" + cleaned + ")");
  }

  function stringifyJson(value) {
    if (typeof JSON !== "undefined" && JSON.stringify) return JSON.stringify(value, null, 2);
    if (value === null) return "null";
    if (typeof value === "string") {
      return '"' + value.replace(/\\/g, "\\\\").replace(/"/g, '\\"')
        .replace(/\r/g, "\\r").replace(/\n/g, "\\n") + '"';
    }
    if (typeof value === "number" || typeof value === "boolean") return String(value);
    if (value instanceof Array) {
      var values = [];
      for (var index = 0; index < value.length; index++) values.push(stringifyJson(value[index]));
      return "[" + values.join(",") + "]";
    }
    var pairs = [];
    for (var key in value) {
      if (value.hasOwnProperty(key)) pairs.push(stringifyJson(key) + ":" + stringifyJson(value[key]));
    }
    return "{" + pairs.join(",") + "}";
  }

  function readJson(file) {
    file.encoding = "UTF-8";
    if (!file.open("r")) throw new Error("Cannot open config: " + file.fsName);
    var document = parseJson(file.read());
    file.close();
    return document;
  }

  function writeJson(file, value) {
    ensureParent(file);
    file.encoding = "UTF-8";
    if (!file.open("w")) throw new Error("Cannot write report: " + file.fsName);
    file.write(stringifyJson(value) + "\n");
    file.close();
  }

  function resolvePath(value, baseFolder) {
    var raw = String(value || "");
    if (/^(\/|[A-Za-z]:[\\\/])/.test(raw)) return raw;
    return baseFolder.fsName + "/" + raw.replace(/^\.\//, "");
  }

  function ensureParent(file) {
    if (!file.parent.exists && !file.parent.create()) {
      throw new Error("Cannot create folder: " + file.parent.fsName);
    }
  }

  function normalizeText(value) {
    return String(value || "").replace(/\r\n?/g, "\n");
  }

  function boundsObject(item) {
    var bounds = item.visibleBounds;
    return {
      left: Number(bounds[0]),
      top: Number(bounds[1]),
      right: Number(bounds[2]),
      bottom: Number(bounds[3]),
      width: Math.abs(Number(bounds[2]) - Number(bounds[0])),
      height: Math.abs(Number(bounds[1]) - Number(bounds[3]))
    };
  }

  function near(left, right, tolerance) {
    return Math.abs(Number(left) - Number(right)) <= Number(tolerance || 0.25);
  }

  function boundsNear(actual, expected, tolerance) {
    return near(actual.left, expected.left, tolerance) &&
      near(actual.top, expected.top, tolerance) &&
      near(actual.right, expected.right, tolerance) &&
      near(actual.bottom, expected.bottom, tolerance);
  }

  function findTopLayer(documentRef, name) {
    for (var index = 0; index < documentRef.layers.length; index++) {
      if (String(documentRef.layers[index].name || "") === String(name)) {
        return documentRef.layers[index];
      }
    }
    return null;
  }

  function requireTopLayer(documentRef, name) {
    var layer = findTopLayer(documentRef, name);
    if (layer) return layer;
    layer = documentRef.layers.add();
    layer.name = String(name);
    return layer;
  }

  function topLayerName(item) {
    var current = item;
    for (var depth = 0; current && depth < 30; depth++) {
      if (String(current.typename || "") === "Layer") return String(current.name || "");
      try { current = current.parent; } catch (_) { return ""; }
    }
    return "";
  }

  function findTextFrames(documentRef, name) {
    var matches = [];
    for (var index = 0; index < documentRef.textFrames.length; index++) {
      if (String(documentRef.textFrames[index].name || "") === String(name)) {
        matches.push(documentRef.textFrames[index]);
      }
    }
    return matches;
  }

  function findTextFramesByContents(documentRef, expectedContents) {
    var matches = [];
    for (var index = 0; index < documentRef.textFrames.length; index++) {
      if (normalizeText(documentRef.textFrames[index].contents) === normalizeText(expectedContents)) {
        matches.push(documentRef.textFrames[index]);
      }
    }
    return matches;
  }

  function requireTextFrame(documentRef, name, expectedContents) {
    var matches = findTextFrames(documentRef, name);
    // The true source artwork predates the named-frame convention. Its source
    // frames are located by immutable literal text before being renamed.
    if (matches.length === 0 && expectedContents !== undefined) {
      matches = findTextFramesByContents(documentRef, expectedContents);
    }
    if (matches.length !== 1) {
      throw new Error("Expected one TextFrame named or uniquely matching source text " + name + ", found " + matches.length);
    }
    if (expectedContents !== undefined &&
        normalizeText(matches[0].contents) !== normalizeText(expectedContents)) {
      throw new Error("Unexpected contents for " + name + ": " + normalizeText(matches[0].contents));
    }
    return matches[0];
  }

  function requireTargetNameAvailable(documentRef, targetName, allowedFrame) {
    var matches = findTextFrames(documentRef, targetName);
    for (var index = 0; index < matches.length; index++) {
      if (matches[index] !== allowedFrame) {
        throw new Error("Target TextFrame name already exists: " + targetName);
      }
    }
  }

  function moveToTextLayer(frame, textLayer) {
    try { frame.move(textLayer, ElementPlacement.PLACEATBEGINNING); } catch (_) {}
  }

  function alignCenter(frame, targetBounds) {
    var current = boundsObject(frame);
    var currentX = (current.left + current.right) / 2;
    var currentY = (current.top + current.bottom) / 2;
    var targetX = (Number(targetBounds.left) + Number(targetBounds.right)) / 2;
    var targetY = (Number(targetBounds.top) + Number(targetBounds.bottom)) / 2;
    frame.translate(targetX - currentX, targetY - currentY);
  }

  function alignLeftTop(frame, targetBounds) {
    var current = boundsObject(frame);
    frame.translate(Number(targetBounds.left) - current.left, Number(targetBounds.top) - current.top);
  }

  function alignRightTop(frame, targetBounds) {
    var current = boundsObject(frame);
    frame.translate(Number(targetBounds.right) - current.right, Number(targetBounds.top) - current.top);
  }

  function removeCharactersAfter(frame, keepCount) {
    while (frame.characters.length > keepCount) frame.characters[frame.characters.length - 1].remove();
  }

  function removeLeadingCharacters(frame, count) {
    var remaining = Number(count);
    while (remaining > 0 && frame.characters.length > 0) {
      frame.characters[0].remove();
      remaining--;
    }
  }

  function normalizeScaleToFontSizePreservingBounds(frame, targetBounds) {
    for (var index = 0; index < frame.characters.length; index++) {
      var attributes = frame.characters[index].characterAttributes;
      var size = Number(attributes.size);
      var horizontalScale = Number(attributes.horizontalScale);
      var verticalScale = Number(attributes.verticalScale);
      if (!(size > 0) || !(horizontalScale > 0) || !(verticalScale > 0)) {
        throw new Error("Invalid character scale values in " + frame.name);
      }
      attributes.size = size * verticalScale / 100;
      attributes.horizontalScale = horizontalScale * 100 / verticalScale;
      attributes.verticalScale = 100;
      attributes.baselineShift = 0;
    }
    alignLeftTop(frame, targetBounds);
  }

  function splitFrame(documentRef, textLayer, spec, report) {
    var source = requireTextFrame(documentRef, spec.from, spec.expectedContents);
    var splitAt = Number(spec.splitAt);
    if (!(splitAt > 0) || splitAt >= source.characters.length) {
      throw new Error("Invalid splitAt for " + spec.from);
    }
    requireTargetNameAvailable(documentRef, spec.leftName, source);
    requireTargetNameAvailable(documentRef, spec.rightName, source);
    var originalBounds = boundsObject(source);
    var leftFrame = source.duplicate();
    var rightFrame = source.duplicate();
    removeCharactersAfter(leftFrame, splitAt);
    removeLeadingCharacters(rightFrame, splitAt);
    alignLeftTop(leftFrame, originalBounds);
    var rightBounds = boundsObject(rightFrame);
    rightFrame.translate(
      originalBounds.right - rightBounds.right,
      originalBounds.bottom - rightBounds.bottom
    );
    moveToTextLayer(leftFrame, textLayer);
    moveToTextLayer(rightFrame, textLayer);
    leftFrame.name = String(spec.leftName);
    leftFrame.note = "auto-flyer source text frame";
    rightFrame.name = String(spec.rightName);
    rightFrame.note = "auto-flyer source text frame";
    leftFrame.translate(Number(spec.leftTranslateX || 0), Number(spec.leftTranslateY || 0));
    rightFrame.translate(Number(spec.rightTranslateX || 0), Number(spec.rightTranslateY || 0));
    source.remove();
    report.splitFrames.push({
      from: spec.from,
      left: {name: leftFrame.name, contents: normalizeText(leftFrame.contents), bounds: boundsObject(leftFrame)},
      right: {name: rightFrame.name, contents: normalizeText(rightFrame.contents), bounds: boundsObject(rightFrame)}
    });
  }

  function splitRoomType(documentRef, textLayer, spec, report) {
    var source = requireTextFrame(documentRef, spec.from, spec.expectedContents);
    if (spec.preserveWholeFrame === true) {
      requireTargetNameAvailable(documentRef, spec.numberName, source);
      source.name = String(spec.numberName);
      source.note = "auto-flyer source text frame";
      report.roomType = {
        number: {name: source.name, contents: normalizeText(source.contents), bounds: boundsObject(source)},
        suffix: null,
        preservation: "whole source frame retained; original character-scale runs remain authoritative"
      };
      return;
    }
    requireTargetNameAvailable(documentRef, spec.numberName, source);
    requireTargetNameAvailable(documentRef, spec.suffixName, source);
    var splitAt = Number(spec.splitAt || 1);
    var originalBounds = boundsObject(source);
    var numberFrame = source.duplicate();
    var suffixFrame = source.duplicate();
    removeCharactersAfter(numberFrame, splitAt);
    removeLeadingCharacters(suffixFrame, splitAt);
    alignLeftTop(numberFrame, originalBounds);
    var isolatedSuffix = boundsObject(suffixFrame);
    suffixFrame.translate(
      originalBounds.right - isolatedSuffix.right,
      originalBounds.bottom - isolatedSuffix.bottom
    );
    if (spec.normalizeSuffixScaleToFontSize === true) {
      normalizeScaleToFontSizePreservingBounds(suffixFrame, boundsObject(suffixFrame));
    }
    moveToTextLayer(numberFrame, textLayer);
    moveToTextLayer(suffixFrame, textLayer);
    numberFrame.name = String(spec.numberName);
    numberFrame.note = "auto-flyer source text frame";
    suffixFrame.name = String(spec.suffixName);
    suffixFrame.note = "auto-flyer linked suffix text frame";
    source.remove();
    report.roomType = {
      number: {name: numberFrame.name, contents: normalizeText(numberFrame.contents), bounds: boundsObject(numberFrame)},
      suffix: {name: suffixFrame.name, contents: normalizeText(suffixFrame.contents), bounds: boundsObject(suffixFrame)}
    };
  }

  function createStyledFrame(documentRef, textLayer, spec, targetBounds, report) {
    var styleSource = requireTextFrame(documentRef, spec.styleSourceFrame, spec.styleSourceExpectedContents);
    requireTargetNameAvailable(documentRef, spec.name, null);
    var frame = styleSource.duplicate();
    frame.contents = String(spec.contents);
    moveToTextLayer(frame, textLayer);
    frame.name = String(spec.name);
    frame.note = String(spec.note || "auto-flyer source text frame");
    if (spec.opacity !== undefined) frame.opacity = Number(spec.opacity);
    if (spec.characterStyle) {
      for (var characterIndex = 0; characterIndex < frame.characters.length; characterIndex++) {
        var attributes = frame.characters[characterIndex].characterAttributes;
        if (spec.characterStyle.postScriptName) attributes.textFont = app.textFonts.getByName(String(spec.characterStyle.postScriptName));
        attributes.size = Number(spec.characterStyle.fontSize);
        attributes.tracking = Number(spec.characterStyle.tracking);
        attributes.horizontalScale = Number(spec.characterStyle.horizontalScale);
        attributes.verticalScale = Number(spec.characterStyle.verticalScale);
        attributes.baselineShift = Number(spec.characterStyle.baselineShift);
      }
    }
    alignCenter(frame, targetBounds);
    report.createdFrames.push({
      name: frame.name,
      contents: normalizeText(frame.contents),
      opacity: Number(frame.opacity),
      bounds: boundsObject(frame)
    });
    return frame;
  }

  function removePropertyTypeOutline(documentRef, spec, report) {
    var matches = [];
    var candidateDetails = [];
    for (var index = 0; index < documentRef.groupItems.length; index++) {
      var group = documentRef.groupItems[index];
      var groupBounds;
      try { groupBounds = boundsObject(group); } catch (_) { continue; }
      if (!boundsNear(groupBounds, spec.outlineGroupBounds, 0.35)) continue;
      matches.push(group);
      var parentType = "";
      var parentName = "";
      var layerName = "";
      try { parentType = String(group.parent.typename || ""); } catch (_) {}
      try { parentName = String(group.parent.name || ""); } catch (_) {}
      try { layerName = String(group.layer.name || ""); } catch (_) {}
      candidateDetails.push({
        bounds: groupBounds,
        parentType: parentType,
        parentName: parentName,
        layerName: layerName
      });
    }
    var expectedCount = Number(spec.expectedNestedGroupCount || 1);
    var outerGroupIndex = Number(spec.outerGroupIndex || 0);
    if (matches.length !== expectedCount || outerGroupIndex < 0 || outerGroupIndex >= matches.length) {
      report.propertyTypeOutlineCandidates = candidateDetails;
      throw new Error(
        "property_type outline hierarchy mismatch; expected=" + expectedCount +
        " actual=" + matches.length + " outerGroupIndex=" + outerGroupIndex
      );
    }
    // document.groupItems is ordered outer wrapper first, then its child.  The
    // configured outer item owns the whole outlined heading; removing it also
    // removes the duplicate nested item without touching the pill background.
    var selected = matches[outerGroupIndex];
    report.removedFixedObjects.push({type: "property_type_outline", bounds: boundsObject(selected)});
    selected.remove();
  }

  function preserveFixedStationLabel(documentRef, spec, report) {
    var matches = [];
    for (var index = 0; index < documentRef.textFrames.length; index++) {
      var frame = documentRef.textFrames[index];
      if (normalizeText(frame.contents) !== normalizeText(spec.fixedLabelContents)) continue;
      var frameBounds;
      try { frameBounds = boundsObject(frame); } catch (_) { continue; }
      if (boundsNear(frameBounds, spec.fixedLabelBounds, 0.35)) matches.push(frame);
    }
    if (matches.length !== 1) {
      throw new Error("Expected one fixed station label, found " + matches.length);
    }
    if (String(spec.fixedLabelMode || "") !== "preserve_background") {
      throw new Error("Unsupported fixed station label mode: " + spec.fixedLabelMode);
    }
    var frame = matches[0];
    var fixedLayer = requireTopLayer(documentRef, spec.fixedLabelLayer);
    fixedLayer.locked = false;
    fixedLayer.visible = true;
    frame.name = String(spec.fixedLabelName);
    frame.note = "auto-flyer fixed text frame";
    frame.move(fixedLayer, ElementPlacement.PLACEATBEGINNING);
    report.preservedFixedObjects.push({
      type: "station_suffix",
      name: frame.name,
      layer: fixedLayer.name,
      contents: spec.fixedLabelContents,
      bounds: boundsObject(frame)
    });
  }

  function namePhotoFrames(documentRef, specs, report) {
    if (!(specs instanceof Array)) return;
    var assigned = [];
    for (var specIndex = 0; specIndex < specs.length; specIndex++) {
      var spec = specs[specIndex];
      var matches = [];
      for (var itemIndex = 0; itemIndex < documentRef.rasterItems.length; itemIndex++) {
        var item = documentRef.rasterItems[itemIndex];
        var itemBounds;
        try { itemBounds = boundsObject(item); } catch (_) { continue; }
        if (boundsNear(itemBounds, spec.sourceBounds, Number(spec.tolerance || 0.35))) matches.push(item);
      }
      if (matches.length !== 1) {
        throw new Error("Expected one source photo frame for " + spec.name + ", found " + matches.length);
      }
      for (var duplicateIndex = 0; duplicateIndex < documentRef.rasterItems.length; duplicateIndex++) {
        if (documentRef.rasterItems[duplicateIndex] !== matches[0] &&
            String(documentRef.rasterItems[duplicateIndex].name || "") === String(spec.name)) {
          throw new Error("Photo frame name already exists: " + spec.name);
        }
      }
      matches[0].name = String(spec.name);
      assigned.push({name: String(spec.name), bounds: boundsObject(matches[0])});
    }
    report.photoFrames = assigned;
  }

  function splitLifeInformation(documentRef, textLayer, spec, report) {
    var source = requireTextFrame(documentRef, spec.from, spec.expectedContents);
    var sourceLines = normalizeText(source.contents).split("\n");
    if (sourceLines.length !== Number(spec.expectedLineCount)) {
      throw new Error("Unexpected Life Information line count: " + sourceLines.length);
    }
    requireTargetNameAvailable(documentRef, spec.nameFrame, source);
    requireTargetNameAvailable(documentRef, spec.distanceFrame, source);
    var originalBounds = boundsObject(source);
    var nameFrame = source.duplicate();
    var distanceFrame = source.duplicate();
    nameFrame.contents = String(spec.nameContents);
    distanceFrame.contents = String(spec.distanceContents);
    if (String(spec.distanceJustification || "").toUpperCase() === "RIGHT") {
      distanceFrame.textRange.paragraphAttributes.justification = Justification.RIGHT;
    }
    if (spec.nameCharacterStyle) {
      for (var nameCharacterIndex = 0; nameCharacterIndex < nameFrame.characters.length; nameCharacterIndex++) {
        var nameAttributes = nameFrame.characters[nameCharacterIndex].characterAttributes;
        if (spec.nameCharacterStyle.tracking !== undefined) nameAttributes.tracking = Number(spec.nameCharacterStyle.tracking);
      }
    }
    moveToTextLayer(nameFrame, textLayer);
    moveToTextLayer(distanceFrame, textLayer);
    alignLeftTop(nameFrame, originalBounds);
    alignRightTop(distanceFrame, originalBounds);
    nameFrame.name = String(spec.nameFrame);
    nameFrame.note = "auto-flyer source text frame";
    distanceFrame.name = String(spec.distanceFrame);
    distanceFrame.note = "auto-flyer source text frame";
    source.remove();
    report.lifeInformation = {
      sourceLineCount: sourceLines.length,
      nameLineCount: normalizeText(nameFrame.contents).split("\n").length,
      distanceLineCount: normalizeText(distanceFrame.contents).split("\n").length,
      nameBounds: boundsObject(nameFrame),
      distanceBounds: boundsObject(distanceFrame)
    };
  }

  function renameFrame(documentRef, spec, report) {
    var frame = requireTextFrame(documentRef, spec.from, spec.expectedContents);
    requireTargetNameAvailable(documentRef, spec.to, frame);
    frame.name = String(spec.to);
    frame.note = "auto-flyer source text frame";
    report.renamedFrames.push({from: spec.from, to: spec.to, contents: normalizeText(frame.contents)});
  }

  function configureStation(documentRef, spec, report) {
    var frame = requireTextFrame(documentRef, spec.from, spec.expectedContents);
    requireTargetNameAvailable(documentRef, spec.name, frame);
    var originalBounds = boundsObject(frame);
    frame.contents = String(spec.contents);
    frame.name = String(spec.name);
    frame.note = "auto-flyer source text frame";
    alignCenter(frame, originalBounds);
    report.renamedFrames.push({from: spec.from, to: spec.name, contents: normalizeText(frame.contents)});
  }

  function configureWalkingTime(documentRef, spec, report) {
    var frame = requireTextFrame(documentRef, spec.from, spec.expectedContents);
    requireTargetNameAvailable(documentRef, spec.name, frame);
    frame.name = String(spec.name);
    frame.note = "auto-flyer source text frame";
    frame.translate(Number(spec.translateX || 0), Number(spec.translateY || 0));
    if (spec.numericCharacterStyle) {
      var index = Number(spec.numericCharacterStyle.index);
      if (!(index >= 0) || index >= frame.characters.length) {
        throw new Error("Invalid walking-time numeric character index: " + index);
      }
      var attributes = frame.characters[index].characterAttributes;
      attributes.size = Number(spec.numericCharacterStyle.fontSize);
      attributes.horizontalScale = Number(spec.numericCharacterStyle.horizontalScale);
      attributes.verticalScale = Number(spec.numericCharacterStyle.verticalScale);
      attributes.baselineShift = Number(spec.numericCharacterStyle.baselineShift);
    }
    report.renamedFrames.push({from: spec.from, to: spec.name, contents: normalizeText(frame.contents), bounds: boundsObject(frame)});
  }

  function normalizeRecommendationPointStyles(documentRef, spec, report) {
    if (!spec || !(spec.names instanceof Array)) return;
    for (var nameIndex = 0; nameIndex < spec.names.length; nameIndex++) {
      var frame = requireTextFrame(documentRef, spec.names[nameIndex]);
      for (var characterIndex = 0; characterIndex < frame.characters.length; characterIndex++) {
        var attributes = frame.characters[characterIndex].characterAttributes;
        attributes.horizontalScale = Number(spec.horizontalScale);
        attributes.verticalScale = Number(spec.verticalScale);
        attributes.baselineShift = Number(spec.baselineShift);
      }
      report.normalizedRecommendationPointStyles = report.normalizedRecommendationPointStyles || [];
      report.normalizedRecommendationPointStyles.push({name: frame.name, characterCount: frame.characters.length});
    }
  }

  function translateSourceFrames(documentRef, specs, report) {
    if (!(specs instanceof Array)) return;
    for (var index = 0; index < specs.length; index++) {
      var spec = specs[index];
      var frame = requireTextFrame(documentRef, spec.name, spec.expectedContents);
      frame.translate(Number(spec.translateX || 0), Number(spec.translateY || 0));
      report.translatedSourceFrames = report.translatedSourceFrames || [];
      report.translatedSourceFrames.push({name: frame.name, bounds: boundsObject(frame)});
    }
  }

  function resetLogicalBounds(layer, specs, report) {
    try { layer.locked = false; } catch (_) {}
    try { layer.visible = true; } catch (_) {}
    for (var removeIndex = layer.pathItems.length - 1; removeIndex >= 0; removeIndex--) {
      layer.pathItems[removeIndex].remove();
    }
    for (var index = 0; index < specs.length; index++) {
      var spec = specs[index];
      var width = Number(spec.right) - Number(spec.left);
      var height = Number(spec.top) - Number(spec.bottom);
      if (!(width > 0) || !(height > 0)) throw new Error("Invalid logical bounds: " + spec.name);
      var rect = layer.pathItems.rectangle(Number(spec.top), Number(spec.left), width, height);
      rect.name = String(spec.name);
      rect.note = "auto-flyer logical bounds";
      rect.closed = true;
      rect.guides = false;
      rect.clipping = false;
      rect.filled = true;
      var fill = new CMYKColor();
      fill.cyan = 0;
      fill.magenta = 20.975;
      fill.yellow = 9.381;
      fill.black = 0;
      rect.fillColor = fill;
      rect.stroked = true;
      var stroke = new CMYKColor();
      stroke.cyan = 0;
      stroke.magenta = 96.057;
      stroke.yellow = 94.693;
      stroke.black = 0;
      rect.strokeColor = stroke;
      rect.strokeWidth = 2;
      rect.opacity = 25;
    }
    var names = [];
    for (var pathIndex = 0; pathIndex < layer.pathItems.length; pathIndex++) {
      names.push(String(layer.pathItems[pathIndex].name || ""));
    }
    names.sort();
    report.logicalBounds = {count: names.length, names: names};
  }

  function validateCanonicalFrames(documentRef, requiredNames, report) {
    var names = [];
    for (var index = 0; index < requiredNames.length; index++) {
      var matches = findTextFrames(documentRef, requiredNames[index]);
      if (matches.length !== 1) {
        throw new Error("Canonical TextFrame count mismatch for " + requiredNames[index] + ": " + matches.length);
      }
      names.push(requiredNames[index]);
    }
    names.sort();
    report.canonicalTextFrames = {count: names.length, names: names};
  }

  function findBoundSpec(config, name) {
    for (var index = 0; index < config.bounds.length; index++) {
      if (String(config.bounds[index].name) === String(name)) return config.bounds[index];
    }
    throw new Error("Logical bound spec not found: " + name);
  }

  if (!invocationArguments || !invocationArguments.length) throw new Error("Config path is required");
  var configFile = new File(String(invocationArguments[0]));
  var config = readJson(configFile);
  var inputFile = new File(resolvePath(config.inputAi, configFile.parent));
  var outputFile = new File(resolvePath(config.outputAi, configFile.parent));
  var reportFile = new File(resolvePath(config.reportJson, configFile.parent));
  if (!inputFile.exists) throw new Error("Input AI not found: " + inputFile.fsName);
  ensureParent(outputFile);
  ensureParent(reportFile);

  var previousLevel = app.userInteractionLevel;
  var previousDialogs = app.displayDialogs;
  var documentRef = null;
  var report = {
    schemaVersion: 1,
    templateId: config.templateId,
    sourceVersion: config.sourceVersion,
    targetVersion: config.targetVersion,
    inputAi: inputFile.fsName,
    outputAi: outputFile.fsName,
    splitFrames: [],
    createdFrames: [],
    renamedFrames: [],
    removedFixedObjects: [],
    preservedFixedObjects: []
  };

  try {
    app.userInteractionLevel = UserInteractionLevel.DONTDISPLAYALERTS;
    app.displayDialogs = DialogModes.NO;
    documentRef = app.open(inputFile);
    var textLayer = findTopLayer(documentRef, config.textLayer);
    var boundsLayer = requireTopLayer(documentRef, config.targetLayer);
    if (!textLayer) throw new Error("Text layer not found: " + config.textLayer);
    textLayer.locked = false;
    textLayer.visible = true;

    removePropertyTypeOutline(documentRef, config.propertyType, report);
    createStyledFrame(
      documentRef,
      textLayer,
      config.propertyType,
      findBoundSpec(config, "property_type"),
      report
    );
    createStyledFrame(
      documentRef,
      textLayer,
      config.propertyVersion,
      findBoundSpec(config, "property_version"),
      report
    );

    splitFrame(documentRef, textLayer, config.completionDateSplit, report);
    splitFrame(documentRef, textLayer, config.routeSplit, report);
    preserveFixedStationLabel(documentRef, config.station, report);
    namePhotoFrames(documentRef, config.photoFrames, report);
    configureStation(documentRef, config.station, report);
    configureWalkingTime(documentRef, config.walkingTime, report);
    splitLifeInformation(documentRef, textLayer, config.lifeInformation, report);
    splitRoomType(documentRef, textLayer, config.roomType, report);
    for (var renameIndex = 0; renameIndex < config.renames.length; renameIndex++) {
      renameFrame(documentRef, config.renames[renameIndex], report);
    }
    normalizeRecommendationPointStyles(documentRef, config.recommendationPointStyle, report);
    translateSourceFrames(documentRef, config.sourceFrameTranslations, report);

    resetLogicalBounds(boundsLayer, config.bounds, report);
    validateCanonicalFrames(documentRef, config.requiredCanonicalNames, report);

    if (report.logicalBounds.count !== config.requiredCanonicalNames.length) {
      throw new Error("Canonical logical bound count mismatch: " + report.logicalBounds.count);
    }
    report.requiredPostScriptNames = config.requiredPostScriptNames;
    report.status = "patched_pending_downstream_validation";

    if (outputFile.exists && !outputFile.remove()) {
      throw new Error("Cannot replace output AI: " + outputFile.fsName);
    }
    var saveOptions = new IllustratorSaveOptions();
    saveOptions.pdfCompatible = true;
    saveOptions.compressed = true;
    documentRef.saveAs(outputFile, saveOptions);
    writeJson(reportFile, report);
    return "patched " + outputFile.fsName + " canonicalTextFrames=18 logicalBounds=18";
  } catch (error) {
    report.status = "fail";
    report.error = String(error);
    try { writeJson(reportFile, report); } catch (_) {}
    throw error;
  } finally {
    try { if (documentRef) documentRef.close(SaveOptions.DONOTSAVECHANGES); } catch (_) {}
    try { app.userInteractionLevel = previousLevel; } catch (_) {}
    try { app.displayDialogs = previousDialogs; } catch (_) {}
  }
}(arguments));
