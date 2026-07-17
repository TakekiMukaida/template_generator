/* Export an Illustrator source as the reference PDF used by visual QA. */
(function (scriptArguments) {
  function readJson(file) {
    file.encoding = "UTF-8";
    if (!file.open("r")) throw new Error("Cannot open config: " + file.fsName);
    var source = file.read().replace(/^\uFEFF/, "");
    file.close();
    if (typeof JSON !== "undefined" && JSON.parse) return JSON.parse(source);
    return eval("(" + source + ")");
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

  if (!scriptArguments || !scriptArguments.length) throw new Error("Config path is required");
  var configFile = new File(scriptArguments[0]);
  var config = readJson(configFile);
  var inputFile = new File(resolvePath(config.inputAi, configFile.parent));
  var outputFile = new File(resolvePath(config.outputPdf, configFile.parent));
  if (!inputFile.exists) throw new Error("Input AI not found: " + inputFile.fsName);
  ensureParent(outputFile);

  var previousLevel = app.userInteractionLevel;
  app.userInteractionLevel = UserInteractionLevel.DONTDISPLAYALERTS;
  var documentRef = null;
  try {
    documentRef = app.open(inputFile);
    var options = new PDFSaveOptions();
    options.compatibility = PDFCompatibility.ACROBAT8;
    options.generateThumbnails = true;
    options.embedICCProfile = true;
    options.preserveEditability = true;
    options.viewAfterSaving = false;
    options.saveMultipleArtboards = false;
    documentRef.saveAs(outputFile, options);
    return "exported " + outputFile.fsName;
  } finally {
    if (documentRef) documentRef.close(SaveOptions.DONOTSAVECHANGES);
    app.userInteractionLevel = previousLevel;
  }
}(arguments));
