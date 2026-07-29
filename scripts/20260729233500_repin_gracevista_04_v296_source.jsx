/*
 * failed immutable v295を新runtime pin向けv296としてsave-onceする。
 * AI contentは変更せず、別pathへ保存・close・reopen検証する。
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
      for (var index = 0; index < value.length; index++) {
        items.push(stringify(value[index]));
      }
      return "[" + items.join(",") + "]";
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
    if (!file.open("r")) throw new Error("Cannot read config");
    var value = parseJson(file.read());
    file.close();
    return value;
  }
  function writeJson(file, value) {
    if (!file.parent.exists && !file.parent.create()) {
      throw new Error("Cannot create report folder");
    }
    file.encoding = "UTF-8";
    if (!file.open("w")) throw new Error("Cannot write report");
    file.write(stringify(value));
    file.close();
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

  if (!invocationArguments || !invocationArguments.length) {
    throw new Error("Config required");
  }
  var config = readJson(new File(String(invocationArguments[0])));
  var inputFile = new File(String(config.inputAi));
  var outputFile = new File(String(config.outputAi));
  var reportFile = new File(String(config.reportJson));
  var documentRef = null;
  var reopenedDocument = null;
  var previousLevel = app.userInteractionLevel;
  try {
    app.userInteractionLevel = UserInteractionLevel.DONTDISPLAYALERTS;
    documentRef = app.open(inputFile);
    var before = {
      artboardCount: documentRef.artboards.length,
      textFrameCount: documentRef.textFrames.length,
      widthPt: Number(documentRef.width),
      heightPt: Number(documentRef.height)
    };
    saveAi(documentRef, outputFile);
    documentRef.close(SaveOptions.DONOTSAVECHANGES);
    documentRef = null;
    $.sleep(1500);
    reopenedDocument = app.open(outputFile);
    var after = {
      artboardCount: reopenedDocument.artboards.length,
      textFrameCount: reopenedDocument.textFrames.length,
      widthPt: Number(reopenedDocument.width),
      heightPt: Number(reopenedDocument.height)
    };
    writeJson(reportFile, {
      schemaVersion: 1,
      status: stringify(before) === stringify(after) ? "pass" : "fail",
      inputAi: inputFile.fsName,
      outputAi: outputFile.fsName,
      inputSaved: false,
      aiContentChangedIntentionally: false,
      saveCount: 1,
      reopened: true,
      before: before,
      afterReopen: after
    });
    reopenedDocument.close(SaveOptions.DONOTSAVECHANGES);
    reopenedDocument = null;
    return reportFile.fsName;
  } finally {
    if (documentRef) {
      try { documentRef.close(SaveOptions.DONOTSAVECHANGES); } catch (_) {}
    }
    if (reopenedDocument) {
      try { reopenedDocument.close(SaveOptions.DONOTSAVECHANGES); } catch (_) {}
    }
    try { app.userInteractionLevel = previousLevel; } catch (_) {}
  }
}(arguments));
