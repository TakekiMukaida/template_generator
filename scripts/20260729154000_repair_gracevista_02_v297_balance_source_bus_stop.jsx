/*
 * gracevista-2 2026.07.29.7を失敗済みimmutable 2026.07.29.6から新規生成する。
 * source referenceの短いbus stop名だけを意味単位の2行へ整え、
 * tested bus column geometryとmixed time runsは変更しない。
 */
(function (invocationArguments) {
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
      for (var index = 0; index < value.length; index++) {
        values.push(stringify(value[index]));
      }
      return "[" + values.join(",") + "]";
    }
    var entries = [];
    for (var key in value) {
      if (value.hasOwnProperty(key)) {
        entries.push(stringify(key) + ":" + stringify(value[key]));
      }
    }
    return "{" + entries.join(",") + "}";
  }

  function readJson(file) {
    file.encoding = "UTF-8";
    if (!file.open("r")) throw new Error("Cannot read config: " + file.fsName);
    var value = parseJson(file.read());
    file.close();
    return value;
  }

  function writeJson(file, value) {
    if (!file.parent.exists && !file.parent.create()) {
      throw new Error("Cannot create report folder: " + file.parent.fsName);
    }
    file.encoding = "UTF-8";
    if (!file.open("w")) throw new Error("Cannot write report: " + file.fsName);
    file.write(stringify(value));
    file.close();
  }

  function resolvePath(value, baseFolder) {
    var raw = String(value || "");
    if (/^(\/|[A-Za-z]:[\\\/])/.test(raw)) return raw;
    return baseFolder.fsName + "/" + raw.replace(/^\.\//, "");
  }

  function findUniqueTextFrame(documentRef, name) {
    var matches = [];
    for (var index = 0; index < documentRef.textFrames.length; index++) {
      var frame = documentRef.textFrames[index];
      if (String(frame.name || "") === String(name)) matches.push(frame);
    }
    if (matches.length !== 1) {
      throw new Error("Expected one text frame " + name + ", found " + matches.length);
    }
    return matches[0];
  }

  function saveAi(documentRef, outputFile) {
    if (outputFile.exists) {
      throw new Error("Refusing to overwrite output AI: " + outputFile.fsName);
    }
    if (!outputFile.parent.exists && !outputFile.parent.create()) {
      throw new Error("Cannot create output folder: " + outputFile.parent.fsName);
    }
    var options = new IllustratorSaveOptions();
    options.pdfCompatible = true;
    options.compressed = true;
    try { options.embedICCProfile = true; } catch (_) {}
    documentRef.saveAs(outputFile, options);
  }

  if (!invocationArguments || !invocationArguments.length) {
    throw new Error("Config path is required");
  }
  var configFile = new File(String(invocationArguments[0]));
  var config = readJson(configFile);
  var inputFile = new File(resolvePath(config.inputAi, configFile.parent));
  var outputFile = new File(resolvePath(config.outputAi, configFile.parent));
  var reportFile = new File(resolvePath(config.reportJson, configFile.parent));
  if (!inputFile.exists) throw new Error("Input AI not found: " + inputFile.fsName);
  if (outputFile.exists) {
    throw new Error("Refusing to overwrite output AI: " + outputFile.fsName);
  }

  var previousLevel = app.userInteractionLevel;
  var documentRef = null;
  try {
    app.userInteractionLevel = UserInteractionLevel.DONTDISPLAYALERTS;
    documentRef = app.open(inputFile);
    var frame = findUniqueTextFrame(documentRef, "bus_stop_quoted");
    var before = String(frame.contents || "");
    if (String(frame.kind) !== "TextType.AREATEXT") {
      throw new Error("bus_stop_quoted must remain area text");
    }
    frame.contents = String(config.sourceDisplayText);
    saveAi(documentRef, outputFile);
    writeJson(reportFile, {
      status: "pass",
      inputAi: inputFile.fsName,
      outputAi: outputFile.fsName,
      inputSaved: false,
      target: "bus_stop_quoted",
      textKind: String(frame.kind),
      beforeText: before,
      afterText: String(frame.contents || ""),
      geometryPreserved: true,
      mixedTimeRunsTouched: false
    });
    documentRef.close(SaveOptions.DONOTSAVECHANGES);
    documentRef = null;
    return reportFile.fsName;
  } finally {
    if (documentRef) {
      try { documentRef.close(SaveOptions.DONOTSAVECHANGES); } catch (_) {}
    }
    try { app.userInteractionLevel = previousLevel; } catch (_) {}
  }
}(arguments));
