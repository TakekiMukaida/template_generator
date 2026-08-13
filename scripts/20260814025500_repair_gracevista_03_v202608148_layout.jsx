/*
 * gracevista-3 2026.08.14.8を不合格候補14.3から新規生成する。
 * 物件名領域を縦へ広げ、駅を駅名フレームへ統合する。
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
      var values = [];
      for (var arrayIndex = 0; arrayIndex < value.length; arrayIndex += 1) {
        values.push(stringify(value[arrayIndex]));
      }
      return "[" + values.join(",") + "]";
    }
    var pairs = [];
    for (var key in value) {
      if (value.hasOwnProperty(key)) pairs.push(stringify(key) + ":" + stringify(value[key]));
    }
    return "{" + pairs.join(",") + "}";
  }

  function readJson(file) {
    file.encoding = "UTF-8";
    if (!file.open("r")) throw new Error("設定を開けません: " + file.fsName);
    var value = parseJson(file.read());
    file.close();
    return value;
  }

  function ensureFolder(folder) {
    if (folder.exists) return;
    if (!folder.parent.exists) ensureFolder(folder.parent);
    if (!folder.create()) throw new Error("ディレクトリを作成できません: " + folder.fsName);
  }

  function writeJson(file, value) {
    ensureFolder(file.parent);
    file.encoding = "UTF-8";
    if (!file.open("w")) throw new Error("レポートを書き込めません: " + file.fsName);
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

  function frameRecord(frame) {
    var attributes = frame.textRange.characterAttributes;
    return {
      contents: String(frame.contents || ""),
      position: {x: roundNumber(frame.position[0]), y: roundNumber(frame.position[1])},
      bounds: boundsRecord(frame.visibleBounds),
      font: String(attributes.textFont.name || ""),
      size: roundNumber(attributes.size)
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

  function findUniqueTextFrame(documentRef, name, expectedLayerPath) {
    var matches = [];
    for (var index = 0; index < documentRef.textFrames.length; index += 1) {
      var frame = documentRef.textFrames[index];
      if (String(frame.name || "") === name && layerPath(frame) === expectedLayerPath) {
        matches.push(frame);
      }
    }
    if (matches.length !== 1) {
      throw new Error("TextFrameが一意ではありません: " + expectedLayerPath + "/" + name + " count=" + matches.length);
    }
    return matches[0];
  }

  function findUniquePathItem(documentRef, name, expectedLayerPath) {
    var matches = [];
    for (var index = 0; index < documentRef.pathItems.length; index += 1) {
      var path = documentRef.pathItems[index];
      if (String(path.name || "") === name && layerPath(path) === expectedLayerPath) {
        matches.push(path);
      }
    }
    if (matches.length !== 1) {
      throw new Error("PathItemが一意ではありません: " + expectedLayerPath + "/" + name + " count=" + matches.length);
    }
    return matches[0];
  }

  function findUniqueTopLayer(documentRef, name) {
    var matches = [];
    for (var index = 0; index < documentRef.layers.length; index += 1) {
      if (String(documentRef.layers[index].name || "") === name) matches.push(documentRef.layers[index]);
    }
    if (matches.length !== 1) throw new Error("top layerが一意ではありません: " + name);
    return matches[0];
  }

  function unlockLayerTree(layer) {
    layer.locked = false;
    layer.visible = true;
    for (var index = 0; index < layer.layers.length; index += 1) unlockLayerTree(layer.layers[index]);
  }

  function setPathBounds(path, bounds) {
    path.left = Number(bounds.left);
    path.top = Number(bounds.top);
    path.width = Number(bounds.right) - Number(bounds.left);
    path.height = Number(bounds.top) - Number(bounds.bottom);
  }

  function saveAi(documentRef, outputFile) {
    if (outputFile.exists) throw new Error("出力AIを上書きしません: " + outputFile.fsName);
    ensureFolder(outputFile.parent);
    var options = new IllustratorSaveOptions();
    options.pdfCompatible = true;
    options.compressed = true;
    try { options.embedICCProfile = true; } catch (_) {}
    documentRef.saveAs(outputFile, options);
  }

  if (!invocationArguments || !invocationArguments.length) throw new Error("config pathが必要です");
  var configFile = new File(String(invocationArguments[0]));
  var config = readJson(configFile);
  var inputFile = new File(resolvePath(config.inputAi, configFile.parent));
  var outputFile = new File(resolvePath(config.outputAi, configFile.parent));
  var reportFile = new File(resolvePath(config.reportJson, configFile.parent));
  if (!inputFile.exists) throw new Error("入力AIがありません: " + inputFile.fsName);
  if (outputFile.exists) throw new Error("出力AIを上書きしません: " + outputFile.fsName);

  var previousLevel = app.userInteractionLevel;
  var inputDocument = null;
  var reopenedDocument = null;
  var currentStage = "open";
  try {
    app.userInteractionLevel = UserInteractionLevel.DONTDISPLAYALERTS;
    inputDocument = app.open(inputFile);
    unlockLayerTree(findUniqueTopLayer(inputDocument, "テキスト"));
    unlockLayerTree(findUniqueTopLayer(inputDocument, "__text_bounds_debug__"));

    currentStage = "extend-room-name";
    var roomName = findUniqueTextFrame(inputDocument, "room_name", "テキスト");
    var roomNameBounds = findUniquePathItem(inputDocument, "room_name", "__text_bounds_debug__");
    roomNameBounds.locked = false;
    setPathBounds(roomNameBounds, config.roomName.bounds);

    currentStage = "align-completion-bounds";
    var completionBounds = findUniquePathItem(
      inputDocument,
      "completion_date_and_is_it_done",
      "__text_bounds_debug__"
    );
    completionBounds.locked = false;
    setPathBounds(completionBounds, config.completion.bounds);

    currentStage = "preserve-layers";
    findUniqueTopLayer(inputDocument, "__text_bounds_debug__").visible = false;
    findUniqueTopLayer(inputDocument, "__text_bounds_debug__").printable = false;

    currentStage = "save";
    saveAi(inputDocument, outputFile);
    inputDocument.close(SaveOptions.DONOTSAVECHANGES);
    inputDocument = null;

    currentStage = "reopen";
    reopenedDocument = app.open(outputFile);
    var reopenedRoomName = findUniqueTextFrame(reopenedDocument, "room_name", "テキスト");
    var reopenedCompletion = findUniqueTextFrame(
      reopenedDocument,
      "completion_date_and_is_it_done",
      "テキスト"
    );
    writeJson(reportFile, {
      schemaVersion: 1,
      status: "pass",
      inputAi: inputFile.fsName,
      outputAi: outputFile.fsName,
      inputSaved: false,
      saveCount: 1,
      reopened: true,
      roomName: frameRecord(reopenedRoomName),
      completion: frameRecord(reopenedCompletion)
    });
    reopenedDocument.close(SaveOptions.DONOTSAVECHANGES);
    reopenedDocument = null;
    return reportFile.fsName;
  } catch (error) {
    throw new Error("stage=" + currentStage + " " + String(error));
  } finally {
    if (inputDocument) {
      try { inputDocument.close(SaveOptions.DONOTSAVECHANGES); } catch (_) {}
    }
    if (reopenedDocument) {
      try { reopenedDocument.close(SaveOptions.DONOTSAVECHANGES); } catch (_) {}
    }
    try { app.userInteractionLevel = previousLevel; } catch (_) {}
  }
}(arguments));
