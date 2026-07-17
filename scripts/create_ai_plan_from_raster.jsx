/* Create a PDF-compatible, single-raster Illustrator plan asset. */
(function (invocationArguments) {
  function parseJson(text) {
    var cleaned = String(text || "").replace(/^\uFEFF/, "");
    if (typeof JSON !== "undefined" && JSON.parse) return JSON.parse(cleaned);
    return eval("(" + cleaned + ")");
  }

  function readJson(file) {
    file.encoding = "UTF-8";
    if (!file.open("r")) throw new Error("Cannot open config: " + file.fsName);
    var value = parseJson(file.read());
    file.close();
    return value;
  }

  function resolvePath(pathText, baseFolder) {
    var raw = String(pathText || "");
    if (/^(\/|[A-Za-z]:[\\\/])/.test(raw)) return raw;
    return baseFolder.fsName + "/" + raw.replace(/^\.\//, "");
  }

  var configFile = new File(String(invocationArguments[0] || ""));
  if (!configFile.exists) throw new Error("Config not found: " + configFile.fsName);
  var config = readJson(configFile);
  var inputFile = new File(resolvePath(config.inputImage, configFile.parent));
  var outputFile = new File(resolvePath(config.outputAi, configFile.parent));
  var widthPt = Number(config.widthPt || 0);
  var heightPt = Number(config.heightPt || 0);
  if (!inputFile.exists) throw new Error("Input image not found: " + inputFile.fsName);
  if (!(widthPt > 0 && heightPt > 0)) throw new Error("widthPt and heightPt must be positive");
  if (!outputFile.parent.exists) outputFile.parent.create();

  var doc = null;
  try {
    doc = app.documents.add(DocumentColorSpace.CMYK, widthPt, heightPt);
    var rect = doc.artboards[0].artboardRect;
    var placed = doc.placedItems.add();
    placed.file = inputFile;
    $.sleep(100);
    app.redraw();
    placed.width = Math.abs(Number(rect[2]) - Number(rect[0]));
    placed.height = Math.abs(Number(rect[1]) - Number(rect[3]));
    placed.position = [Number(rect[0]), Number(rect[1])];
    placed.embed();
    if (outputFile.exists) outputFile.remove();
    var options = new IllustratorSaveOptions();
    options.pdfCompatible = true;
    options.compressed = true;
    doc.saveAs(outputFile, options);
    return "created raster plan output=" + outputFile.fsName;
  } finally {
    try { if (doc) doc.close(SaveOptions.DONOTSAVECHANGES); } catch (_) {}
  }
})(typeof arguments !== "undefined" ? arguments : []);
