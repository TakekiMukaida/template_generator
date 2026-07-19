/* Patch normal-03-v1 2026.07.19.3 source typography and fixed raster semantics. */
(function (invocationArguments) {
  function unwrapScriptArguments(value) {
    var current = value;
    while (current && current.length === 1 && typeof current[0] === "object" && current[0] !== current) {
      current = current[0];
    }
    return current;
  }

  invocationArguments = unwrapScriptArguments(invocationArguments);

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
    var value = parseJson(file.read());
    file.close();
    return value;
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

  function boundsObject(bounds) {
    return {
      left: round(bounds[0]),
      top: round(bounds[1]),
      right: round(bounds[2]),
      bottom: round(bounds[3]),
      width: round(bounds[2] - bounds[0]),
      height: round(bounds[1] - bounds[3])
    };
  }

  function frameRecord(frame) {
    var attributes = frame.textRange.characterAttributes;
    var font = attributes.textFont;
    var position = frame.position;
    var runs = [];
    for (var index = 0; index < frame.characters.length; index++) {
      var charAttributes = frame.characters[index].characterAttributes;
      var charFont = charAttributes.textFont;
      runs.push({
        index: index,
        font: String(charFont.name || ""),
        size: round(charAttributes.size),
        tracking: round(charAttributes.tracking),
        leading: round(charAttributes.leading),
        autoLeading: Boolean(charAttributes.autoLeading),
        horizontalScale: round(charAttributes.horizontalScale),
        verticalScale: round(charAttributes.verticalScale),
        baselineShift: round(charAttributes.baselineShift)
      });
    }
    return {
      name: String(frame.name || ""),
      contents: String(frame.contents || ""),
      position: { x: round(position[0]), y: round(position[1]) },
      visibleBounds: boundsObject(frame.visibleBounds),
      font: String(font.name || ""),
      size: round(attributes.size),
      tracking: round(attributes.tracking),
      leading: round(attributes.leading),
      autoLeading: Boolean(attributes.autoLeading),
      runs: runs
    };
  }

  function rasterRecord(raster) {
    return {
      name: String(raster.name || ""),
      embedded: Boolean(raster.embedded),
      visibleBounds: boundsObject(raster.visibleBounds)
    };
  }

  function findTextFrame(documentRef, name) {
    var matches = [];
    for (var index = 0; index < documentRef.textFrames.length; index++) {
      if (String(documentRef.textFrames[index].name || "") === String(name)) {
        matches.push(documentRef.textFrames[index]);
      }
    }
    if (matches.length !== 1) {
      throw new Error("TextFrame " + name + " expected=1 actual=" + matches.length);
    }
    return matches[0];
  }

  function findRaster(documentRef, name) {
    var matches = [];
    for (var index = 0; index < documentRef.rasterItems.length; index++) {
      if (String(documentRef.rasterItems[index].name || "") === String(name)) {
        matches.push(documentRef.rasterItems[index]);
      }
    }
    if (matches.length !== 1) {
      throw new Error("RasterItem " + name + " expected=1 actual=" + matches.length);
    }
    return matches[0];
  }

  function findTopLayer(documentRef, name) {
    for (var index = 0; index < documentRef.layers.length; index++) {
      if (String(documentRef.layers[index].name || "") === String(name)) {
        return documentRef.layers[index];
      }
    }
    throw new Error("Layer not found: " + name);
  }

  function findPathItem(layer, name) {
    var matches = [];
    for (var index = 0; index < layer.pathItems.length; index++) {
      if (String(layer.pathItems[index].name || "") === String(name)) {
        matches.push(layer.pathItems[index]);
      }
    }
    if (matches.length !== 1) {
      throw new Error("PathItem " + name + " expected=1 actual=" + matches.length);
    }
    return matches[0];
  }

  function movePointX(pathPoint, delta) {
    var anchor = pathPoint.anchor;
    var leftDirection = pathPoint.leftDirection;
    var rightDirection = pathPoint.rightDirection;
    pathPoint.anchor = [anchor[0] + delta, anchor[1]];
    pathPoint.leftDirection = [leftDirection[0] + delta, leftDirection[1]];
    pathPoint.rightDirection = [rightDirection[0] + delta, rightDirection[1]];
  }

  function extendRightEdgeToContain(path, contentBounds, margin) {
    var before = boundsObject(path.visibleBounds);
    var requiredRight = Number(contentBounds.right) + Number(margin || 0);
    var delta = Math.max(0, requiredRight - before.right);
    if (delta > 0) {
      var geometric = path.geometricBounds;
      var right = Number(geometric[2]);
      for (var index = 0; index < path.pathPoints.length; index++) {
        var anchor = path.pathPoints[index].anchor;
        if (Math.abs(Number(anchor[0]) - right) < 0.01) movePointX(path.pathPoints[index], delta);
      }
    }
    return {
      before: before,
      contentBounds: contentBounds,
      safetyMargin: round(margin || 0),
      appliedRightEdgeDelta: round(delta),
      after: boundsObject(path.visibleBounds)
    };
  }

  function extendLeftEdge(path, amount) {
    var before = boundsObject(path.visibleBounds);
    var geometric = path.geometricBounds;
    var left = Number(geometric[0]);
    var delta = -Math.max(0, Number(amount || 0));
    for (var index = 0; index < path.pathPoints.length; index++) {
      var anchor = path.pathPoints[index].anchor;
      if (Math.abs(Number(anchor[0]) - left) < 0.01) movePointX(path.pathPoints[index], delta);
    }
    return {
      before: before,
      appliedLeftEdgeDelta: round(delta),
      after: boundsObject(path.visibleBounds)
    };
  }

  function setFrameFont(frame, font) {
    frame.textRange.characterAttributes.textFont = font;
    for (var index = 0; index < frame.characters.length; index++) {
      frame.characters[index].characterAttributes.textFont = font;
    }
  }

  function setTracking(frame, tracking) {
    frame.textRange.characterAttributes.tracking = tracking;
    for (var index = 0; index < frame.characters.length; index++) {
      frame.characters[index].characterAttributes.tracking = tracking;
    }
  }

  function setLeading(frame, leading) {
    frame.textRange.characterAttributes.autoLeading = false;
    frame.textRange.characterAttributes.leading = leading;
    for (var index = 0; index < frame.characters.length; index++) {
      frame.characters[index].characterAttributes.autoLeading = false;
      frame.characters[index].characterAttributes.leading = leading;
    }
  }

  function renameRasterAndNamedParents(raster, name) {
    var oldName = String(raster.name || "");
    raster.name = name;
    raster.note = "auto-flyer fixed decoration; not a replacement target";
    var parent = raster.parent;
    while (parent && parent.typename === "GroupItem") {
      if (String(parent.name || "") === oldName) parent.name = name;
      parent = parent.parent;
    }
  }

  if (!invocationArguments || !invocationArguments.length) throw new Error("Config path is required");
  var configFile = new File(String(invocationArguments[0]));
  var config = readJson(configFile);
  var inputFile = new File(resolvePath(config.inputAi, configFile.parent));
  var outputFile = new File(resolvePath(config.outputAi, configFile.parent));
  var reportFile = new File(resolvePath(config.reportJson, configFile.parent));
  if (!inputFile.exists) throw new Error("Input AI not found: " + inputFile.fsName);
  ensureFolder(outputFile.parent);
  ensureFolder(reportFile.parent);

  var documentRef = null;
  var report = {
    status: "fail",
    inputAi: inputFile.fsName,
    outputAi: outputFile.fsName,
    textFrames: {},
    rasters: [],
    logicalBounds: {}
  };
  try {
    var saveInPlace = Boolean(config.copyThenSaveInPlace);
    if (saveInPlace) {
      if (outputFile.exists && !outputFile.remove()) {
        throw new Error("Cannot replace output AI: " + outputFile.fsName);
      }
      if (!inputFile.copy(outputFile)) {
        throw new Error("Cannot copy input AI to output: " + outputFile.fsName);
      }
      documentRef = app.open(outputFile);
    } else {
      documentRef = app.open(inputFile);
    }
    var priceFrame = findTextFrame(documentRef, "price");
    var stationFrame = findTextFrame(documentRef, "station_name");
    var point3Frame = findTextFrame(documentRef, "point3");
    var roomSizeFrame = findTextFrame(documentRef, "room_size");
    var detailFrame = findTextFrame(documentRef, "detail");
    report.textFrames.price = { before: frameRecord(priceFrame) };
    report.textFrames.station_name = { before: frameRecord(stationFrame) };
    report.textFrames.point3 = { before: frameRecord(point3Frame) };
    report.textFrames.room_size = { before: frameRecord(roomSizeFrame) };
    report.textFrames.detail = { before: frameRecord(detailFrame) };

    var replacementFont = app.textFonts.getByName(String(config.priceFont));
    setFrameFont(priceFrame, replacementFont);
    setTracking(stationFrame, Number(config.stationNameTracking));
    setTracking(point3Frame, Number(config.point3Tracking));
    setLeading(detailFrame, Number(config.detailLeading));

    var logicalBoundsLayer = findTopLayer(documentRef, "__text_bounds_debug__");
    var roomSizeLogicalBounds = findPathItem(logicalBoundsLayer, "room_size");
    report.logicalBounds.room_size = extendRightEdgeToContain(
      roomSizeLogicalBounds,
      boundsObject(roomSizeFrame.visibleBounds),
      Number(config.roomSizeLogicalBoundsSafetyMargin)
    );
    var stationNameLogicalBounds = findPathItem(logicalBoundsLayer, "station_name");
    report.logicalBounds.station_name = extendLeftEdge(
      stationNameLogicalBounds,
      Number(config.stationNameLogicalLeftExpansion)
    );

    report.textFrames.price.after = frameRecord(priceFrame);
    report.textFrames.station_name.after = frameRecord(stationFrame);
    report.textFrames.point3.after = frameRecord(point3Frame);
    report.textFrames.room_size.after = frameRecord(roomSizeFrame);
    report.textFrames.detail.after = frameRecord(detailFrame);

    var rasterSpecs = config.fixedRasters || [];
    for (var rasterIndex = 0; rasterIndex < rasterSpecs.length; rasterIndex++) {
      var spec = rasterSpecs[rasterIndex];
      var raster = findRaster(documentRef, String(spec.from));
      var rasterChange = { before: rasterRecord(raster) };
      renameRasterAndNamedParents(raster, String(spec.to));
      rasterChange.after = rasterRecord(raster);
      report.rasters.push(rasterChange);
    }

    if (saveInPlace) {
      documentRef.save();
    } else {
      if (outputFile.exists && !outputFile.remove()) {
        throw new Error("Cannot replace output AI: " + outputFile.fsName);
      }
      var saveOptions = new IllustratorSaveOptions();
      saveOptions.pdfCompatible = true;
      saveOptions.compressed = true;
      documentRef.saveAs(outputFile, saveOptions);
    }

    report.status = "pass";
    reportFile.encoding = "UTF-8";
    if (!reportFile.open("w")) throw new Error("Cannot write report: " + reportFile.fsName);
    reportFile.write(stringify(report));
    reportFile.close();
    return "normal-03 v3 quality patch=pass output=" + outputFile.fsName;
  } finally {
    try { if (documentRef) documentRef.close(SaveOptions.DONOTSAVECHANGES); } catch (_) {}
  }
}(arguments));
