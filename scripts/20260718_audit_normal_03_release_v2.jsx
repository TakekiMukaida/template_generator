/* Read-only Gate 1 audit for normal-03-v1 2026.07.18.1. */
(function (invocationArguments) {
  function parseJson(text) {
    var cleaned = String(text || "").replace(/^\uFEFF/, "");
    if (typeof JSON !== "undefined" && JSON.parse) return JSON.parse(cleaned);
    return eval("(" + cleaned + ")");
  }

  function stringifyJson(value) {
    if (typeof JSON !== "undefined" && JSON.stringify) return JSON.stringify(value, null, 2);
    return legacyStringify(value);
  }

  function legacyStringify(value) {
    if (value === null) return "null";
    var type = typeof value;
    if (type === "string") {
      return '"' + value.replace(/\\/g, "\\\\").replace(/"/g, '\\"')
        .replace(/\r/g, "\\r").replace(/\n/g, "\\n") + '"';
    }
    if (type === "number" || type === "boolean") return String(value);
    if (value instanceof Array) {
      var entries = [];
      for (var index = 0; index < value.length; index++) entries.push(legacyStringify(value[index]));
      return "[" + entries.join(",") + "]";
    }
    var pairs = [];
    for (var key in value) {
      if (value.hasOwnProperty(key)) pairs.push(legacyStringify(String(key)) + ":" + legacyStringify(value[key]));
    }
    return "{" + pairs.join(",") + "}";
  }

  function readJson(file) {
    file.encoding = "UTF-8";
    if (!file.open("r")) throw new Error("Cannot open config: " + file.fsName);
    var result = parseJson(file.read());
    file.close();
    return result;
  }

  function resolvePath(value, baseFolder) {
    var raw = String(value || "");
    if (/^(\/|[A-Za-z]:[\\\/])/.test(raw)) return raw;
    return baseFolder.fsName + "/" + raw.replace(/^\.\//, "");
  }

  function writeJson(file, value) {
    if (!file.parent.exists && !file.parent.create()) {
      throw new Error("Cannot create output folder: " + file.parent.fsName);
    }
    file.encoding = "UTF-8";
    if (!file.open("w")) throw new Error("Cannot write audit: " + file.fsName);
    file.write(stringifyJson(value) + "\n");
    file.close();
  }

  function toArray(collection) {
    var output = [];
    for (var index = 0; collection && index < collection.length; index++) output.push(collection[index]);
    return output;
  }

  function findLayer(documentRef, name) {
    for (var index = 0; index < documentRef.layers.length; index++) {
      if (String(documentRef.layers[index].name || "") === String(name)) return documentRef.layers[index];
    }
    return null;
  }

  function namedCounts(items) {
    var counts = {};
    for (var index = 0; index < items.length; index++) {
      var name = String(items[index].name || "");
      counts[name] = Number(counts[name] || 0) + 1;
    }
    return counts;
  }

  function itemNames(items) {
    var names = [];
    for (var index = 0; index < items.length; index++) names.push(String(items[index].name || ""));
    return names;
  }

  function contains(values, expected) {
    for (var index = 0; index < values.length; index++) {
      if (String(values[index]) === String(expected)) return true;
    }
    return false;
  }

  function collectFonts(textFrames) {
    var names = {};
    for (var frameIndex = 0; frameIndex < textFrames.length; frameIndex++) {
      var frame = textFrames[frameIndex];
      for (var charIndex = 0; charIndex < frame.characters.length; charIndex++) {
        try {
          var fontName = String(frame.characters[charIndex].characterAttributes.textFont.name || "");
          if (fontName) names[fontName] = true;
        } catch (_) {}
      }
    }
    var values = [];
    for (var name in names) if (names.hasOwnProperty(name)) values.push(name);
    values.sort();
    return values;
  }

  function installedFonts(names) {
    var found = [];
    var missing = [];
    for (var index = 0; index < names.length; index++) {
      try {
        found.push(String(app.textFonts.getByName(String(names[index])).name || ""));
      } catch (_) {
        missing.push(String(names[index]));
      }
    }
    return {found: found, missing: missing};
  }

  if (!invocationArguments || !invocationArguments.length) throw new Error("Config path is required");
  var configFile = new File(String(invocationArguments[0]));
  var config = readJson(configFile);
  var inputFile = new File(resolvePath(config.inputAi, configFile.parent));
  var outputFile = new File(resolvePath(config.outputJson, configFile.parent));
  if (!inputFile.exists) throw new Error("Input AI not found: " + inputFile.fsName);

  var documentRef = null;
  var previousLevel = app.userInteractionLevel;
  var result = {inputAi: inputFile.fsName, status: "fail"};
  try {
    app.userInteractionLevel = UserInteractionLevel.DONTDISPLAYALERTS;
    documentRef = app.open(inputFile);
    var canonicalNames = config.requiredCanonicalNames || [];
    var frameCounts = namedCounts(toArray(documentRef.textFrames));
    var canonicalCounts = {};
    var duplicateCanonicalNames = [];
    var missingCanonicalNames = [];
    for (var nameIndex = 0; nameIndex < canonicalNames.length; nameIndex++) {
      var canonicalName = String(canonicalNames[nameIndex]);
      var count = Number(frameCounts[canonicalName] || 0);
      canonicalCounts[canonicalName] = count;
      if (count === 0) missingCanonicalNames.push(canonicalName);
      if (count > 1) duplicateCanonicalNames.push(canonicalName);
    }

    var boundsLayer = findLayer(documentRef, config.targetLayer);
    var requireLogicalBounds = config.requireLogicalBounds !== false;
    var logicalCounts = boundsLayer ? namedCounts(toArray(boundsLayer.pathItems)) : {};
    var logicalNames = [];
    var duplicateLogicalNames = [];
    var missingLogicalNames = [];
    for (var logicalIndex = 0; logicalIndex < canonicalNames.length; logicalIndex++) {
      var logicalName = String(canonicalNames[logicalIndex]);
      var logicalCount = Number(logicalCounts[logicalName] || 0);
      if (logicalCount === 1) logicalNames.push(logicalName);
      if (logicalCount === 0) missingLogicalNames.push(logicalName);
      if (logicalCount > 1) duplicateLogicalNames.push(logicalName);
    }
    var layerNames = itemNames(toArray(documentRef.layers));
    var expectedLayerNames = config.requiredLayers || [];
    var missingLayers = [];
    for (var layerIndex = 0; layerIndex < expectedLayerNames.length; layerIndex++) {
      if (!findLayer(documentRef, expectedLayerNames[layerIndex])) missingLayers.push(expectedLayerNames[layerIndex]);
    }

    var imageNames = itemNames(toArray(documentRef.rasterItems));
    var requiredPhotos = config.requiredPhotoNames || [];
    var missingPhotos = [];
    for (var photoIndex = 0; photoIndex < requiredPhotos.length; photoIndex++) {
      if (!contains(imageNames, requiredPhotos[photoIndex])) missingPhotos.push(requiredPhotos[photoIndex]);
    }
    var planLayer = findLayer(documentRef, config.planLayer);
    var planItemCount = planLayer ? Number(planLayer.pageItems.length) : 0;
    var fontAudit = installedFonts(config.requiredPostScriptNames || []);
    var allFonts = collectFonts(toArray(documentRef.textFrames));

    result = {
      inputAi: inputFile.fsName,
      canonicalTextFrames: {
        expectedCount: canonicalNames.length,
        counts: canonicalCounts,
        missing: missingCanonicalNames,
        duplicates: duplicateCanonicalNames,
        exactlyOneEach: missingCanonicalNames.length === 0 && duplicateCanonicalNames.length === 0
      },
      logicalBounds: {
        layer: config.targetLayer,
        expectedCount: canonicalNames.length,
        matchingNames: logicalNames.sort(),
        missing: missingLogicalNames,
        duplicates: duplicateLogicalNames,
        exactlyOneEach: missingLogicalNames.length === 0 && duplicateLogicalNames.length === 0
      },
      layers: {all: layerNames, missing: missingLayers},
      photos: {required: requiredPhotos, present: imageNames, missing: missingPhotos},
      plan: {layer: config.planLayer, itemCount: planItemCount},
      linkedAssets: {
        placedItemCount: Number(documentRef.placedItems.length),
        rule: "final output must not retain unresolved placed-item links"
      },
      fonts: {installed: fontAudit, usedPostScriptNames: allFonts},
      propertyType: {count: canonicalCounts.property_type || 0},
      status: (
        missingCanonicalNames.length === 0 && duplicateCanonicalNames.length === 0 &&
        (!requireLogicalBounds || (missingLogicalNames.length === 0 && duplicateLogicalNames.length === 0)) &&
        missingLayers.length === 0 && missingPhotos.length === 0 && planItemCount > 0 &&
        fontAudit.missing.length === 0 && documentRef.placedItems.length === 0
      ) ? "pass" : "fail"
    };
  } finally {
    try { if (documentRef) documentRef.close(SaveOptions.DONOTSAVECHANGES); } catch (_) {}
    try { app.userInteractionLevel = previousLevel; } catch (_) {}
    writeJson(outputFile, result);
  }
  if (result.status !== "pass") throw new Error("Gate 1 audit failed; see " + outputFile.fsName);
  return outputFile.fsName;
}(arguments));
