/*
 * gracevista-3 2026.08.14.11を不合格候補14.8から新規生成する。
 * 物件名、完了予定、おすすめポイント、設備「その他」を元AI基準へ戻す。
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

  function findUniquePathItem(documentRef, name) {
    var matches = [];
    for (var index = 0; index < documentRef.pathItems.length; index += 1) {
      if (String(documentRef.pathItems[index].name || "") === name) {
        matches.push(documentRef.pathItems[index]);
      }
    }
    if (matches.length !== 1) {
      throw new Error("PathItemが一意ではありません: " + name + " count=" + matches.length);
    }
    return matches[0];
  }

  function findUniquePathItemInLayer(documentRef, name, expectedLayerPath) {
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

  function findUniqueGroupItem(documentRef, name) {
    var matches = [];
    for (var index = 0; index < documentRef.groupItems.length; index += 1) {
      if (String(documentRef.groupItems[index].name || "") === name) {
        matches.push(documentRef.groupItems[index]);
      }
    }
    if (matches.length !== 1) {
      throw new Error("GroupItemが一意ではありません: " + name + " count=" + matches.length);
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
    path.locked = false;
    path.left = Number(bounds.left);
    path.top = Number(bounds.top);
    path.width = Number(bounds.right) - Number(bounds.left);
    path.height = Number(bounds.top) - Number(bounds.bottom);
  }

  function mergeSellingPoints(documentRef) {
    var point1 = findUniqueTextFrame(documentRef, "point1", "テキスト");
    var point2 = findUniqueTextFrame(documentRef, "point2", "テキスト");
    var point3 = findUniqueTextFrame(documentRef, "point3", "テキスト");
    point1.contents = String(point1.contents) + "　" + String(point2.contents) +
      "　" + String(point3.contents);
    point2.remove();
    point3.remove();
    findUniquePathItemInLayer(documentRef, "point2", "__text_bounds_debug__").remove();
    findUniquePathItemInLayer(documentRef, "point3", "__text_bounds_debug__").remove();
  }

  function repairOtherLabel(documentRef, layout) {
    var group = findUniqueGroupItem(documentRef, "other_label");
    var color = new CMYKColor();
    color.cyan = 65.8;
    color.magenta = 74.3;
    color.yellow = 76.4;
    color.black = 38.7;
    var background = group.pathItems.rectangle(
      Number(layout.library.centerY) + Number(layout.library.outerHeight) / 2,
      Number(layout.library.left),
      Number(layout.library.width),
      Number(layout.library.outerHeight)
    );
    background.name = "other_label_full_height_background";
    background.filled = true;
    background.fillColor = color;
    background.stroked = false;
    background.zOrder(ZOrderMethod.SENDTOBACK);
    return {
      groupBounds: boundsRecord(group.visibleBounds),
      clippingPathCount: 0,
      backgroundPathCount: 1
    };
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
  function checkpoint(stage) {
    currentStage = stage;
    writeJson(reportFile, {
      schemaVersion: 1,
      status: "running",
      stage: stage,
      inputAi: inputFile.fsName,
      outputAi: outputFile.fsName
    });
  }
  try {
    app.userInteractionLevel = UserInteractionLevel.DONTDISPLAYALERTS;
    checkpoint("open");
    inputDocument = app.open(inputFile);
    checkpoint("unlock-layers");
    unlockLayerTree(findUniqueTopLayer(inputDocument, "テキスト"));
    unlockLayerTree(findUniqueTopLayer(inputDocument, "__text_bounds_debug__"));
    unlockLayerTree(findUniqueTopLayer(inputDocument, "__equipment_library__"));
    unlockLayerTree(findUniqueTopLayer(inputDocument, "__equipment_slots__"));

    checkpoint("repair-text-bounds");
    setPathBounds(
      findUniquePathItemInLayer(inputDocument, "room_name", "__text_bounds_debug__"),
      config.roomName.bounds
    );
    setPathBounds(
      findUniquePathItemInLayer(
        inputDocument,
        "completion_date_and_is_it_done",
        "__text_bounds_debug__"
      ),
      config.completion.bounds
    );
    for (var pointIndex = 0; pointIndex < config.points.length; pointIndex += 1) {
      var point = config.points[pointIndex];
      setPathBounds(
        findUniquePathItemInLayer(inputDocument, point.name, "__text_bounds_debug__"),
        point.bounds
      );
    }
    checkpoint("merge-selling-points");
    mergeSellingPoints(inputDocument);

    checkpoint("repair-equipment-other-library");
    var equipmentResult = repairOtherLabel(inputDocument, config.equipmentOther);
    checkpoint("repair-equipment-other-slots");
    setPathBounds(findUniquePathItem(inputDocument, "other.label"), config.equipmentOther.labelSlot);
    setPathBounds(findUniquePathItem(inputDocument, "other.item.01"), config.equipmentOther.itemSlot);

    checkpoint("preserve-hidden-authoring-layers");
    findUniqueTopLayer(inputDocument, "__text_bounds_debug__").visible = false;
    findUniqueTopLayer(inputDocument, "__text_bounds_debug__").printable = false;
    findUniqueTopLayer(inputDocument, "__equipment_library__").visible = false;
    findUniqueTopLayer(inputDocument, "__equipment_library__").printable = false;
    findUniqueTopLayer(inputDocument, "__equipment_slots__").visible = false;
    findUniqueTopLayer(inputDocument, "__equipment_slots__").printable = false;

    checkpoint("save");
    saveAi(inputDocument, outputFile);
    checkpoint("close-after-save");
    inputDocument.close(SaveOptions.DONOTSAVECHANGES);
    inputDocument = null;

    checkpoint("reopen");
    reopenedDocument = app.open(outputFile);
    var reopenedOtherLabel = findUniqueGroupItem(reopenedDocument, "other_label");
    writeJson(reportFile, {
      schemaVersion: 1,
      status: "pass",
      inputAi: inputFile.fsName,
      outputAi: outputFile.fsName,
      inputSaved: false,
      saveCount: 1,
      reopened: true,
      roomName: frameRecord(findUniqueTextFrame(reopenedDocument, "room_name", "テキスト")),
      completion: frameRecord(findUniqueTextFrame(
        reopenedDocument,
        "completion_date_and_is_it_done",
        "テキスト"
      )),
      points: [frameRecord(findUniqueTextFrame(reopenedDocument, "point1", "テキスト"))],
      equipmentOther: {
        groupBounds: boundsRecord(reopenedOtherLabel.visibleBounds),
        labelSlot: boundsRecord(findUniquePathItem(reopenedDocument, "other.label").geometricBounds),
        itemSlot: boundsRecord(findUniquePathItem(reopenedDocument, "other.item.01").geometricBounds),
        clippingPathCount: equipmentResult.clippingPathCount,
        backgroundPathCount: equipmentResult.backgroundPathCount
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
        stage: currentStage,
        error: String(error),
        inputAi: inputFile.fsName,
        outputAi: outputFile.fsName
      });
    } catch (_) {}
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
