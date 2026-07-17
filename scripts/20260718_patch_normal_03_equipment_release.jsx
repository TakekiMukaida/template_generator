/*
 * Create normal-03-v1 2026.07.18.2 from an isolated 2026.07.18.1 copy.
 *
 * This script never opens the versioned source bundle for writing.  It fails
 * closed if the legacy fixed-equipment group cannot be identified as an
 * isolated group inside the configured source region.  Derived JSON is not
 * read or modified here.
 */
(function (invocationArguments) {
  if (typeof DialogModes === "undefined") { var DialogModes = {NO: 3}; }

  function parseJson(text) {
    var source = String(text || "").replace(/^\uFEFF/, "");
    if (typeof JSON !== "undefined" && JSON.parse) return JSON.parse(source);
    return eval("(" + source + ")");
  }

  function stringifyJson(value) {
    if (typeof JSON !== "undefined" && JSON.stringify) return JSON.stringify(value, null, 2);
    if (value === null) return "null";
    if (typeof value === "string") return '"' + value.replace(/\\/g, "\\\\").replace(/"/g, '\\"') + '"';
    if (typeof value === "number" || typeof value === "boolean") return String(value);
    if (value instanceof Array) {
      var elements = [];
      for (var index = 0; index < value.length; index++) elements.push(stringifyJson(value[index]));
      return "[" + elements.join(",") + "]";
    }
    var pairs = [];
    for (var key in value) if (value.hasOwnProperty(key)) pairs.push(stringifyJson(key) + ":" + stringifyJson(value[key]));
    return "{" + pairs.join(",") + "}";
  }

  function readJson(file) {
    file.encoding = "UTF-8";
    if (!file.open("r")) throw new Error("Cannot open config: " + file.fsName);
    var value = parseJson(file.read());
    file.close();
    return value;
  }

  function ensureParent(file) {
    if (!file.parent.exists && !file.parent.create()) throw new Error("Cannot create folder: " + file.parent.fsName);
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

  function number(value) { return Number(value || 0); }

  function boundsObject(item) {
    var bounds = item.visibleBounds;
    return {
      left: number(bounds[0]), top: number(bounds[1]), right: number(bounds[2]), bottom: number(bounds[3]),
      width: Math.abs(number(bounds[2]) - number(bounds[0])),
      height: Math.abs(number(bounds[1]) - number(bounds[3]))
    };
  }

  function boundsTopLeft(item, artboardRect) {
    var bounds = boundsObject(item);
    return {
      left: bounds.left - number(artboardRect[0]),
      top: number(artboardRect[1]) - bounds.top,
      right: bounds.right - number(artboardRect[0]),
      bottom: number(artboardRect[1]) - bounds.bottom,
      width: bounds.width,
      height: bounds.height
    };
  }

  function containsPoint(bounds, point, tolerance) {
    return bounds.left <= number(point.x) + tolerance && bounds.right >= number(point.x) - tolerance &&
      bounds.top <= number(point.y) + tolerance && bounds.bottom >= number(point.y) - tolerance;
  }

  function area(bounds) { return Math.abs((bounds.right - bounds.left) * (bounds.bottom - bounds.top)); }

  function matchesByName(documentRef, name) {
    var matches = [];
    for (var index = 0; index < documentRef.textFrames.length; index++) {
      if (String(documentRef.textFrames[index].name || "") === String(name)) matches.push(documentRef.textFrames[index]);
    }
    return matches;
  }

  function verifyCanonicalFrames(documentRef, names, report) {
    var verified = [];
    for (var index = 0; index < names.length; index++) {
      var matches = matchesByName(documentRef, names[index]);
      if (matches.length !== 1) throw new Error("Expected exactly one named TextFrame " + names[index] + ", found " + matches.length);
      verified.push(names[index]);
    }
    report.canonicalTextFrames = {count: verified.length, names: verified};
  }

  function fontName(frame) {
    try { return String(frame.characters[0].characterAttributes.textFont.name || ""); } catch (_) { return ""; }
  }

  function fontSize(frame) {
    try { return number(frame.characters[0].characterAttributes.size); } catch (_) { return 0; }
  }

  function verifyStyleSources(documentRef, contract, report) {
    var items = contract.items || [];
    var tolerance = number(contract.fontSizeTolerancePt || 0.01);
    var evidence = [];
    for (var index = 0; index < items.length; index++) {
      var item = items[index];
      var matches = matchesByName(documentRef, item.sourceTextFrame);
      if (matches.length !== 1) throw new Error("Style source frame mismatch for " + item.key + ": " + matches.length);
      var frame = matches[0];
      var actualFont = fontName(frame);
      var actualSize = fontSize(frame);
      if (actualFont !== String(item.postScriptName)) {
        throw new Error("Style source font mismatch for " + item.key + ": " + actualFont + " != " + item.postScriptName);
      }
      if (Math.abs(actualSize - number(item.fontSizePt)) > tolerance) {
        throw new Error("Style source size mismatch for " + item.key + ": " + actualSize + " != " + item.fontSizePt);
      }
      if (String(frame.name || "") === "room_name") throw new Error("Forbidden room_name style source for " + item.key);
      evidence.push({key: item.key, sourceTextFrame: frame.name, postScriptName: actualFont, fontSizePt: actualSize});
    }
    report.styleSourceFrames = evidence;
  }

  function groupContainsForbiddenText(group, forbiddenContents) {
    var frameCount = 0;
    try { frameCount = group.textFrames.length; } catch (_) { frameCount = 0; }
    for (var index = 0; index < frameCount; index++) {
      var contents = String(group.textFrames[index].contents || "");
      for (var forbiddenIndex = 0; forbiddenIndex < forbiddenContents.length; forbiddenIndex++) {
        if (contents.indexOf(String(forbiddenContents[forbiddenIndex])) >= 0) return true;
      }
    }
    return false;
  }

  function findLegacyEquipmentGroup(documentRef, contract, report) {
    var artboardRect = documentRef.artboards[documentRef.artboards.getActiveArtboardIndex()].artboardRect;
    var centers = contract.requiredStaticCentersArtboardTopLeftPt || [];
    var checks = contract.requiredCandidateChecks || {};
    var maximumArea = number(checks.maximumRegionAreaPt2 || 0);
    var tolerance = 2.5;
    var candidates = [];
    for (var index = 0; index < documentRef.groupItems.length; index++) {
      var group = documentRef.groupItems[index];
      var bounds;
      try { bounds = boundsTopLeft(group, artboardRect); } catch (_) { continue; }
      if (maximumArea > 0 && area(bounds) > maximumArea) continue;
      var matchedCenters = 0;
      for (var centerIndex = 0; centerIndex < centers.length; centerIndex++) {
        if (containsPoint(bounds, centers[centerIndex], tolerance)) matchedCenters++;
      }
      if (matchedCenters < number(checks.minimumStaticCenterMatches || centers.length)) continue;
      if (groupContainsForbiddenText(group, checks.mustExcludeTextContents || [])) continue;
      candidates.push({group: group, bounds: bounds, matchedCenters: matchedCenters, area: area(bounds)});
    }
    candidates.sort(function (left, right) { return left.area - right.area; });
    report.legacyEquipmentCandidates = [];
    for (var candidateIndex = 0; candidateIndex < candidates.length; candidateIndex++) {
      report.legacyEquipmentCandidates.push({bounds: candidates[candidateIndex].bounds, matchedCenters: candidates[candidateIndex].matchedCenters, area: candidates[candidateIndex].area});
    }
    if (candidates.length !== 1) {
      throw new Error("Legacy equipment group is not uniquely isolated; candidates=" + candidates.length);
    }
    return candidates[0].group;
  }

  function findChildLayer(parent, name) {
    var layers = parent.layers;
    for (var index = 0; index < layers.length; index++) {
      if (String(layers[index].name || "") === String(name)) return layers[index];
    }
    return null;
  }

  function ensureLayerPath(documentRef, path) {
    var parts = String(path || "").split("/");
    var parent = documentRef;
    for (var index = 0; index < parts.length; index++) {
      var part = parts[index];
      var layer = findChildLayer(parent, part);
      if (!layer) {
        layer = parent.layers.add();
        layer.name = part;
      }
      try { layer.locked = false; layer.visible = true; } catch (_) {}
      parent = layer;
    }
    return parent;
  }

  function countLayersAtPath(documentRef, path) {
    var parts = String(path || "").split("/");
    var parent = documentRef;
    for (var index = 0; index < parts.length; index++) {
      var matches = 0;
      var found = null;
      for (var childIndex = 0; childIndex < parent.layers.length; childIndex++) {
        if (String(parent.layers[childIndex].name || "") === parts[index]) { matches++; found = parent.layers[childIndex]; }
      }
      if (matches !== 1) return matches;
      parent = found;
    }
    return 1;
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

  var report = {
    schemaVersion: 1,
    templateId: config.templateId,
    sourceVersion: config.sourceVersion,
    targetVersion: config.targetVersion,
    inputAi: inputFile.fsName,
    outputAi: outputFile.fsName,
    mode: config.mode || "patch",
    generatedJsonDirectEdit: false,
    runtimeTemplateNameBranchAdded: false
  };
  var documentRef = null;
  var previousLevel = app.userInteractionLevel;
  var previousDialogs = app.displayDialogs;
  try {
    app.userInteractionLevel = UserInteractionLevel.DONTDISPLAYALERTS;
    app.displayDialogs = DialogModes.NO;
    documentRef = app.open(inputFile);
    verifyCanonicalFrames(documentRef, config.requiredCanonicalTextFrames || [], report);
    verifyStyleSources(documentRef, config.styleSourceContract || {}, report);
    var legacyGroup = findLegacyEquipmentGroup(documentRef, config.equipmentAnchorContract || {}, report);
    var destinationLayer = String(config.equipmentAnchorContract.destinationLayer || "");
    var legacyLayerPath = String(config.equipmentAnchorContract.legacyFixedLayer || "");
    if (!destinationLayer || !legacyLayerPath) throw new Error("Equipment anchor paths are required");
    if (countLayersAtPath(documentRef, destinationLayer) !== 0 || countLayersAtPath(documentRef, legacyLayerPath) !== 0) {
      throw new Error("Input AI unexpectedly already contains an equipment anchor path");
    }
    var legacyLayer = ensureLayerPath(documentRef, legacyLayerPath);
    legacyGroup.name = "__legacy_fixed_equipment_payload__";
    legacyGroup.move(legacyLayer, ElementPlacement.PLACEATBEGINNING);
    if (countLayersAtPath(documentRef, destinationLayer) !== 1 || countLayersAtPath(documentRef, legacyLayerPath) !== 1) {
      throw new Error("Equipment anchor path was not created exactly once");
    }
    report.anchor = {
      destinationLayer: destinationLayer,
      legacyFixedLayer: legacyLayerPath,
      legacyGroupBounds: boundsObject(legacyGroup),
      legacyGroupName: legacyGroup.name,
      cleanupTargetIdentifiable: true
    };
    if (String(config.mode || "patch") !== "audit") {
      if (outputFile.exists && !outputFile.remove()) throw new Error("Cannot replace isolated output AI: " + outputFile.fsName);
      var saveOptions = new IllustratorSaveOptions();
      saveOptions.pdfCompatible = true;
      saveOptions.compressed = true;
      documentRef.saveAs(outputFile, saveOptions);
      report.outputWritten = true;
    } else {
      report.outputWritten = false;
    }
    report.status = "pass";
    writeJson(reportFile, report);
    return "patched " + outputFile.fsName + " anchor=" + destinationLayer;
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
