/* 固定RasterItemをSymbolItem化し、写真差し替え探索から分離する。 */
(function (invocationArguments) {
  if (typeof DialogModes === "undefined") { var DialogModes = { NO: 3 }; }

  function parseJson(text) {
    var cleaned = String(text || "").replace(/^\uFEFF/, "");
    if (typeof JSON !== "undefined" && JSON.parse) return JSON.parse(cleaned);
    return eval("(" + cleaned + ")");
  }

  function stringify(value) {
    if (typeof JSON !== "undefined" && JSON.stringify) return JSON.stringify(value, null, 2);
    if (value === null) return "null";
    if (typeof value === "string") return '"' + value.replace(/\\/g, "\\\\").replace(/"/g, '\\"') + '"';
    if (typeof value === "number" || typeof value === "boolean") return String(value);
    if (value instanceof Array) {
      var entries = [];
      for (var index = 0; index < value.length; index++) entries.push(stringify(value[index]));
      return "[" + entries.join(",") + "]";
    }
    var parts = [];
    for (var key in value) if (value.hasOwnProperty(key)) parts.push(stringify(key) + ":" + stringify(value[key]));
    return "{" + parts.join(",") + "}";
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

  function boundsRecord(item) {
    var bounds = item.visibleBounds;
    return {
      left: Number(bounds[0]),
      top: Number(bounds[1]),
      right: Number(bounds[2]),
      bottom: Number(bounds[3])
    };
  }

  if (!invocationArguments || !invocationArguments.length) throw new Error("Config path is required");
  var configFile = new File(String(invocationArguments[0]));
  var config = readJson(configFile);
  var inputFile = new File(resolvePath(config.inputAi, configFile.parent));
  var outputFile = new File(resolvePath(config.outputAi, configFile.parent));
  var reportFile = new File(resolvePath(config.reportJson, configFile.parent));
  if (!inputFile.exists) throw new Error("Input AI not found: " + inputFile.fsName);
  if (outputFile.exists) throw new Error("Refusing to overwrite output AI: " + outputFile.fsName);
  ensureParent(outputFile);
  ensureParent(reportFile);

  var previousLevel = app.userInteractionLevel;
  var previousDialogs = app.displayDialogs;
  var documentRef = null;
  var report = {
    status: "fail",
    inputAi: inputFile.fsName,
    outputAi: outputFile.fsName,
    sourceName: String(config.sourceName),
    rasterCountBefore: 0,
    rasterCountAfter: 0,
    symbolItemCountAfter: 0,
    sourceBounds: null,
    symbolBounds: null
  };
  try {
    app.userInteractionLevel = UserInteractionLevel.DONTDISPLAYALERTS;
    app.displayDialogs = DialogModes.NO;
    documentRef = app.open(inputFile);

    var matches = [];
    for (var index = 0; index < documentRef.rasterItems.length; index++) {
      var raster = documentRef.rasterItems[index];
      if (String(raster.name || "") === String(config.sourceName)) matches.push(raster);
    }
    report.rasterCountBefore = Number(documentRef.rasterItems.length);
    if (matches.length !== 1) {
      throw new Error("Expected one fixed RasterItem " + config.sourceName + ", found " + matches.length);
    }

    var source = matches[0];
    source.locked = false;
    source.hidden = false;
    var parent = source.parent;
    var sourcePosition = [Number(source.position[0]), Number(source.position[1])];
    var sourceWidth = Number(source.width);
    var sourceHeight = Number(source.height);
    report.sourceBounds = boundsRecord(source);

    var symbolDefinition = documentRef.symbols.add(source);
    symbolDefinition.name = String(config.symbolDefinitionName);
    var instance = documentRef.symbolItems.add(symbolDefinition);
    instance.name = String(config.sourceName);
    instance.position = sourcePosition;
    instance.width = sourceWidth;
    instance.height = sourceHeight;
    try { instance.move(parent, ElementPlacement.PLACEATBEGINNING); } catch (_) {}
    source.remove();
    report.symbolBounds = boundsRecord(instance);
    report.rasterCountAfter = Number(documentRef.rasterItems.length);
    report.symbolItemCountAfter = Number(documentRef.symbolItems.length);

    if (report.rasterCountAfter !== report.rasterCountBefore - 1) {
      throw new Error(
        "RasterItem count did not decrease by one: before=" +
        report.rasterCountBefore + " after=" + report.rasterCountAfter
      );
    }

    var saveOptions = new IllustratorSaveOptions();
    saveOptions.pdfCompatible = true;
    saveOptions.compressed = true;
    documentRef.saveAs(outputFile, saveOptions);
    report.status = "pass";

    reportFile.encoding = "UTF-8";
    if (!reportFile.open("w")) throw new Error("Cannot write report: " + reportFile.fsName);
    reportFile.write(stringify(report));
    reportFile.close();

    documentRef.close(SaveOptions.DONOTSAVECHANGES);
    documentRef = null;
    return "normal-03 fixed raster symbol wrap=pass output=" + outputFile.fsName;
  } finally {
    if (documentRef) {
      try { documentRef.close(SaveOptions.DONOTSAVECHANGES); } catch (_) {}
    }
    app.userInteractionLevel = previousLevel;
    app.displayDialogs = previousDialogs;
  }
}(arguments));
