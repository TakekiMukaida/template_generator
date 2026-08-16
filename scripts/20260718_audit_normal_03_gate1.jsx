/* Audit normal template Gate 1 structure directly from Illustrator. */
(function (invocationArguments) {
  while (invocationArguments && invocationArguments.length === 1 && typeof invocationArguments[0] === "object" && invocationArguments[0] !== invocationArguments) {
    invocationArguments = invocationArguments[0];
  }
  if (typeof DialogModes === "undefined") { var DialogModes = { NO: 3 }; }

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

  function readJson(file) {
    file.encoding = "UTF-8";
    if (!file.open("r")) throw new Error("Cannot open config: " + file.fsName);
    var parsed = parseJson(file.read());
    file.close();
    return parsed;
  }

  function resolvePath(value, baseFolder) {
    var raw = String(value || "");
    if (/^(\/|[A-Za-z]:[\\\/])/.test(raw)) return raw;
    return baseFolder.fsName + "/" + raw.replace(/^\.\//, "");
  }

  function ensureFolder(folder) {
    if (folder.exists) return;
    ensureFolder(folder.parent);
    if (!folder.create()) throw new Error("Cannot create folder: " + folder.fsName);
  }

  function round(value) {
    return Math.round(Number(value) * 1000) / 1000;
  }

  function findTopLayer(documentRef, name) {
    for (var index = 0; index < documentRef.layers.length; index++) {
      if (String(documentRef.layers[index].name || "") === String(name)) return documentRef.layers[index];
    }
    return null;
  }

  function layerPath(layer) {
    var parts = [];
    var current = layer;
    var guard = 0;
    while (current && guard < 30) {
      guard++;
      if (String(current.typename || "") === "Document") break;
      parts.unshift(String(current.name || "<unnamed>"));
      current = current.parent;
    }
    return parts.join("/");
  }

  function itemLayerPath(item) {
    var current = item.parent;
    while (current && String(current.typename || "") !== "Layer" && String(current.typename || "") !== "Document") {
      current = current.parent;
    }
    return current && String(current.typename || "") === "Layer" ? layerPath(current) : "";
  }

  function collectLayers(container, records) {
    for (var index = 0; index < container.layers.length; index++) {
      var layer = container.layers[index];
      records.push({
        name: String(layer.name || ""),
        path: layerPath(layer),
        visible: !!layer.visible,
        printable: !!layer.printable,
        locked: !!layer.locked,
        pageItemCount: Number(layer.pageItems.length)
      });
      collectLayers(layer, records);
    }
  }

  function countNamedLayers(records, name) {
    var count = 0;
    for (var index = 0; index < records.length; index++) if (records[index].name === String(name)) count++;
    return count;
  }

  function countNamedItems(documentRef, typename, name, excludedPrefixes) {
    var count = 0;
    var records = [];
    for (var index = 0; index < documentRef.pageItems.length; index++) {
      var item = documentRef.pageItems[index];
      if (String(item.typename || "") !== String(typename)) continue;
      if (String(item.name || "") !== String(name)) continue;
      var path = itemLayerPath(item);
      var excluded = false;
      for (var excludeIndex = 0; excludeIndex < excludedPrefixes.length; excludeIndex++) {
        if (path.indexOf(String(excludedPrefixes[excludeIndex])) === 0) excluded = true;
      }
      if (excluded) continue;
      count++;
      records.push({ index: index, path: path, contents: typename === "TextFrame" ? String(item.contents || "") : "" });
    }
    return { count: count, records: records };
  }

  function countNamedPaths(layer, name) {
    var count = 0;
    var records = [];
    if (!layer) return { count: 0, records: records };
    for (var index = 0; index < layer.pageItems.length; index++) {
      var item = layer.pageItems[index];
      if (String(item.typename || "") !== "PathItem") continue;
      if (String(item.name || "") !== String(name)) continue;
      count++;
      records.push({
        index: index,
        closed: !!item.closed,
        clipping: !!item.clipping,
        guides: !!item.guides,
        pathPointCount: Number(item.pathPoints.length)
      });
    }
    return { count: count, records: records };
  }

  function countPhotoTargets(documentRef, layerRecords, name) {
    var layers = countNamedLayers(layerRecords, name);
    var items = 0;
    var paths = [];
    for (var index = 0; index < documentRef.pageItems.length; index++) {
      var item = documentRef.pageItems[index];
      var itemName = String(item.name || "");
      var path = itemLayerPath(item);
      if (itemName === String(name) || path.indexOf("/" + String(name)) >= 0 || path === String(name)) {
        items++;
        paths.push(path);
      }
    }
    return { layerCount: layers, matchingPageItemCount: items, paths: paths };
  }

  if (!invocationArguments || !invocationArguments.length) throw new Error("Config path is required");
  var configFile = new File(String(invocationArguments[0]));
  var config = readJson(configFile);
  var inputFile = new File(resolvePath(config.inputAi, configFile.parent));
  var outputFile = new File(resolvePath(config.outputJson, configFile.parent));
  if (!inputFile.exists) throw new Error("Input AI not found: " + inputFile.fsName);

  var documentRef = null;
  var auditResult = null;
  var auditStage = "initialize";
  try {
    auditStage = "configure_illustrator";
    app.userInteractionLevel = UserInteractionLevel.DONTDISPLAYALERTS;
    app.displayDialogs = DialogModes.NO;
    auditStage = "open";
    documentRef = app.open(inputFile);
    var issues = [];
    var layers = [];
    auditStage = "collect_layers";
    collectLayers(documentRef, layers);

    auditStage = "resolve_debug_layers";
    var boundsLayer = findTopLayer(documentRef, config.textBoundsLayer);
    var planLayer = findTopLayer(documentRef, config.planBoundsLayer);
    if (!boundsLayer) issues.push("missing text bounds layer: " + config.textBoundsLayer);
    if (!planLayer) issues.push("missing plan bounds layer: " + config.planBoundsLayer);

    var expectedKeyMap = {};
    var textFrameMatches = {};
    for (var expectedIndex = 0; expectedIndex < config.expectedTextKeys.length; expectedIndex++) {
      expectedKeyMap[config.expectedTextKeys[expectedIndex]] = true;
      textFrameMatches[config.expectedTextKeys[expectedIndex]] = [];
    }
    var forbiddenTextKeys = config.forbiddenTextKeys || [];
    var forbiddenKeyMap = {};
    var forbiddenTextFrameMatches = {};
    for (var forbiddenSetupIndex = 0; forbiddenSetupIndex < forbiddenTextKeys.length; forbiddenSetupIndex++) {
      var forbiddenSetupKey = String(forbiddenTextKeys[forbiddenSetupIndex]);
      forbiddenKeyMap[forbiddenSetupKey] = true;
      forbiddenTextFrameMatches[forbiddenSetupKey] = [];
    }
    var photoMatches = {};
    for (var expectedPhotoIndex = 0; expectedPhotoIndex < config.expectedPhotoTargets.length; expectedPhotoIndex++) {
      photoMatches[config.expectedPhotoTargets[expectedPhotoIndex]] = { matchingPageItemCount: 0, paths: [] };
    }
    auditStage = "scan_text_frames";
    for (var textFrameIndex = 0; textFrameIndex < documentRef.textFrames.length; textFrameIndex++) {
      var textFrame = null;
      try { textFrame = documentRef.textFrames[textFrameIndex]; } catch (_) { continue; }
      var textFrameName = "";
      var textFramePath = "";
      var textFrameContents = "";
      try {
        textFrameName = String(textFrame.name || "");
        textFramePath = itemLayerPath(textFrame);
        textFrameContents = String(textFrame.contents || "");
      } catch (_) { continue; }
      if (
        expectedKeyMap[textFrameName] &&
        textFramePath.indexOf(config.textBoundsLayer) !== 0 &&
        textFramePath.indexOf(config.planBoundsLayer) !== 0
      ) {
        textFrameMatches[textFrameName].push({
          index: textFrameIndex,
          path: textFramePath,
          contents: textFrameContents
        });
      }
      if (
        forbiddenKeyMap[textFrameName] &&
        textFramePath.indexOf(config.textBoundsLayer) !== 0 &&
        textFramePath.indexOf(config.planBoundsLayer) !== 0
      ) {
        forbiddenTextFrameMatches[textFrameName].push({
          index: textFrameIndex,
          path: textFramePath,
          contents: textFrameContents
        });
      }
    }
    for (var exactExpectedIndex = 0; exactExpectedIndex < config.expectedTextKeys.length; exactExpectedIndex++) {
      var exactExpectedName = String(config.expectedTextKeys[exactExpectedIndex]);
      if (textFrameMatches[exactExpectedName].length > 0) continue;
      try {
        var exactExpectedFrame = documentRef.textFrames.getByName(exactExpectedName);
        var exactExpectedPath = itemLayerPath(exactExpectedFrame);
        if (
          String(exactExpectedFrame.name || "") === exactExpectedName &&
          exactExpectedPath.indexOf(config.textBoundsLayer) !== 0 &&
          exactExpectedPath.indexOf(config.planBoundsLayer) !== 0
        ) {
          textFrameMatches[exactExpectedName].push({
            index: -1,
            path: exactExpectedPath,
            contents: String(exactExpectedFrame.contents || ""),
            recoveredBy: "getByName"
          });
        }
      } catch (_) {}
    }
    auditStage = "scan_page_items";
    for (var pageItemIndex = 0; pageItemIndex < documentRef.pageItems.length; pageItemIndex++) {
      var pageItem = null;
      try { pageItem = documentRef.pageItems[pageItemIndex]; } catch (_) { continue; }
      var pageItemName = "";
      var pageItemPath = "";
      try {
        pageItemName = String(pageItem.name || "");
        pageItemPath = itemLayerPath(pageItem);
      } catch (_) { continue; }
      for (var photoMatchIndex = 0; photoMatchIndex < config.expectedPhotoTargets.length; photoMatchIndex++) {
        var matchPhotoName = config.expectedPhotoTargets[photoMatchIndex];
        if (pageItemName === matchPhotoName || pageItemPath.indexOf("/" + matchPhotoName) >= 0 || pageItemPath === matchPhotoName) {
          photoMatches[matchPhotoName].matchingPageItemCount++;
          photoMatches[matchPhotoName].paths.push(pageItemPath);
        }
      }
    }

    var boundsMatches = {};
    for (var boundsExpectedIndex = 0; boundsExpectedIndex < config.expectedTextKeys.length; boundsExpectedIndex++) {
      boundsMatches[config.expectedTextKeys[boundsExpectedIndex]] = [];
    }
    var forbiddenBoundsMatches = {};
    for (var forbiddenBoundsIndex = 0; forbiddenBoundsIndex < forbiddenTextKeys.length; forbiddenBoundsIndex++) {
      forbiddenBoundsMatches[String(forbiddenTextKeys[forbiddenBoundsIndex])] = [];
    }
    var namedBoundsCount = 0;
    auditStage = "scan_bounds";
    if (boundsLayer) {
      for (var boundsIndex = 0; boundsIndex < boundsLayer.pageItems.length; boundsIndex++) {
        var boundsItem = boundsLayer.pageItems[boundsIndex];
        if (String(boundsItem.typename || "") !== "PathItem") continue;
        var boundsName = String(boundsItem.name || "");
        if (boundsName) namedBoundsCount++;
        if (expectedKeyMap[boundsName]) boundsMatches[boundsName].push({ index: boundsIndex });
        if (forbiddenKeyMap[boundsName]) forbiddenBoundsMatches[boundsName].push({ index: boundsIndex });
      }
    }

    var keyRecords = [];
    for (var keyIndex = 0; keyIndex < config.expectedTextKeys.length; keyIndex++) {
      var key = config.expectedTextKeys[keyIndex];
      var boundsCount = boundsMatches[key].length;
      var textCount = textFrameMatches[key].length;
      keyRecords.push({ key: key, boundsCount: boundsCount, textFrameCount: textCount, textFrames: textFrameMatches[key] });
      if (boundsCount !== 1) issues.push("text bound must exist exactly once: " + key + " count=" + boundsCount);
      if (textCount !== 1) issues.push("TextFrame must exist exactly once: " + key + " count=" + textCount);
    }
    if (namedBoundsCount !== config.expectedTextKeys.length) {
      issues.push("named text bound count expected=" + config.expectedTextKeys.length + " actual=" + namedBoundsCount);
    }

    var forbiddenKeyRecords = [];
    for (var forbiddenIndex = 0; forbiddenIndex < forbiddenTextKeys.length; forbiddenIndex++) {
      var forbiddenKey = String(forbiddenTextKeys[forbiddenIndex]);
      var forbiddenBoundsCount = forbiddenBoundsMatches[forbiddenKey].length;
      var forbiddenFrameCount = forbiddenTextFrameMatches[forbiddenKey].length;
      forbiddenKeyRecords.push({
        key: forbiddenKey,
        boundsCount: forbiddenBoundsCount,
        textFrameCount: forbiddenFrameCount
      });
      if (forbiddenBoundsCount > 0) issues.push("forbidden text bound remains: " + forbiddenKey);
      if (forbiddenFrameCount > 0) issues.push("forbidden TextFrame remains: " + forbiddenKey);
    }

    var vectorContractRecords = [];
    var vectorContracts = config.vectorContracts || [];
    for (var vectorIndex = 0; vectorIndex < vectorContracts.length; vectorIndex++) {
      var vectorSpec = vectorContracts[vectorIndex];
      var vectorRecord = {
        key: String(vectorSpec.key || ""),
        libraryLayerCount: countNamedLayers(layers, vectorSpec.libraryLayer),
        slotsLayerCount: countNamedLayers(layers, vectorSpec.slotsLayer),
        outputLayerCount: countNamedLayers(layers, vectorSpec.outputLayer)
      };
      vectorContractRecords.push(vectorRecord);
      if (
        vectorRecord.libraryLayerCount !== 1 ||
        vectorRecord.slotsLayerCount !== 1 ||
        vectorRecord.outputLayerCount !== 1
      ) {
        issues.push("vector contract layers are incomplete: " + vectorRecord.key);
      }
    }

    var photoRecords = [];
    for (var photoIndex = 0; photoIndex < config.expectedPhotoTargets.length; photoIndex++) {
      var photoName = config.expectedPhotoTargets[photoIndex];
      var photoRecord = photoMatches[photoName];
      photoRecord.layerCount = countNamedLayers(layers, photoName);
      photoRecord.name = photoName;
      photoRecords.push(photoRecord);
      if (photoRecord.matchingPageItemCount < 1) issues.push("photo target has no page item: " + photoName);
    }

    var planRecord = countNamedPaths(planLayer, config.planSlotName);
    if (planRecord.count !== 1) issues.push("plan slot must exist exactly once: " + config.planSlotName + " count=" + planRecord.count);

    auditStage = "build_report";
    var artboard = documentRef.artboards[documentRef.artboards.getActiveArtboardIndex()].artboardRect;
    var report = {
      status: issues.length ? "fail" : "pass",
      inputAi: inputFile.fsName,
      artboard: {
        left: round(artboard[0]), top: round(artboard[1]), right: round(artboard[2]), bottom: round(artboard[3]),
        width: round(artboard[2] - artboard[0]), height: round(artboard[1] - artboard[3])
      },
      textContract: {
        expectedCount: config.expectedTextKeys.length,
        namedBoundsCount: namedBoundsCount,
        keys: keyRecords,
        forbiddenKeys: forbiddenKeyRecords
      },
      vectorContracts: vectorContractRecords,
      totalCanonicalContractCount: config.expectedTextKeys.length + vectorContractRecords.length,
      photoContract: { expectedCount: config.expectedPhotoTargets.length, targets: photoRecords },
      planContract: { name: config.planSlotName, count: planRecord.count, records: planRecord.records },
      equipmentContractLayers: {
        library: countNamedLayers(layers, config.equipmentLayers.library),
        slots: countNamedLayers(layers, config.equipmentLayers.slots),
        output: countNamedLayers(layers, config.equipmentLayers.output)
      },
      issues: issues
    };
    if (report.equipmentContractLayers.library !== 1 || report.equipmentContractLayers.slots !== 1 || report.equipmentContractLayers.output !== 1) {
      report.status = "fail";
      report.issues.push("equipment contract top-level layers are incomplete");
    }

    auditStage = "write_report";
    ensureFolder(outputFile.parent);
    outputFile.encoding = "UTF-8";
    if (!outputFile.open("w")) throw new Error("Cannot write audit: " + outputFile.fsName);
    outputFile.write(stringify(report));
    outputFile.close();
    auditResult = "normal-03 Gate 1 audit=" + report.status + " issues=" + report.issues.length;
  } catch (error) {
    throw new Error(
      "Gate 1 audit failed before report stage=" + auditStage +
      " line=" + String(error.line || "") +
      " source=" + String(error.source || "") +
      " error=" + String(error)
    );
  }
  documentRef.close(SaveOptions.DONOTSAVECHANGES);
  return auditResult;
}(arguments));
