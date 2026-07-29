/*
 * gracevista-2 2026.07.29.5を失敗済みimmutable 2026.07.29.4から新規生成する。
 * 入力AIは保存せず、Gate3で検証済みのbus左右カラム3 frameと
 * 対応するexact-name logical boundsだけを移植する。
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

  function findUniquePathItem(documentRef, name, expectedLayerPath) {
    var matches = [];
    for (var index = 0; index < documentRef.pathItems.length; index++) {
      var item = documentRef.pathItems[index];
      if (
        String(item.name || "") === String(name) &&
        layerPath(item) === expectedLayerPath
      ) matches.push(item);
    }
    if (matches.length !== 1) {
      throw new Error(
        "Expected one path item " + expectedLayerPath + "/" + name +
        ", found " + matches.length
      );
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

  function setRectBounds(pathItem, targetBounds) {
    var states = unlockLayerHierarchy(pathItem);
    try { pathItem.locked = false; } catch (_) {}
    try { pathItem.hidden = false; } catch (_) {}
    if (pathItem.pathPoints.length !== 4) {
      throw new Error(
        "Logical bounds must be a four-point path: " + String(pathItem.name || "")
      );
    }
    pathItem.setEntirePath([
      [Number(targetBounds.left), Number(targetBounds.top)],
      [Number(targetBounds.right), Number(targetBounds.top)],
      [Number(targetBounds.right), Number(targetBounds.bottom)],
      [Number(targetBounds.left), Number(targetBounds.bottom)]
    ]);
    pathItem.closed = true;
    var actual = boundsRecord(pathItem.geometricBounds);
    if (
      Math.abs(actual.left - Number(targetBounds.left)) > 0.01 ||
      Math.abs(actual.top - Number(targetBounds.top)) > 0.01 ||
      Math.abs(actual.right - Number(targetBounds.right)) > 0.01 ||
      Math.abs(actual.bottom - Number(targetBounds.bottom)) > 0.01
    ) {
      throw new Error("Logical bounds update failed: " + String(pathItem.name || ""));
    }
    restoreLayerHierarchy(states);
    return actual;
  }

  function replaceFromReference(sourceDocument, referenceDocument, spec) {
    var sourceFrame = findUniqueTextFrame(sourceDocument, spec.name);
    var referenceFrame = findUniqueTextFrame(referenceDocument, spec.name);
    var sourceContents = String(sourceFrame.contents || "");
    var sourceNote = String(sourceFrame.note || "");
    var targetLayer = sourceFrame.parent;
    var targetLayerStates = unlockLayerHierarchy(targetLayer);
    try { sourceFrame.locked = false; } catch (_) {}
    try { sourceFrame.hidden = false; } catch (_) {}
    var before = {
      layerPath: layerPath(sourceFrame),
      textKind: String(sourceFrame.kind),
      contents: sourceContents,
      bounds: boundsRecord(sourceFrame.geometricBounds)
    };
    sourceFrame.remove();
    var replacement = referenceFrame.duplicate(
      targetLayer,
      ElementPlacement.PLACEATBEGINNING
    );
    replacement.name = spec.name;
    replacement.contents = sourceContents;
    replacement.note = sourceNote;
    if (spec.fontSize) {
      replacement.textRange.characterAttributes.size = Number(spec.fontSize);
    }
    restoreLayerHierarchy(targetLayerStates);
    return {
      name: spec.name,
      before: before,
      reference: {
        layerPath: layerPath(referenceFrame),
        textKind: String(referenceFrame.kind),
        contents: String(referenceFrame.contents || ""),
        bounds: boundsRecord(referenceFrame.geometricBounds)
      },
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
    for (var index = 0; index < config.targets.length; index++) {
      replacements.push(
        replaceFromReference(
          sourceDocument,
          referenceDocument,
          config.targets[index]
        )
      );
    }
    var logicalBounds = [];
    for (index = 0; index < config.targets.length; index++) {
      var spec = config.targets[index];
      logicalBounds.push({
        name: spec.name,
        bounds: setRectBounds(
          findUniquePathItem(
            sourceDocument,
            spec.name,
            "__text_bounds_debug__"
          ),
          spec.bounds
        )
      });
    }
    saveAi(sourceDocument, outputFile);
    writeJson(reportFile, {
      status: "pass",
      inputAi: inputFile.fsName,
      referenceAi: referenceFile.fsName,
      outputAi: outputFile.fsName,
      inputSaved: false,
      referenceSaved: false,
      operation: "replace exact-named bus frames and logical bounds with tested columns",
      replacements: replacements,
      logicalBounds: logicalBounds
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
