/*
 * gracevista-2 2026.07.29.6を失敗済みimmutable 2026.07.29.5から新規生成する。
 * Gate3検証済みreferenceのbus 3 frameを再移植し、同一文字列の時間frameは
 * contentsを再代入しないことで混在text runsを保持する。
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

  function roundNumber(value) {
    var number = Number(value);
    return isFinite(number) ? Math.round(number * 1000) / 1000 : null;
  }

  function boundsRecord(bounds) {
    return {
      left: roundNumber(bounds[0]),
      top: roundNumber(bounds[1]),
      right: roundNumber(bounds[2]),
      bottom: roundNumber(bounds[3]),
      width: roundNumber(Number(bounds[2]) - Number(bounds[0])),
      height: roundNumber(Number(bounds[1]) - Number(bounds[3]))
    };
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

  function unlockLayerHierarchy(item) {
    var states = [];
    var current = item.typename === "Layer" ? item : item.parent;
    while (current && current.typename !== "Document") {
      if (current.typename === "Layer") {
        states.push({
          layer: current,
          locked: current.locked === true,
          visible: current.visible === true
        });
      }
      current = current.parent;
    }
    for (var index = states.length - 1; index >= 0; index--) {
      states[index].layer.locked = false;
      states[index].layer.visible = true;
    }
    return states;
  }

  function restoreLayerHierarchy(states) {
    for (var index = 0; index < states.length; index++) {
      states[index].layer.locked = states[index].locked;
      states[index].layer.visible = states[index].visible;
    }
  }

  function replaceFromReference(sourceDocument, referenceDocument, name) {
    var sourceFrame = findUniqueTextFrame(sourceDocument, name);
    var referenceFrame = findUniqueTextFrame(referenceDocument, name);
    var sourceContents = String(sourceFrame.contents || "");
    var referenceContents = String(referenceFrame.contents || "");
    var sourceNote = String(sourceFrame.note || "");
    var targetLayer = sourceFrame.parent;
    var targetLayerStates = unlockLayerHierarchy(targetLayer);
    var before = {
      layerPath: layerPath(sourceFrame),
      textKind: String(sourceFrame.kind),
      contents: sourceContents,
      bounds: boundsRecord(sourceFrame.geometricBounds)
    };
    try { sourceFrame.locked = false; } catch (_) {}
    try { sourceFrame.hidden = false; } catch (_) {}
    sourceFrame.remove();
    var replacement = referenceFrame.duplicate(
      targetLayer,
      ElementPlacement.PLACEATBEGINNING
    );
    replacement.name = name;
    var contentsReassigned = sourceContents !== referenceContents;
    if (contentsReassigned) replacement.contents = sourceContents;
    replacement.note = sourceNote;
    restoreLayerHierarchy(targetLayerStates);
    return {
      name: name,
      before: before,
      reference: {
        layerPath: layerPath(referenceFrame),
        textKind: String(referenceFrame.kind),
        contents: referenceContents,
        bounds: boundsRecord(referenceFrame.geometricBounds)
      },
      contentsReassigned: contentsReassigned,
      after: {
        layerPath: layerPath(replacement),
        textKind: String(replacement.kind),
        contents: String(replacement.contents || ""),
        bounds: boundsRecord(replacement.geometricBounds)
      }
    };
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
  var referenceFile = new File(resolvePath(config.referenceAi, configFile.parent));
  var outputFile = new File(resolvePath(config.outputAi, configFile.parent));
  var reportFile = new File(resolvePath(config.reportJson, configFile.parent));
  if (!inputFile.exists) throw new Error("Input AI not found: " + inputFile.fsName);
  if (!referenceFile.exists) {
    throw new Error("Reference AI not found: " + referenceFile.fsName);
  }
  if (outputFile.exists) {
    throw new Error("Refusing to overwrite output AI: " + outputFile.fsName);
  }

  var previousLevel = app.userInteractionLevel;
  var sourceDocument = null;
  var referenceDocument = null;
  try {
    app.userInteractionLevel = UserInteractionLevel.DONTDISPLAYALERTS;
    sourceDocument = app.open(inputFile);
    referenceDocument = app.open(referenceFile);
    var replacements = [];
    for (var index = 0; index < config.targetNames.length; index++) {
      replacements.push(
        replaceFromReference(
          sourceDocument,
          referenceDocument,
          config.targetNames[index]
        )
      );
    }
    saveAi(sourceDocument, outputFile);
    writeJson(reportFile, {
      status: "pass",
      inputAi: inputFile.fsName,
      referenceAi: referenceFile.fsName,
      outputAi: outputFile.fsName,
      inputSaved: false,
      referenceSaved: false,
      operation: "restore tested bus frames while preserving identical mixed runs",
      replacements: replacements
    });
    referenceDocument.close(SaveOptions.DONOTSAVECHANGES);
    referenceDocument = null;
    sourceDocument.close(SaveOptions.DONOTSAVECHANGES);
    sourceDocument = null;
    return reportFile.fsName;
  } finally {
    if (referenceDocument) {
      try { referenceDocument.close(SaveOptions.DONOTSAVECHANGES); } catch (_) {}
    }
    if (sourceDocument) {
      try { sourceDocument.close(SaveOptions.DONOTSAVECHANGES); } catch (_) {}
    }
    try { app.userInteractionLevel = previousLevel; } catch (_) {}
  }
}(arguments));
