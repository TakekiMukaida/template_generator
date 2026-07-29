/*
 * split済みname/distance frameだけをsourceの実効glyph scaleへ合わせる。
 * line pitch/position/bounds/debug layer stateは変更しない。
 */
(function (invocationArguments) {
  function parseJson(text) {
    var cleaned = String(text || "").replace(/^\uFEFF/, "");
    if (typeof JSON !== "undefined" && JSON.parse) return JSON.parse(cleaned);
    return eval("(" + cleaned + ")");
  }
  function escapeJson(text) {
    return String(text).replace(/\\/g, "\\\\").replace(/"/g, '\\"')
      .replace(/\r/g, "\\r").replace(/\n/g, "\\n").replace(/\t/g, "\\t");
  }
  function stringify(value) {
    if (value === null || value === undefined) return "null";
    if (typeof value === "string") return '"' + escapeJson(value) + '"';
    if (typeof value === "number") return isFinite(value) ? String(value) : "null";
    if (typeof value === "boolean") return value ? "true" : "false";
    if (value instanceof Array) {
      var items = [];
      for (var index = 0; index < value.length; index++) items.push(stringify(value[index]));
      return "[" + items.join(",") + "]";
    }
    var entries = [];
    for (var key in value) {
      if (value.hasOwnProperty(key)) entries.push(stringify(key) + ":" + stringify(value[key]));
    }
    return "{" + entries.join(",") + "}";
  }
  function readJson(file) {
    file.encoding = "UTF-8";
    if (!file.open("r")) throw new Error("Cannot read config");
    var value = parseJson(file.read());
    file.close();
    return value;
  }
  function writeJson(file, value) {
    if (!file.parent.exists && !file.parent.create()) throw new Error("Cannot create report folder");
    file.encoding = "UTF-8";
    if (!file.open("w")) throw new Error("Cannot write report");
    file.write(stringify(value));
    file.close();
  }
  function layerPath(item) {
    var names = [];
    var current = item.parent;
    while (current && current.typename !== "Document") {
      if (current.typename === "Layer") names.unshift(String(current.name || ""));
      current = current.parent;
    }
    return names.join("/");
  }
  function frameByName(documentRef, name) {
    var found = null;
    var count = 0;
    for (var index = 0; index < documentRef.textFrames.length; index++) {
      var frame = documentRef.textFrames[index];
      if (String(frame.name || "") === name && layerPath(frame) === "テキスト") {
        found = frame;
        count++;
      }
    }
    if (count !== 1) throw new Error("Expected one TextFrame " + name + ", found " + count);
    return found;
  }
  function frameRecord(frame) {
    return {
      name: String(frame.name || ""),
      position: [Number(frame.position[0]), Number(frame.position[1])],
      size: Number(frame.textRange.characterAttributes.size),
      leading: Number(frame.textRange.characterAttributes.leading),
      contents: String(frame.contents || "")
    };
  }
  function saveAi(documentRef, outputFile) {
    if (outputFile.exists) throw new Error("Refusing to overwrite output AI");
    if (!outputFile.parent.exists && !outputFile.parent.create()) {
      throw new Error("Cannot create output folder");
    }
    var options = new IllustratorSaveOptions();
    options.pdfCompatible = true;
    options.compressed = true;
    try { options.embedICCProfile = true; } catch (_) {}
    documentRef.saveAs(outputFile, options);
  }

  if (!invocationArguments || !invocationArguments.length) throw new Error("Config required");
  var configFile = new File(String(invocationArguments[0]));
  var config = readJson(configFile);
  var inputFile = new File(String(config.inputAi));
  var outputFile = new File(String(config.outputAi));
  var reportFile = new File(String(config.reportJson));
  var glyphSize = Number(config.glyphSizePt);
  var documentRef = null;
  var reopenedDocument = null;
  var previousInteractionLevel = app.userInteractionLevel;
  var step = "open-input";
  try {
    app.userInteractionLevel = UserInteractionLevel.DONTDISPLAYALERTS;
    documentRef = app.open(inputFile);
    step = "resolve-frames";
    var nameFrame = frameByName(documentRef, "life_information_name");
    var distanceFrame = frameByName(documentRef, "life_information_distance");
    var before = {name: frameRecord(nameFrame), distance: frameRecord(distanceFrame)};
    step = "set-name-size";
    nameFrame.textRange.characterAttributes.size = glyphSize;
    step = "set-distance-size";
    distanceFrame.textRange.characterAttributes.size = glyphSize;
    step = "save-output";
    saveAi(documentRef, outputFile);
    step = "close-output";
    documentRef.close(SaveOptions.DONOTSAVECHANGES);
    documentRef = null;
    $.sleep(2000);
    step = "reopen-output";
    reopenedDocument = app.open(outputFile);
    step = "verify-reopen";
    var reopenedName = frameByName(reopenedDocument, "life_information_name");
    var reopenedDistance = frameByName(reopenedDocument, "life_information_distance");
    writeJson(reportFile, {
      schemaVersion: 1,
      status: "pass",
      inputAi: inputFile.fsName,
      outputAi: outputFile.fsName,
      inputSaved: false,
      saveCount: 1,
      reopened: true,
      glyphSizePt: glyphSize,
      before: before,
      afterReopen: {
        name: frameRecord(reopenedName),
        distance: frameRecord(reopenedDistance)
      }
    });
    reopenedDocument.close(SaveOptions.DONOTSAVECHANGES);
    reopenedDocument = null;
    return reportFile.fsName;
  } catch (error) {
    try {
      writeJson(reportFile, {
        schemaVersion: 1,
        status: "fail",
        step: step,
        message: String(error),
        line: error && error.line ? Number(error.line) : null,
        outputExists: outputFile.exists
      });
    } catch (_) {}
    throw error;
  } finally {
    if (documentRef) {
      try { documentRef.close(SaveOptions.DONOTSAVECHANGES); } catch (_) {}
    }
    if (reopenedDocument) {
      try { reopenedDocument.close(SaveOptions.DONOTSAVECHANGES); } catch (_) {}
    }
    try { app.userInteractionLevel = previousInteractionLevel; } catch (_) {}
  }
}(arguments));
