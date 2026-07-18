(function (scriptArguments) {
  function readJson(file) {
    file.encoding = "UTF-8";
    if (!file.open("r")) throw new Error("Cannot open config: " + file.fsName);
    var text = file.read();
    file.close();
    var cleaned = String(text).replace(/^\uFEFF/, "");
    if (typeof JSON !== "undefined" && JSON.parse) return JSON.parse(cleaned);
    return eval("(" + cleaned + ")");
  }

  function appendLog(file, message) {
    file.encoding = "UTF-8";
    if (!file.open("a")) return;
    file.writeln(String(message));
    file.close();
  }

  function ensureFolder(folder) {
    if (folder.exists) return;
    if (folder.parent && !folder.parent.exists) ensureFolder(folder.parent);
    if (!folder.create()) throw new Error("Cannot create folder: " + folder.fsName);
  }

  function removeTopLayer(doc, name) {
    for (var index = doc.layers.length - 1; index >= 0; index--) {
      if (String(doc.layers[index].name) !== String(name)) continue;
      doc.layers[index].locked = false;
      doc.layers[index].visible = true;
      doc.layers[index].remove();
    }
  }

  function findOrCreateTopLayer(doc, name) {
    for (var index = 0; index < doc.layers.length; index++) {
      if (String(doc.layers[index].name) === String(name)) return doc.layers[index];
    }
    var layer = doc.layers.add();
    layer.name = String(name);
    return layer;
  }

  function findNamedTextFrames(doc, name) {
    var matches = [];
    for (var index = 0; index < doc.textFrames.length; index++) {
      if (String(doc.textFrames[index].name || "") === String(name)) {
        matches.push(doc.textFrames[index]);
      }
    }
    return matches;
  }

  function findNamedTextFrame(doc, name) {
    var matches = findNamedTextFrames(doc, name);
    if (matches.length !== 1) {
      throw new Error("Expected one TextFrame named " + name + ", actual=" + matches.length);
    }
    return matches[0];
  }

  function unlockAncestors(item) {
    var current = item;
    for (var depth = 0; current && depth < 30; depth++) {
      try { current.locked = false; } catch (_) {}
      try { current.hidden = false; } catch (_) {}
      try { current.visible = true; } catch (_) {}
      try { current = current.parent; } catch (_) { break; }
    }
  }

  function normalizeBounds(spec) {
    return {
      left: Number(spec.left),
      top: Number(spec.top),
      right: Number(spec.right),
      bottom: Number(spec.bottom),
      width: Number(spec.right) - Number(spec.left),
      height: Number(spec.top) - Number(spec.bottom)
    };
  }

  function boundsOf(item) {
    var bounds = item.visibleBounds;
    return {
      left: Number(bounds[0]),
      top: Number(bounds[1]),
      right: Number(bounds[2]),
      bottom: Number(bounds[3]),
      width: Number(bounds[2]) - Number(bounds[0]),
      height: Number(bounds[1]) - Number(bounds[3])
    };
  }

  function moveFrameToSlot(frame, slot) {
    var target = normalizeBounds(slot);
    var current = boundsOf(frame);
    frame.translate(target.left - current.left, target.top - current.top);
  }

  function moveToLayer(frame, layer, name, note) {
    unlockAncestors(frame);
    frame.name = String(name);
    frame.note = String(note || "auto-flyer source text frame");
    frame.move(layer, ElementPlacement.PLACEATBEGINNING);
    return frame;
  }

  function createVirtualFrame(doc, spec, textLayer) {
    if (findNamedTextFrames(doc, spec.name).length > 0) return;
    var source = findNamedTextFrame(doc, spec.source);
    var frame = source.duplicate();
    frame.contents = String(spec.contents);
    moveToLayer(frame, textLayer, spec.name, "auto-flyer canonical virtual source frame");
    moveFrameToSlot(frame, spec.bounds);
    frame.opacity = 0;
  }

  function addInvisibleRect(layer, spec, note) {
    var bounds = normalizeBounds(spec);
    var rect = layer.pathItems.rectangle(
      bounds.top,
      bounds.left,
      bounds.width,
      bounds.height
    );
    rect.name = String(spec.name || "");
    rect.note = String(note || "");
    rect.filled = false;
    rect.stroked = false;
    rect.guides = false;
    rect.clipping = false;
    rect.opacity = 0;
    return rect;
  }

  function preserveFixedWalkPrefix(doc, backgroundLayer, spec) {
    var matches = findNamedTextFrames(doc, spec.sourceName);
    if (matches.length !== 1) {
      throw new Error("Expected one fixed walk prefix, actual=" + matches.length);
    }
    moveToLayer(
      matches[0],
      backgroundLayer,
      spec.targetName,
      "auto-flyer fixed background text frame"
    );
  }

  function assertCanonicalFrames(doc, names) {
    for (var index = 0; index < names.length; index++) {
      var matches = findNamedTextFrames(doc, names[index]);
      if (matches.length !== 1) {
        throw new Error(
          "Expected exactly one canonical TextFrame named " + names[index] +
          ", actual=" + matches.length
        );
      }
    }
  }

  function exportThumbnail(doc, outputFile) {
    var options = new ExportOptionsJPEG();
    options.antiAliasing = true;
    options.artBoardClipping = true;
    options.qualitySetting = 90;
    options.horizontalScale = 100;
    options.verticalScale = 100;
    if (outputFile.exists) outputFile.remove();
    doc.exportFile(outputFile, ExportType.JPEG, options);
  }

  if (!scriptArguments || !scriptArguments.length) {
    throw new Error("Config path argument is required");
  }
  var configFile = new File(String(scriptArguments[0]));
  var config = readJson(configFile);
  var inputFile = new File(String(config.inputAi));
  var outputFile = new File(String(config.outputAi));
  var thumbnailFile = new File(String(config.thumbnailJpeg));
  var logFile = new File(String(config.logFile));
  ensureFolder(outputFile.parent);
  if (logFile.exists) logFile.remove();

  var previousInteractionLevel = app.userInteractionLevel;
  var previousDialogs = app.displayDialogs;
  var doc = null;
  try {
    try { app.userInteractionLevel = UserInteractionLevel.DONTDISPLAYALERTS; } catch (_) {}
    try { app.displayDialogs = DialogModes.NO; } catch (_) {}
    appendLog(logFile, "start normal-02 18-key patch");
    doc = app.open(inputFile);

    var textLayer = findOrCreateTopLayer(doc, config.textLayerName);
    var backgroundLayer = findOrCreateTopLayer(doc, config.backgroundLayerName);
    textLayer.locked = false;
    textLayer.visible = true;
    backgroundLayer.locked = false;
    backgroundLayer.visible = true;

    preserveFixedWalkPrefix(doc, backgroundLayer, config.fixedWalkPrefix);
    for (var virtualIndex = 0; virtualIndex < config.virtualFrames.length; virtualIndex++) {
      createVirtualFrame(doc, config.virtualFrames[virtualIndex], textLayer);
    }

    removeTopLayer(doc, config.textBoundsLayerName);
    var textBoundsLayer = doc.layers.add();
    textBoundsLayer.name = config.textBoundsLayerName;
    for (var slotIndex = 0; slotIndex < config.textSlots.length; slotIndex++) {
      addInvisibleRect(
        textBoundsLayer,
        config.textSlots[slotIndex],
        "auto-flyer logical bounds"
      );
    }

    removeTopLayer(doc, config.planBoundsLayerName);
    var planBoundsLayer = doc.layers.add();
    planBoundsLayer.name = config.planBoundsLayerName;
    addInvisibleRect(planBoundsLayer, config.planBounds, "auto-flyer plan placement bounds");

    assertCanonicalFrames(doc, config.canonicalNames);
    if (outputFile.exists) outputFile.remove();
    var saveOptions = new IllustratorSaveOptions();
    saveOptions.pdfCompatible = true;
    saveOptions.compressed = true;
    doc.saveAs(outputFile, saveOptions);
    exportThumbnail(doc, thumbnailFile);
    appendLog(logFile, "canonicalTextFrames=" + config.canonicalNames.length);
    appendLog(logFile, "saved=" + outputFile.fsName);
    return "normal-02 prepared canonicalTextFrames=" + config.canonicalNames.length;
  } catch (error) {
    appendLog(logFile, "[ERROR] " + (error && error.message ? error.message : error));
    throw error;
  } finally {
    try { if (doc) doc.close(SaveOptions.DONOTSAVECHANGES); } catch (_) {}
    try { app.userInteractionLevel = previousInteractionLevel; } catch (_) {}
    try { app.displayDialogs = previousDialogs; } catch (_) {}
  }
})(typeof arguments !== "undefined" ? arguments : []);
