/* 元ネタの複合TextFrameと数値専用TextFrameをnormal-03へ復元する。 */
(function (invocationArguments) {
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
      var entries = [];
      for (var index = 0; index < value.length; index++) entries.push(stringify(value[index]));
      return "[" + entries.join(",") + "]";
    }
    var parts = [];
    for (var key in value) {
      if (value.hasOwnProperty(key)) parts.push(stringify(key) + ":" + stringify(value[key]));
    }
    return "{" + parts.join(",") + "}";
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

  function ensureParent(file) {
    if (file.parent.exists) return;
    if (!file.parent.create()) throw new Error("Cannot create folder: " + file.parent.fsName);
  }

  function findRootLayer(documentRef, name) {
    var matches = [];
    for (var index = 0; index < documentRef.layers.length; index++) {
      if (String(documentRef.layers[index].name || "") === String(name)) {
        matches.push(documentRef.layers[index]);
      }
    }
    if (matches.length !== 1) {
      throw new Error("Expected one root layer " + name + ", found " + matches.length);
    }
    return matches[0];
  }

  function unlockLayerTree(layer) {
    layer.visible = true;
    layer.locked = false;
    for (var index = 0; index < layer.layers.length; index++) unlockLayerTree(layer.layers[index]);
  }

  function findNamedTextFrame(documentRef, name) {
    var matches = [];
    for (var index = 0; index < documentRef.textFrames.length; index++) {
      if (String(documentRef.textFrames[index].name || "") === String(name)) {
        matches.push(documentRef.textFrames[index]);
      }
    }
    if (matches.length !== 1) {
      throw new Error("Expected one TextFrame " + name + ", found " + matches.length);
    }
    return matches[0];
  }

  function findSourceTextFrame(documentRef, spec) {
    var matches = [];
    for (var index = 0; index < documentRef.textFrames.length; index++) {
      var frame = documentRef.textFrames[index];
      if (String(frame.contents || "") !== String(spec.contents)) continue;
      var position = frame.position;
      if (Math.abs(Number(position[0]) - Number(spec.position.x)) > 0.02) continue;
      if (Math.abs(Number(position[1]) - Number(spec.position.y)) > 0.02) continue;
      matches.push(frame);
    }
    if (matches.length !== 1) {
      throw new Error(
        "Expected one source TextFrame contents=" + spec.contents + ", found " + matches.length
      );
    }
    return matches[0];
  }

  function findDirectPath(layer, name) {
    var matches = [];
    for (var index = 0; index < layer.pathItems.length; index++) {
      var path = layer.pathItems[index];
      if (path.parent === layer && String(path.name || "") === String(name)) matches.push(path);
    }
    if (matches.length !== 1) {
      throw new Error("Expected one direct path " + name + " in " + layer.name + ", found " + matches.length);
    }
    return matches[0];
  }

  function removeNamedTextFrame(documentRef, name) {
    var frame = findNamedTextFrame(documentRef, name);
    frame.locked = false;
    frame.hidden = false;
    frame.remove();
  }

  function removeDirectPath(layer, name) {
    var path = findDirectPath(layer, name);
    path.locked = false;
    path.hidden = false;
    path.remove();
  }

  function boundsRecord(item) {
    var bounds = item.geometricBounds;
    return {
      left: Number(bounds[0]),
      top: Number(bounds[1]),
      right: Number(bounds[2]),
      bottom: Number(bounds[3])
    };
  }

  function createBound(layer, spec) {
    var bounds = spec.bounds;
    var path = layer.pathItems.rectangle(
      Number(bounds.top),
      Number(bounds.left),
      Number(bounds.right) - Number(bounds.left),
      Number(bounds.top) - Number(bounds.bottom)
    );
    path.name = String(spec.targetName);
    path.note = String(spec.note || "normal-03 source-faithful logical bounds");
    path.closed = true;
    path.clipping = false;
    path.guides = false;
    path.filled = false;
    path.stroked = false;
    path.opacity = 100;
    path.locked = false;
    path.hidden = false;
    return path;
  }

  function importFrame(sourceDocument, destinationLayer, spec) {
    var sourceFrame = findSourceTextFrame(sourceDocument, spec.source);
    sourceFrame.locked = false;
    sourceFrame.hidden = false;
    var imported = sourceFrame.duplicate(destinationLayer, ElementPlacement.PLACEATBEGINNING);
    imported.name = String(spec.targetName);
    imported.locked = false;
    imported.hidden = false;
    return imported;
  }

  if (!invocationArguments || !invocationArguments.length) throw new Error("Config path is required");
  var configFile = new File(String(invocationArguments[0]));
  var config = readJson(configFile);
  var inputFile = new File(resolvePath(config.inputAi, configFile.parent));
  var sourceFile = new File(resolvePath(config.sourceAi, configFile.parent));
  var outputFile = new File(resolvePath(config.outputAi, configFile.parent));
  var reportFile = new File(resolvePath(config.reportJson, configFile.parent));
  if (!inputFile.exists) throw new Error("Input AI not found: " + inputFile.fsName);
  if (!sourceFile.exists) throw new Error("Source AI not found: " + sourceFile.fsName);
  if (outputFile.exists) throw new Error("Refusing to overwrite output AI: " + outputFile.fsName);
  ensureParent(outputFile);
  ensureParent(reportFile);

  var previousLevel = app.userInteractionLevel;
  var previousDialogs = app.displayDialogs;
  var destinationDocument = null;
  var sourceDocument = null;
  var report = {
    status: "fail",
    inputAi: inputFile.fsName,
    sourceAi: sourceFile.fsName,
    outputAi: outputFile.fsName,
    replacements: [],
    importedStaticFrames: []
  };
  try {
    app.userInteractionLevel = UserInteractionLevel.DONTDISPLAYALERTS;
    app.displayDialogs = DialogModes.NO;
    destinationDocument = app.open(inputFile);
    sourceDocument = app.open(sourceFile);

    var destinationTextLayer = findRootLayer(destinationDocument, String(config.textLayer));
    var destinationBoundsLayer = findRootLayer(destinationDocument, String(config.textBoundsLayer));
    var sourceTextLayer = findRootLayer(sourceDocument, String(config.textLayer));
    unlockLayerTree(destinationTextLayer);
    unlockLayerTree(destinationBoundsLayer);
    unlockLayerTree(sourceTextLayer);

    var replacements = config.replacements || [];
    for (var replacementIndex = 0; replacementIndex < replacements.length; replacementIndex++) {
      var replacement = replacements[replacementIndex];
      var removedFrames = replacement.removeTextFrames || [];
      var removedBounds = replacement.removeBounds || [];
      for (var frameIndex = 0; frameIndex < removedFrames.length; frameIndex++) {
        removeNamedTextFrame(destinationDocument, String(removedFrames[frameIndex]));
      }
      for (var boundIndex = 0; boundIndex < removedBounds.length; boundIndex++) {
        removeDirectPath(destinationBoundsLayer, String(removedBounds[boundIndex]));
      }

      var imported = importFrame(sourceDocument, destinationTextLayer, replacement);
      var bound = createBound(destinationBoundsLayer, replacement);
      report.replacements.push({
        targetName: String(replacement.targetName),
        contents: String(imported.contents),
        frameBounds: boundsRecord(imported),
        logicalBounds: boundsRecord(bound),
        removedTextFrames: removedFrames,
        removedBounds: removedBounds
      });
    }

    var staticFrames = config.importStaticFrames || [];
    for (var staticIndex = 0; staticIndex < staticFrames.length; staticIndex++) {
      var staticSpec = staticFrames[staticIndex];
      var staticFrame = importFrame(sourceDocument, destinationTextLayer, staticSpec);
      report.importedStaticFrames.push({
        targetName: String(staticSpec.targetName),
        contents: String(staticFrame.contents),
        frameBounds: boundsRecord(staticFrame)
      });
    }

    var pointSpec = config.pointReplacement;
    removeNamedTextFrame(destinationDocument, String(pointSpec.removeTextFrame));
    var importedPoint = importFrame(sourceDocument, destinationTextLayer, pointSpec);
    report.replacements.push({
      targetName: String(pointSpec.targetName),
      contents: String(importedPoint.contents),
      frameBounds: boundsRecord(importedPoint),
      logicalBounds: boundsRecord(findDirectPath(destinationBoundsLayer, String(pointSpec.targetName))),
      removedTextFrames: [String(pointSpec.removeTextFrame)],
      removedBounds: []
    });

    var managementLayers = config.hiddenManagementLayers || [];
    for (var layerIndex = 0; layerIndex < managementLayers.length; layerIndex++) {
      var managementLayer = findRootLayer(destinationDocument, String(managementLayers[layerIndex]));
      managementLayer.printable = false;
      managementLayer.visible = false;
      managementLayer.locked = false;
    }

    sourceDocument.close(SaveOptions.DONOTSAVECHANGES);
    sourceDocument = null;

    var saveOptions = new IllustratorSaveOptions();
    saveOptions.pdfCompatible = true;
    saveOptions.compressed = true;
    destinationDocument.saveAs(outputFile, saveOptions);
    report.status = "pass";

    reportFile.encoding = "UTF-8";
    if (!reportFile.open("w")) throw new Error("Cannot write report: " + reportFile.fsName);
    reportFile.write(stringify(report));
    reportFile.close();

    destinationDocument.close(SaveOptions.DONOTSAVECHANGES);
    destinationDocument = null;
    return "normal-03 source-faithful text patch=pass output=" + outputFile.fsName;
  } finally {
    if (sourceDocument) {
      try { sourceDocument.close(SaveOptions.DONOTSAVECHANGES); } catch (_) {}
    }
    if (destinationDocument) {
      try { destinationDocument.close(SaveOptions.DONOTSAVECHANGES); } catch (_) {}
    }
    app.userInteractionLevel = previousLevel;
    app.displayDialogs = previousDialogs;
  }
}(arguments));
