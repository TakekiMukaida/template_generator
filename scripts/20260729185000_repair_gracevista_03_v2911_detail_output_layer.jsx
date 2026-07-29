/*
 * gracevista-3 2026.07.29.11:
 * exact detail AREATEXTを新規native output layerへ移し、
 * pinned runtimeがreplacement area pathを作成できるようにする。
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
  function exactFrame(documentRef, name, expectedLayerPath) {
    var found = null;
    var count = 0;
    for (var index = 0; index < documentRef.textFrames.length; index++) {
      var frame = documentRef.textFrames[index];
      if (String(frame.name || "") === name && layerPath(frame) === expectedLayerPath) {
        found = frame;
        count++;
      }
    }
    if (count !== 1) {
      throw new Error(
        "Expected one TextFrame " + expectedLayerPath + "/" + name + ", found " + count
      );
    }
    return found;
  }
  function exactTopLayer(documentRef, name) {
    var found = null;
    var count = 0;
    for (var index = 0; index < documentRef.layers.length; index++) {
      if (String(documentRef.layers[index].name || "") === name) {
        found = documentRef.layers[index];
        count++;
      }
    }
    if (count !== 1) throw new Error("Expected one top-level layer " + name + ", found " + count);
    return found;
  }
  function frameRecord(frame) {
    return {
      name: String(frame.name || ""),
      layerPath: layerPath(frame),
      kind: String(frame.kind),
      contents: String(frame.contents || ""),
      position: [Number(frame.position[0]), Number(frame.position[1])],
      geometricBounds: [
        Number(frame.geometricBounds[0]),
        Number(frame.geometricBounds[1]),
        Number(frame.geometricBounds[2]),
        Number(frame.geometricBounds[3])
      ]
    };
  }
  function layerRecord(layer) {
    return {
      name: String(layer.name || ""),
      locked: Boolean(layer.locked),
      visible: Boolean(layer.visible),
      printable: Boolean(layer.printable),
      textFrameCount: Number(layer.textFrames.length),
      pathItemCount: Number(layer.pathItems.length)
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

  var configFile = new File(String(invocationArguments[0]));
  var config = readJson(configFile);
  var inputFile = new File(String(config.inputAi));
  var outputFile = new File(String(config.outputAi));
  var reportFile = new File(String(config.reportJson));
  var outputLayerName = String(config.outputLayerName);
  var documentRef = null;
  var reopenedDocument = null;
  var previousInteractionLevel = app.userInteractionLevel;
  var step = "open-input";
  try {
    app.userInteractionLevel = UserInteractionLevel.DONTDISPLAYALERTS;
    documentRef = app.open(inputFile);
    step = "preflight";
    var sourceFrame = exactFrame(documentRef, "detail", "テキスト");
    if (String(sourceFrame.kind) !== "TextType.AREATEXT") {
      throw new Error("detail must remain TextType.AREATEXT");
    }
    for (var layerIndex = 0; layerIndex < documentRef.layers.length; layerIndex++) {
      if (String(documentRef.layers[layerIndex].name || "") === outputLayerName) {
        throw new Error("Refusing to reuse existing output layer " + outputLayerName);
      }
    }
    var before = frameRecord(sourceFrame);

    step = "create-native-output-layer";
    var outputLayer = documentRef.layers.add();
    outputLayer.name = outputLayerName;
    outputLayer.locked = false;
    outputLayer.visible = true;
    outputLayer.printable = true;

    step = "prove-output-layer-modifiable";
    var probe = outputLayer.pathItems.rectangle(-448, 115, 1, 1);
    probe.remove();

    step = "move-detail-frame";
    sourceFrame.move(outputLayer, ElementPlacement.PLACEATBEGINNING);
    var afterMove = frameRecord(exactFrame(documentRef, "detail", outputLayerName));

    step = "save-output";
    saveAi(documentRef, outputFile);
    documentRef.close(SaveOptions.DONOTSAVECHANGES);
    documentRef = null;
    $.sleep(1000);

    step = "reopen-output";
    reopenedDocument = app.open(outputFile);
    var reopenedLayer = exactTopLayer(reopenedDocument, outputLayerName);
    var reopenedFrame = exactFrame(reopenedDocument, "detail", outputLayerName);
    var reopenProbe = reopenedLayer.pathItems.rectangle(-448, 115, 1, 1);
    reopenProbe.remove();
    writeJson(reportFile, {
      schemaVersion: 1,
      status: "pass",
      inputAi: inputFile.fsName,
      outputAi: outputFile.fsName,
      inputSaved: false,
      saveCount: 1,
      reopened: true,
      outputLayerName: outputLayerName,
      before: before,
      afterMove: afterMove,
      afterReopen: frameRecord(reopenedFrame),
      outputLayerAfterReopen: layerRecord(reopenedLayer),
      outputLayerModifiableAfterReopen: true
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
        line: error.line || null,
        number: error.number || null,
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
