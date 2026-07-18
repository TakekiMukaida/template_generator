/* normal-01 の図面レイヤー名を正本化し、図面枠と注意書きの契約を監査する。 */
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
      for (var arrayIndex = 0; arrayIndex < value.length; arrayIndex++) {
        values.push(stringifyJson(value[arrayIndex]));
      }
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
    var value = parseJson(file.read());
    file.close();
    return value;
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

  function round(value) {
    return Math.round(Number(value) * 1000) / 1000;
  }

  function findTopLayer(documentRef, name) {
    for (var index = 0; index < documentRef.layers.length; index++) {
      if (String(documentRef.layers[index].name || "") === String(name)) {
        return documentRef.layers[index];
      }
    }
    return null;
  }

  function findNamedPath(layer, name) {
    for (var index = 0; index < layer.pathItems.length; index++) {
      if (String(layer.pathItems[index].name || "") === String(name)) {
        return layer.pathItems[index];
      }
    }
    return null;
  }

  function layerSummaries(documentRef) {
    var values = [];
    for (var index = 0; index < documentRef.layers.length; index++) {
      var layer = documentRef.layers[index];
      values.push({
        name: String(layer.name || ""),
        pageItemCount: Number(layer.pageItems.length),
        sublayerCount: Number(layer.layers.length)
      });
    }
    return values;
  }

  function textContents(layer) {
    var values = [];
    for (var index = 0; index < layer.textFrames.length; index++) {
      var contents = String(layer.textFrames[index].contents || "");
      if (contents) values.push(contents);
    }
    return values;
  }

  function assertNear(actual, expected, tolerance, label) {
    if (Math.abs(Number(actual) - Number(expected)) > Number(tolerance)) {
      throw new Error(label + " expected=" + expected + " actual=" + actual);
    }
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
  ensureParent(outputFile);
  ensureParent(reportFile);

  var previousInteractionLevel = app.userInteractionLevel;
  var previousDialogs = app.displayDialogs;
  var documentRef = null;
  try {
    app.userInteractionLevel = UserInteractionLevel.DONTDISPLAYALERTS;
    app.displayDialogs = DialogModes.NO;
    documentRef = app.open(inputFile);

    var sourceLayer = findTopLayer(documentRef, config.sourceLayer);
    var existingTargetLayer = findTopLayer(documentRef, config.targetLayer);
    if (!sourceLayer) throw new Error("Source plan layer not found: " + config.sourceLayer);
    if (existingTargetLayer && existingTargetLayer !== sourceLayer) {
      throw new Error("Target plan layer already exists: " + config.targetLayer);
    }
    sourceLayer.name = String(config.targetLayer);

    var guideLayer = findTopLayer(documentRef, config.planGuide.layer);
    if (!guideLayer) throw new Error("Plan guide layer not found: " + config.planGuide.layer);
    var guide = findNamedPath(guideLayer, config.planGuide.name);
    if (!guide) throw new Error("Plan guide not found: " + config.planGuide.name);
    var bounds = guide.geometricBounds;
    var width = Number(bounds[2]) - Number(bounds[0]);
    var height = Number(bounds[1]) - Number(bounds[3]);
    assertNear(width, config.planGuide.width, 0.001, "plan guide width");
    assertNear(height, config.planGuide.height, 0.001, "plan guide height");

    var noticeValues = textContents(sourceLayer);
    var requiredNotices = config.requiredNotices || [];
    for (var noticeIndex = 0; noticeIndex < requiredNotices.length; noticeIndex++) {
      var found = false;
      for (var textIndex = 0; textIndex < noticeValues.length; textIndex++) {
        if (noticeValues[textIndex].indexOf(String(requiredNotices[noticeIndex])) >= 0) {
          found = true;
          break;
        }
      }
      if (!found) throw new Error("Required plan notice not found: " + requiredNotices[noticeIndex]);
    }

    if (outputFile.exists && !outputFile.remove()) {
      throw new Error("Cannot replace output AI: " + outputFile.fsName);
    }
    var saveOptions = new IllustratorSaveOptions();
    saveOptions.pdfCompatible = true;
    saveOptions.compressed = true;
    documentRef.saveAs(outputFile, saveOptions);

    var report = {
      baseAiSha256: "__POPULATED_AFTER_ILLUSTRATOR_SAVE__",
      sourceLayer: String(config.sourceLayer),
      canonicalLayer: String(config.targetLayer),
      layers: layerSummaries(documentRef),
      planGuide: {
        layer: String(config.planGuide.layer),
        name: String(config.planGuide.name),
        geometricBounds: [round(bounds[0]), round(bounds[1]), round(bounds[2]), round(bounds[3])],
        width: round(width),
        height: round(height)
      },
      planLayerText: noticeValues,
      planLayerRasterCount: Number(sourceLayer.rasterItems.length),
      planLayerPlacedItemCount: Number(sourceLayer.placedItems.length)
    };
    reportFile.encoding = "UTF-8";
    if (!reportFile.open("w")) throw new Error("Cannot write report: " + reportFile.fsName);
    reportFile.write(stringifyJson(report));
    reportFile.close();
    return "normal-01 plan layer finalized: " + outputFile.fsName;
  } finally {
    try { if (documentRef) documentRef.close(SaveOptions.DONOTSAVECHANGES); } catch (_) {}
    try { app.userInteractionLevel = previousInteractionLevel; } catch (_) {}
    try { app.displayDialogs = previousDialogs; } catch (_) {}
  }
}(arguments));
