// normal-01 v312の軽量化を維持し、住所の論理枠だけを右へ20pt広げる。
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
      var values = [];
      for (var arrayIndex = 0; arrayIndex < value.length; arrayIndex += 1) {
        values.push(stringify(value[arrayIndex]));
      }
      return "[" + values.join(",") + "]";
    }
    var pairs = [];
    for (var key in value) {
      if (value.hasOwnProperty(key)) pairs.push(stringify(key) + ":" + stringify(value[key]));
    }
    return "{" + pairs.join(",") + "}";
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

  function boundsRecord(item) {
    var geometric = item.geometricBounds;
    return {
      left: round(geometric[0]),
      top: round(geometric[1]),
      right: round(geometric[2]),
      bottom: round(geometric[3]),
      width: round(Number(geometric[2]) - Number(geometric[0])),
      height: round(Number(geometric[1]) - Number(geometric[3]))
    };
  }

  function openDocumentRecords() {
    var records = [];
    for (var index = 0; index < app.documents.length; index += 1) {
      var documentRef = app.documents[index];
      records.push({
        name: String(documentRef.name || ""),
        path: documentRef.fullName.fsName,
        saved: !!documentRef.saved
      });
    }
    return records;
  }

  function exactTopLayer(documentRef, name) {
    var matches = [];
    for (var index = 0; index < documentRef.layers.length; index += 1) {
      if (String(documentRef.layers[index].name || "") === String(name)) {
        matches.push(documentRef.layers[index]);
      }
    }
    if (matches.length !== 1) throw new Error("Top layer must be exact-one: " + name + "=" + matches.length);
    return matches[0];
  }

  function directNamedPath(layer, name) {
    var matches = [];
    for (var index = 0; index < layer.pathItems.length; index += 1) {
      var item = layer.pathItems[index];
      if (item.parent === layer && String(item.name || "") === String(name)) matches.push(item);
    }
    if (matches.length !== 1) throw new Error("Path must be exact-one: " + name + "=" + matches.length);
    return matches[0];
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

  function verifyReopened(file, config) {
    var documentRef = app.open(file);
    try {
      var layer = exactTopLayer(documentRef, config.boundsLayer);
      var item = directNamedPath(layer, config.targetName);
      var bounds = boundsRecord(item);
      var failures = [];
      if (Math.abs(bounds.left - Number(config.expectedLeft)) > 0.05) failures.push("left");
      if (Math.abs(bounds.top - Number(config.expectedTop)) > 0.05) failures.push("top");
      if (Math.abs(bounds.width - Number(config.targetWidth)) > 0.05) failures.push("width");
      if (Math.abs(bounds.height - Number(config.expectedHeight)) > 0.05) failures.push("height");
      return {
        status: failures.length === 0 ? "pass" : "fail",
        failures: failures,
        bounds: bounds,
        layerVisible: !!layer.visible,
        layerPrintable: !!layer.printable
      };
    } finally {
      documentRef.close(SaveOptions.DONOTSAVECHANGES);
    }
  }

  var configPath = scriptArguments && scriptArguments.length ? String(scriptArguments[0]) : "build.config.json";
  var configFile = new File(configPath);
  if (!configFile.exists) configFile = new File(File($.fileName).parent.fsName + "/build.config.json");
  var config = readJson(configFile);
  var inputFile = new File(resolvePath(config.inputAi, configFile.parent));
  var outputFile = new File(resolvePath(config.outputs.baseAi, configFile.parent));
  var sourcePng = new File(resolvePath(config.outputs.sourcePng, configFile.parent));
  var candidatePng = new File(resolvePath(config.outputs.candidatePng, configFile.parent));
  var reportFile = new File(resolvePath(config.outputs.reportJson, configFile.parent));
  if (!inputFile.exists) throw new Error("Input AI is missing: " + inputFile.fsName);

  var previousLevel = app.userInteractionLevel;
  var previousDialogs = app.displayDialogs;
  var beforeDocuments = openDocumentRecords();
  var documentRef = null;
  var phase = "initialize";
  try {
    if (beforeDocuments.length !== 0) throw new Error("Illustrator has inherited open documents");
    app.userInteractionLevel = UserInteractionLevel.DONTDISPLAYALERTS;
    try { app.displayDialogs = DialogModes.NO; } catch (_) {}
    phase = "open_input";
    documentRef = app.open(inputFile);
    exportPng(documentRef, sourcePng, config.pngScalePercent);
    var layer = exactTopLayer(documentRef, config.boundsLayer);
    var item = directNamedPath(layer, config.targetName);
    var beforeBounds = boundsRecord(item);
    var sourceVisibleBounds = item.visibleBounds;
    var sourceVisibleLeft = Number(sourceVisibleBounds[0]);
    var sourceVisibleTop = Number(sourceVisibleBounds[1]);
    var originalLayerLocked = !!layer.locked;
    var originalLayerVisible = !!layer.visible;
    var originalItemLocked = !!item.locked;
    var originalItemHidden = !!item.hidden;
    if (Math.abs(beforeBounds.left - Number(config.expectedLeft)) > 0.05) throw new Error("Unexpected source left");
    if (Math.abs(beforeBounds.width - Number(config.expectedWidth)) > 0.05) throw new Error("Unexpected source width");
    phase = "widen_address_bound";
    layer.locked = false;
    layer.visible = true;
    item.locked = false;
    item.hidden = false;
    item.width = Number(config.targetWidth);
    item.left = sourceVisibleLeft;
    item.top = sourceVisibleTop;
    var afterBounds = boundsRecord(item);
    item.hidden = originalItemHidden;
    item.locked = originalItemLocked;
    layer.visible = originalLayerVisible;
    layer.locked = originalLayerLocked;
    phase = "save_candidate";
    saveAi(documentRef, outputFile);
    exportPng(documentRef, candidatePng, config.pngScalePercent);
    documentRef.close(SaveOptions.DONOTSAVECHANGES);
    documentRef = null;
    phase = "reopen_audit";
    var reopened = verifyReopened(outputFile, config);
    var afterDocuments = openDocumentRecords();
    var report = {
      status: reopened.status === "pass" && afterDocuments.length === 0 ? "pass" : "fail",
      phase: "complete",
      version: String(config.version),
      targetName: String(config.targetName),
      inputAi: inputFile.fsName,
      outputAi: outputFile.fsName,
      inputAiBytes: Number(inputFile.length),
      outputAiBytes: Number(outputFile.length),
      beforeBounds: beforeBounds,
      afterBounds: afterBounds,
      reopenedAudit: reopened,
      beforeDocuments: beforeDocuments,
      afterDocuments: afterDocuments
    };
    writeJson(reportFile, report);
    return report.status === "pass" ?
      "normal-01 address fit pass" :
      "normal-01 address fit audit fail";
  } catch (error) {
    if (documentRef) {
      try { documentRef.close(SaveOptions.DONOTSAVECHANGES); } catch (_) {}
    }
    try {
      writeJson(reportFile, {
        status: "fail",
        phase: phase,
        error: String(error),
        beforeDocuments: beforeDocuments,
        afterDocuments: openDocumentRecords()
      });
    } catch (_) {}
    throw new Error(phase + ": " + String(error));
  } finally {
    app.userInteractionLevel = previousLevel;
    try { app.displayDialogs = previousDialogs; } catch (_) {}
  }
}(arguments));
