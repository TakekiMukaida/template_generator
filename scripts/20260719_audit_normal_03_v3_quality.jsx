/* normal-03-v1 v3 quality fields, fonts, and raster candidates audit. */
(function (invocationArguments) {
  if (typeof DialogModes === "undefined") { var DialogModes = { NO: 3 }; }

  function unwrapScriptArguments(value) {
    var current = value;
    while (current && current.length === 1 && typeof current[0] === "object" && current[0] !== current) {
      current = current[0];
    }
    return current;
  }

  invocationArguments = unwrapScriptArguments(invocationArguments);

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
      var arrayValues = [];
      for (var index = 0; index < value.length; index++) arrayValues.push(stringify(value[index]));
      return "[" + arrayValues.join(",") + "]";
    }
    var entries = [];
    for (var key in value) {
      if (value.hasOwnProperty(key)) entries.push(stringify(key) + ":" + stringify(value[key]));
    }
    return "{" + entries.join(",") + "}";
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

  function layerPath(item) {
    var names = [];
    var current = item;
    while (current && current.parent) {
      current = current.parent;
      if (!current || current.typename === "Document") break;
      if (current.typename === "Layer" || current.typename === "GroupItem") {
        names.unshift(String(current.name || ""));
      }
    }
    return names.join("/");
  }

  function fontObject(attributes) {
    var font = null;
    try { font = attributes.textFont; } catch (_) {}
    return {
      family: font ? String(font.family || "") : "",
      style: font ? String(font.style || "") : "",
      postScriptName: font ? String(font.name || "") : "",
      size: round(attributes.size),
      tracking: round(attributes.tracking),
      horizontalScale: round(attributes.horizontalScale),
      verticalScale: round(attributes.verticalScale),
      baselineShift: round(attributes.baselineShift)
    };
  }

  function sameRun(left, right) {
    return left.family === right.family &&
      left.style === right.style &&
      left.postScriptName === right.postScriptName &&
      left.size === right.size &&
      left.tracking === right.tracking &&
      left.horizontalScale === right.horizontalScale &&
      left.verticalScale === right.verticalScale &&
      left.baselineShift === right.baselineShift;
  }

  function characterRuns(frame) {
    var runs = [];
    for (var index = 0; index < frame.characters.length; index++) {
      var style = fontObject(frame.characters[index].characterAttributes);
      var last = runs.length ? runs[runs.length - 1] : null;
      if (last && sameRun(last.style, style)) {
        last.end = index + 1;
      } else {
        runs.push({ start: index, end: index + 1, style: style });
      }
    }
    return runs;
  }

  function frameRecord(frame, index, includeRuns) {
    var position = frame.position;
    var paragraph = frame.paragraphs.length ? frame.paragraphs[0].paragraphAttributes : null;
    var record = {
      index: index,
      name: String(frame.name || ""),
      contents: String(frame.contents || ""),
      layerPath: layerPath(frame),
      kind: String(frame.kind),
      position: { x: round(position[0]), y: round(position[1]) },
      baseline: { x: round(position[0]), y: round(position[1]) },
      visibleBounds: boundsObject(frame.visibleBounds),
      geometricBounds: boundsObject(frame.geometricBounds),
      contentLength: String(frame.contents || "").length,
      actualLineCount: frame.lines ? frame.lines.length : null,
      overset: (function () {
        try { return Boolean(frame.overflows); } catch (_) { return null; }
      }()),
      baseStyle: fontObject(frame.textRange.characterAttributes),
      characterRuns: includeRuns ? characterRuns(frame) : []
    };
    if (paragraph) {
      record.justification = String(paragraph.justification);
      record.leading = round(frame.textRange.characterAttributes.leading);
    }
    return record;
  }

  function findTopLayer(documentRef, name) {
    for (var index = 0; index < documentRef.layers.length; index++) {
      if (String(documentRef.layers[index].name || "") === String(name)) return documentRef.layers[index];
    }
    return null;
  }

  function findTextFrames(documentRef, name) {
    var matches = [];
    for (var index = 0; index < documentRef.textFrames.length; index++) {
      if (String(documentRef.textFrames[index].name || "") === String(name)) {
        matches.push({ frame: documentRef.textFrames[index], index: index });
      }
    }
    return matches;
  }

  function logicalBounds(documentRef, layerName, keys) {
    var result = {};
    var layer = findTopLayer(documentRef, layerName);
    if (!layer) return result;
    for (var keyIndex = 0; keyIndex < keys.length; keyIndex++) {
      var key = keys[keyIndex];
      var matches = [];
      for (var pathIndex = 0; pathIndex < layer.pathItems.length; pathIndex++) {
        var path = layer.pathItems[pathIndex];
        if (String(path.name || "") === key) matches.push(boundsObject(path.visibleBounds));
      }
      result[key] = matches;
    }
    return result;
  }

  if (!invocationArguments || invocationArguments.length < 2) {
    throw new Error("Usage: <input.ai> <output.json>");
  }
  var inputFile = new File(String(invocationArguments[0]));
  var outputFile = new File(String(invocationArguments[1]));
  if (!inputFile.exists) throw new Error("Input AI not found: " + inputFile.fsName);
  ensureFolder(outputFile.parent);

  var documentRef = null;
  try {
    documentRef = app.open(inputFile);

    var relevantKeys = [
      "room_size", "railway", "line", "station_name", "walking_time", "point2", "point3", "detail"
    ];
    var relevant = {};
    var sourceHanFrames = [];
    for (var keyIndex = 0; keyIndex < relevantKeys.length; keyIndex++) {
      var key = relevantKeys[keyIndex];
      relevant[key] = [];
      var matches = findTextFrames(documentRef, key);
      for (var matchIndex = 0; matchIndex < matches.length; matchIndex++) {
        relevant[key].push(frameRecord(matches[matchIndex].frame, matches[matchIndex].index, true));
      }
    }
    var priceMatches = findTextFrames(documentRef, "price");
    for (var priceIndex = 0; priceIndex < priceMatches.length; priceIndex++) {
      var priceRecord = frameRecord(priceMatches[priceIndex].frame, priceMatches[priceIndex].index, true);
      if (/SourceHanSansJP/i.test(priceRecord.baseStyle.postScriptName)) sourceHanFrames.push(priceRecord);
    }

    var rasters = [];
    for (var rasterIndex = 0; rasterIndex < documentRef.rasterItems.length; rasterIndex++) {
      var raster = documentRef.rasterItems[rasterIndex];
      rasters.push({
        index: rasterIndex,
        name: String(raster.name || ""),
        layerPath: layerPath(raster),
        visibleBounds: boundsObject(raster.visibleBounds),
        geometricBounds: boundsObject(raster.geometricBounds),
        width: round(raster.width),
        height: round(raster.height),
        embedded: Boolean(raster.embedded)
      });
    }

    var report = {
      status: "pass",
      inputAi: inputFile.fsName,
      document: {
        textFrameCount: documentRef.textFrames.length,
        rasterItemCount: documentRef.rasterItems.length,
        placedItemCount: documentRef.placedItems.length
      },
      relevantFields: relevant,
      logicalBounds: logicalBounds(documentRef, "__text_bounds_debug__", relevantKeys),
      sourceHanSansJPFrames: sourceHanFrames,
      rasterCandidates: rasters
    };

    outputFile.encoding = "UTF-8";
    if (!outputFile.open("w")) throw new Error("Cannot write report: " + outputFile.fsName);
    outputFile.write(stringify(report));
    outputFile.close();
    return "normal-03 v3 quality audit=pass fields=" + relevantKeys.length +
      " sourceHanFrames=" + sourceHanFrames.length + " rasters=" + rasters.length;
  } finally {
    try { if (documentRef) documentRef.close(SaveOptions.DONOTSAVECHANGES); } catch (_) {}
  }
}(arguments));
