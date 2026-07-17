/*
 * Read-only export/audit of the true normal-03 source artwork.
 *
 * The input document is never saved. PDF/PNG and audit JSON are written only
 * to the isolated QA directory named by the configuration argument.
 */
(function (invocationArguments) {
  function parseJson(text) {
    var cleaned = String(text || "").replace(/^\uFEFF/, "");
    if (typeof JSON !== "undefined" && JSON.parse) return JSON.parse(cleaned);
    return eval("(" + cleaned + ")");
  }

  function stringify(value) {
    if (typeof JSON !== "undefined" && JSON.stringify) return JSON.stringify(value, null, 2);
    return legacyStringify(value);
  }

  function legacyStringify(value) {
    if (value === null) return "null";
    var type = typeof value;
    if (type === "string") {
      return '"' + value.replace(/\\/g, "\\\\").replace(/"/g, '\\"').replace(/\r/g, "\\r").replace(/\n/g, "\\n") + '"';
    }
    if (type === "number" || type === "boolean") return String(value);
    if (value instanceof Array) {
      var values = [];
      for (var index = 0; index < value.length; index++) values.push(legacyStringify(value[index]));
      return "[" + values.join(",") + "]";
    }
    var pairs = [];
    for (var key in value) if (value.hasOwnProperty(key)) pairs.push(legacyStringify(String(key)) + ":" + legacyStringify(value[key]));
    return "{" + pairs.join(",") + "}";
  }

  function readJson(file) {
    file.encoding = "UTF-8";
    if (!file.open("r")) throw new Error("Cannot open config: " + file.fsName);
    var value = parseJson(file.read());
    file.close();
    return value;
  }

  function writeJson(file, value) {
    if (!file.parent.exists && !file.parent.create()) throw new Error("Cannot create output dir: " + file.parent.fsName);
    file.encoding = "UTF-8";
    if (!file.open("w")) throw new Error("Cannot write audit: " + file.fsName);
    file.write(stringify(value) + "\n");
    file.close();
  }

  function boundsObject(bounds) {
    return {
      left: Number(bounds[0]), top: Number(bounds[1]), right: Number(bounds[2]), bottom: Number(bounds[3]),
      width: Number(bounds[2]) - Number(bounds[0]), height: Number(bounds[1]) - Number(bounds[3])
    };
  }

  function layerPath(item) {
    var names = [];
    var cursor = item;
    while (cursor && cursor.parent) {
      cursor = cursor.parent;
      if (cursor.typename === "Layer") names.unshift(String(cursor.name || ""));
      if (cursor.typename === "Document") break;
    }
    return names.join("/");
  }

  function itemSummary(item) {
    return {
      name: String(item.name || ""),
      layerPath: layerPath(item),
      visibleBounds: boundsObject(item.visibleBounds),
      geometricBounds: boundsObject(item.geometricBounds)
    };
  }

  function characterStyles(frame) {
    var output = [];
    for (var characterIndex = 0; characterIndex < frame.characters.length; characterIndex++) {
      var attributes = frame.characters[characterIndex].characterAttributes;
      var fontName = "";
      try { fontName = String(attributes.textFont.name || ""); } catch (_) {}
      output.push({
        index: characterIndex,
        character: String(frame.characters[characterIndex].contents || ""),
        postScriptName: fontName,
        size: Number(attributes.size || 0),
        tracking: Number(attributes.tracking || 0),
        horizontalScale: Number(attributes.horizontalScale || 0),
        verticalScale: Number(attributes.verticalScale || 0),
        baselineShift: Number(attributes.baselineShift || 0)
      });
    }
    return output;
  }

  if (!invocationArguments || !invocationArguments.length) throw new Error("Config path is required");
  var configFile = new File(String(invocationArguments[0]));
  var config = readJson(configFile);
  var inputFile = new File(String(config.inputAi));
  var pdfFile = new File(String(config.outputPdf));
  var pngFile = new File(String(config.outputPngRaw));
  var auditFile = new File(String(config.outputAudit));
  if (!inputFile.exists) throw new Error("Input AI not found: " + inputFile.fsName);
  if (!pdfFile.parent.exists && !pdfFile.parent.create()) throw new Error("Cannot create PDF output directory");
  if (!pngFile.parent.exists && !pngFile.parent.create()) throw new Error("Cannot create PNG output directory");

  var documentRef = null;
  var previousLevel = app.userInteractionLevel;
  var result = {status: "fail", inputAi: inputFile.fsName, originalSaved: false};
  try {
    app.userInteractionLevel = UserInteractionLevel.DONTDISPLAYALERTS;
    documentRef = app.open(inputFile);
    var artboards = [];
    for (var artboardIndex = 0; artboardIndex < documentRef.artboards.length; artboardIndex++) {
      var artboard = documentRef.artboards[artboardIndex];
      artboards.push({index: artboardIndex, name: String(artboard.name || ""), rect: boundsObject(artboard.artboardRect)});
    }
    var textFrames = [];
    for (var textIndex = 0; textIndex < documentRef.textFrames.length; textIndex++) {
      var textFrame = documentRef.textFrames[textIndex];
      textFrames.push({
        name: String(textFrame.name || ""),
        contents: String(textFrame.contents || ""),
        layerPath: layerPath(textFrame),
        visibleBounds: boundsObject(textFrame.visibleBounds),
        geometricBounds: boundsObject(textFrame.geometricBounds),
        characterStyles: characterStyles(textFrame)
      });
    }
    var rasters = [];
    for (var rasterIndex = 0; rasterIndex < documentRef.rasterItems.length; rasterIndex++) rasters.push(itemSummary(documentRef.rasterItems[rasterIndex]));
    var placed = [];
    for (var placedIndex = 0; placedIndex < documentRef.placedItems.length; placedIndex++) placed.push(itemSummary(documentRef.placedItems[placedIndex]));

    var pdfOptions = new PDFSaveOptions();
    pdfOptions.compatibility = PDFCompatibility.ACROBAT5;
    pdfOptions.preserveEditability = false;
    documentRef.saveAs(pdfFile, pdfOptions);

    var pngOptions = new ExportOptionsPNG24();
    pngOptions.antiAliasing = true;
    pngOptions.artBoardClipping = true;
    pngOptions.transparency = false;
    pngOptions.horizontalScale = 200;
    pngOptions.verticalScale = 200;
    documentRef.exportFile(pngFile, ExportType.PNG24, pngOptions);

    result = {
      schemaVersion: 1,
      status: "pass",
      inputAi: inputFile.fsName,
      originalSaved: false,
      exports: {pdf: pdfFile.fsName, pngRaw: pngFile.fsName, rasterDpi: 144, requestedColorSpace: "sRGB"},
      document: {
        colorSpace: String(documentRef.documentColorSpace),
        artboards: artboards,
        textFrameCount: textFrames.length,
        textFrames: textFrames,
        rasterItems: rasters,
        placedItems: placed
      }
    };
  } catch (error) {
    result.error = String(error);
    throw error;
  } finally {
    try { if (documentRef) documentRef.close(SaveOptions.DONOTSAVECHANGES); } catch (_) {}
    try { app.userInteractionLevel = previousLevel; } catch (_) {}
    writeJson(auditFile, result);
  }
  return auditFile.fsName;
}(arguments));
