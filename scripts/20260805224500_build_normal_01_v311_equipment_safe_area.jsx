// normal-01 v309を変更せず、4〜6項目で使う通常版7設備を縮小したv311候補を生成する。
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
    for (var itemIndex = 0; itemIndex < layer.pageItems.length; itemIndex += 1) {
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

  function openDocumentRecords() {
    var records = [];
    for (var index = 0; index < app.documents.length; index += 1) {
      var documentRef = app.documents[index];
      var path = "";
      try { path = documentRef.fullName.fsName; } catch (_) {}
      records.push({ name: String(documentRef.name || ""), path: path, saved: !!documentRef.saved });
    }
    return records;
  }

  function findExactLayer(layers, name, label) {
    var matches = [];
    for (var index = 0; index < layers.length; index += 1) {
      if (String(layers[index].name || "") === String(name)) matches.push(layers[index]);
    }
    if (matches.length !== 1) throw new Error(label + " must be exact-one: " + name + "=" + matches.length);
    return matches[0];
  }

  function findTopLayer(documentRef, name) {
    return findExactLayer(documentRef.layers, name, "top layer");
  }

  function findChildLayer(parentLayer, name) {
    return findExactLayer(parentLayer.layers, name, "child layer " + parentLayer.name);
  }

  function directItems(layer) {
    var items = [];
    for (var index = 0; index < layer.pageItems.length; index += 1) {
      try {
        if (layer.pageItems[index].parent === layer) items.push(layer.pageItems[index]);
      } catch (_) {}
    }
    return items;
  }

  function snapshotBounds(exchangeLibrary, componentNames) {
    var snapshot = {};
    for (var index = 0; index < componentNames.length; index += 1) {
      var name = String(componentNames[index]);
      var bounds = collectLayerBounds(findChildLayer(exchangeLibrary, name));
      if (!bounds) throw new Error("component bounds missing: " + name);
      snapshot[name] = bounds;
    }
    return snapshot;
  }

  function sameBounds(left, right) {
    return left.left === right.left && left.top === right.top &&
      left.right === right.right && left.bottom === right.bottom;
  }

  function resizeComponents(exchangeLibrary, componentIds, scalePercent) {
    var reports = [];
    for (var index = 0; index < componentIds.length; index += 1) {
      var componentId = String(componentIds[index]);
      var layer = findChildLayer(exchangeLibrary, componentId);
      var before = collectLayerBounds(layer);
      var items = directItems(layer);
      if (!before) throw new Error("component bounds missing: " + componentId);
      if (items.length < 1) throw new Error("component direct item count mismatch: " + componentId + "=" + items.length);
      var resizeTarget = items[0];
      if (items.length > 1) {
        var resizeGroup = layer.groupItems.add();
        resizeGroup.name = componentId;
        for (var moveIndex = items.length - 1; moveIndex >= 0; moveIndex -= 1) {
          items[moveIndex].move(resizeGroup, ElementPlacement.PLACEATBEGINNING);
        }
        var groupedBounds = collectLayerBounds(layer);
        if (!sameBounds(before, groupedBounds)) throw new Error("grouping changed component bounds: " + componentId);
        resizeTarget = resizeGroup;
      }
      resizeTarget.resize(
        Number(scalePercent),
        Number(scalePercent),
        true,
        true,
        true,
        true,
        Number(scalePercent),
        Transformation.CENTER
      );
      var after = collectLayerBounds(layer);
      var expectedRatio = Number(scalePercent) / 100;
      var widthRatio = after.width / before.width;
      var heightRatio = after.height / before.height;
      if (Math.abs(widthRatio - expectedRatio) > 0.002) throw new Error("width ratio mismatch: " + componentId);
      if (Math.abs(heightRatio - expectedRatio) > 0.002) throw new Error("height ratio mismatch: " + componentId);
      if (Math.abs(after.centerX - before.centerX) > 0.01 || Math.abs(after.centerY - before.centerY) > 0.01) {
        throw new Error("component center changed: " + componentId);
      }
      reports.push({
        componentId: componentId,
        scalePercent: Number(scalePercent),
        directItemCountBefore: items.length,
        directItemCountAfter: directItems(layer).length,
        before: before,
        after: after,
        widthRatio: round(widthRatio),
        heightRatio: round(heightRatio)
      });
    }
    return reports;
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

  function auditSavedAi(file, config, expectedUntouchedBounds) {
    var documentRef = app.open(file);
    try {
      var libraryLayer = findTopLayer(documentRef, config.layers.library);
      var slotsLayer = findTopLayer(documentRef, config.layers.slots);
      var outputLayer = findTopLayer(documentRef, config.layers.output);
      var exchangeLibrary = findChildLayer(libraryLayer, "new_exchange");
      var untouchedBounds = snapshotBounds(exchangeLibrary, config.untouchedComponentNames);
      var issues = [];
      if (libraryLayer.visible || libraryLayer.printable) issues.push("library must remain hidden/non-printing");
      if (slotsLayer.visible || slotsLayer.printable) issues.push("slots must remain hidden/non-printing");
      if (!outputLayer.visible || !outputLayer.printable) issues.push("output must remain visible/printing");
      if (outputLayer.pageItems.length !== 0 || outputLayer.layers.length !== 0) issues.push("output must remain empty");
      for (var index = 0; index < config.untouchedComponentNames.length; index += 1) {
        var name = String(config.untouchedComponentNames[index]);
        if (!sameBounds(expectedUntouchedBounds[name], untouchedBounds[name])) issues.push("untouched bounds changed: " + name);
      }
      return {
        status: issues.length === 0 ? "pass" : "fail",
        issues: issues,
        untouchedBounds: untouchedBounds,
        output: {
          pageItemCount: Number(outputLayer.pageItems.length),
          layerCount: Number(outputLayer.layers.length)
        }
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
  var outputAiFile = new File(resolvePath(config.outputs.baseAi, configFile.parent));
  var outputPngFile = new File(resolvePath(config.outputs.emptyPng, configFile.parent));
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
    var libraryLayer = findTopLayer(documentRef, config.layers.library);
    var slotsLayer = findTopLayer(documentRef, config.layers.slots);
    var outputLayer = findTopLayer(documentRef, config.layers.output);
    var exchangeLibrary = findChildLayer(libraryLayer, "new_exchange");
    libraryLayer.visible = true;
    libraryLayer.printable = false;
    var untouchedBefore = snapshotBounds(exchangeLibrary, config.untouchedComponentNames);
    phase = "resize_normal_components";
    var resizeReports = resizeComponents(exchangeLibrary, config.resizeComponentIds, config.scalePercent);
    var untouchedAfter = snapshotBounds(exchangeLibrary, config.untouchedComponentNames);
    for (var untouchedIndex = 0; untouchedIndex < config.untouchedComponentNames.length; untouchedIndex += 1) {
      var untouchedName = String(config.untouchedComponentNames[untouchedIndex]);
      if (!sameBounds(untouchedBefore[untouchedName], untouchedAfter[untouchedName])) {
        throw new Error("untouched component changed: " + untouchedName);
      }
    }
    libraryLayer.visible = false;
    slotsLayer.visible = false;
    slotsLayer.printable = false;
    outputLayer.visible = true;
    outputLayer.printable = true;
    phase = "save_candidate";
    saveAi(documentRef, outputAiFile);
    phase = "export_empty_png";
    exportPng(documentRef, outputPngFile, config.pngScalePercent);
    documentRef.close(SaveOptions.DONOTSAVECHANGES);
    documentRef = null;
    phase = "reopen_audit";
    var reopenedAudit = auditSavedAi(outputAiFile, config, untouchedBefore);
    var afterDocuments = openDocumentRecords();
    var report = {
      status: reopenedAudit.status === "pass" && afterDocuments.length === 0 ? "pass" : "fail",
      phase: "complete",
      version: String(config.version),
      inputAi: inputFile.fsName,
      outputs: { baseAi: outputAiFile.fsName, emptyPng: outputPngFile.fsName },
      resizedComponents: resizeReports,
      untouchedBefore: untouchedBefore,
      untouchedAfter: untouchedAfter,
      reopenedAudit: reopenedAudit,
      beforeDocuments: beforeDocuments,
      afterDocuments: afterDocuments
    };
    writeJson(reportFile, report);
    if (report.status !== "pass") throw new Error("reopened audit failed: " + report.reopenedAudit.issues.join(", "));
  } catch (error) {
    try {
      writeJson(reportFile, {
        status: "fail",
        phase: phase,
        error: String(error),
        beforeDocuments: beforeDocuments,
        openDocumentsAtFailure: openDocumentRecords()
      });
    } catch (_) {}
    throw error;
  } finally {
    if (documentRef) {
      try { documentRef.close(SaveOptions.DONOTSAVECHANGES); } catch (_) {}
    }
    try { app.userInteractionLevel = previousLevel; } catch (_) {}
    try { app.displayDialogs = previousDialogs; } catch (_) {}
  }
})(typeof arguments !== "undefined" ? arguments : []);
