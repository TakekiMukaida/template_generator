/* Trim a PDF-compatible Illustrator plan asset to its visible artwork. */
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
  var inputFile = new File(resolvePath(config.inputAi, configFile.parent));
  var outputFile = new File(resolvePath(config.outputAi, configFile.parent));
  var margin = Number(config.marginPt || 2);
  if (!inputFile.exists) throw new Error("Input AI not found: " + inputFile.fsName);
  if (!outputFile.parent.exists) outputFile.parent.create();

  var doc = null;
  try {
    app.open(inputFile);
    doc = app.activeDocument;
    var left = Number.MAX_VALUE;
    var top = -Number.MAX_VALUE;
    var right = -Number.MAX_VALUE;
    var bottom = Number.MAX_VALUE;
    var count = 0;
    for (var index = 0; index < doc.pageItems.length; index++) {
      var item = doc.pageItems[index];
      try {
        if (item.hidden || item.guides) continue;
      } catch (_) {}
      var bounds;
      try { bounds = item.visibleBounds; } catch (_) { continue; }
      var width = Math.abs(Number(bounds[2]) - Number(bounds[0]));
      var height = Math.abs(Number(bounds[1]) - Number(bounds[3]));
      if (!(width > 0.01 && height > 0.01)) continue;
      left = Math.min(left, Number(bounds[0]));
      top = Math.max(top, Number(bounds[1]));
      right = Math.max(right, Number(bounds[2]));
      bottom = Math.min(bottom, Number(bounds[3]));
      count++;
    }
    if (!count) throw new Error("No visible artwork found in plan asset");
    doc.artboards[0].artboardRect = [
      left - margin,
      top + margin,
      right + margin,
      bottom - margin
    ];
    if (outputFile.exists) outputFile.remove();
    var options = new IllustratorSaveOptions();
    options.pdfCompatible = true;
    options.compressed = true;
    doc.saveAs(outputFile, options);
    return "normalized items=" + count + " output=" + outputFile.fsName;
  } finally {
    try { if (doc) doc.close(SaveOptions.DONOTSAVECHANGES); } catch (_) {}
  }
})(typeof arguments !== "undefined" ? arguments : []);
