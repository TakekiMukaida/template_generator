/*
 * gracevista-3 2026.08.13.2を既存STATIC_PASS AIから新規生成する。
 * 元デザインに合わせておすすめポイント帯、物件名、Life Informationを整える。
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

  function positionRecord(frame) {
    return {
      x: roundNumber(frame.position[0]),
      y: roundNumber(frame.position[1])
    };
  }

  function styleRecord(frame) {
    var attributes = frame.textRange.characterAttributes;
    return {
      postScriptName: String(attributes.textFont.name || ""),
      size: roundNumber(attributes.size),
      leading: roundNumber(attributes.leading),
      horizontalScale: roundNumber(attributes.horizontalScale),
      verticalScale: roundNumber(attributes.verticalScale),
      baselineShift: roundNumber(attributes.baselineShift)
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
      if (
        String(frame.name || "") === String(name) &&
        layerPath(frame) === expectedLayerPath
      ) matches.push(frame);
    }
    if (matches.length !== 1) {
      throw new Error(
        "TextFrameが一意ではありません: " + expectedLayerPath + "/" + name +
        " count=" + matches.length
      );
    }
    return matches[0];
  }

  function findUniquePathItem(documentRef, name, expectedLayerPath) {
    var matches = [];
    for (var index = 0; index < documentRef.pathItems.length; index += 1) {
      var path = documentRef.pathItems[index];
      if (
        String(path.name || "") === String(name) &&
        layerPath(path) === expectedLayerPath
      ) matches.push(path);
    }
    if (matches.length !== 1) {
      throw new Error(
        "PathItemが一意ではありません: " + expectedLayerPath + "/" + name +
        " count=" + matches.length
      );
    }
    return matches[0];
  }

  function findUniqueTopLayer(documentRef, name) {
    var matches = [];
    for (var index = 0; index < documentRef.layers.length; index += 1) {
      if (String(documentRef.layers[index].name || "") === String(name)) {
        matches.push(documentRef.layers[index]);
      }
    }
    if (matches.length !== 1) {
      throw new Error("top layerが一意ではありません: " + name);
    }
    return matches[0];
  }

  function setPathBounds(path, record) {
    path.left = Number(record.left);
    path.top = Number(record.top);
    path.width = Number(record.right) - Number(record.left);
    path.height = Number(record.top) - Number(record.bottom);
  }

  function applyLifeStyle(frame, postScriptName, leading) {
    var attributes = frame.textRange.characterAttributes;
    attributes.textFont = app.textFonts.getByName(postScriptName);
    attributes.autoLeading = false;
    attributes.leading = Number(leading);
  }

  function saveAi(documentRef, outputFile) {
    if (outputFile.exists) {
      throw new Error("出力AIを上書きしません: " + outputFile.fsName);
    }
    ensureFolder(outputFile.parent);
    var options = new IllustratorSaveOptions();
    options.pdfCompatible = true;
    options.compressed = true;
    try { options.embedICCProfile = true; } catch (_) {}
    documentRef.saveAs(outputFile, options);
  }

  if (!invocationArguments || !invocationArguments.length) {
    throw new Error("config pathが必要です");
  }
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
  try {
    app.userInteractionLevel = UserInteractionLevel.DONTDISPLAYALERTS;
    inputDocument = app.open(inputFile);

    var textLayer = findUniqueTopLayer(inputDocument, "テキスト");
    textLayer.locked = false;
    var roomName = findUniqueTextFrame(inputDocument, "room_name", "テキスト");
    roomName.position = [
      Number(config.roomNamePosition.x),
      Number(config.roomNamePosition.y)
    ];

    var pointNames = ["point1", "point2", "point3"];

    var lifeName = findUniqueTextFrame(
      inputDocument,
      "life_information_name",
      "テキスト"
    );
    var lifeDistance = findUniqueTextFrame(
      inputDocument,
      "life_information_distance",
      "テキスト"
    );
    lifeName.position = [
      Number(config.lifeInformation.namePosition.x),
      Number(config.lifeInformation.namePosition.y)
    ];
    lifeDistance.position = [
      Number(config.lifeInformation.distancePosition.x),
      Number(config.lifeInformation.distancePosition.y)
    ];
    applyLifeStyle(
      lifeName,
      config.lifeInformation.namePostScriptName,
      config.lifeInformation.leadingPt
    );
    applyLifeStyle(
      lifeDistance,
      config.lifeInformation.distancePostScriptName,
      config.lifeInformation.leadingPt
    );

    var equipmentLayer = findUniqueTopLayer(inputDocument, "改修済み設備");
    var equipmentLibrary = findUniqueTopLayer(inputDocument, "__equipment_library__");
    var equipmentSlots = findUniqueTopLayer(inputDocument, "__equipment_slots__");
    var equipmentOutput = findUniqueTopLayer(inputDocument, "__equipment_output__");
    equipmentLayer.locked = false;
    equipmentLibrary.locked = false;
    equipmentSlots.locked = false;
    equipmentOutput.locked = false;
    equipmentLayer.visible = true;
    equipmentLayer.printable = true;
    equipmentLibrary.visible = false;
    equipmentLibrary.printable = false;
    equipmentSlots.visible = false;
    equipmentSlots.printable = false;
    equipmentOutput.visible = true;
    equipmentOutput.printable = true;

    saveAi(inputDocument, outputFile);
    inputDocument.close(SaveOptions.DONOTSAVECHANGES);
    inputDocument = null;

    reopenedDocument = app.open(outputFile);
    var reopenedRoomName = findUniqueTextFrame(reopenedDocument, "room_name", "テキスト");
    var reopenedLifeName = findUniqueTextFrame(
      reopenedDocument,
      "life_information_name",
      "テキスト"
    );
    var reopenedLifeDistance = findUniqueTextFrame(
      reopenedDocument,
      "life_information_distance",
      "テキスト"
    );
    var reopenedPointBounds = {};
    for (var pointIndex = 0; pointIndex < pointNames.length; pointIndex += 1) {
      var pointName = pointNames[pointIndex];
      reopenedPointBounds[pointName] = boundsRecord(
        findUniquePathItem(
          reopenedDocument,
          pointName,
          "__text_bounds_debug__"
        ).geometricBounds
      );
    }
    var reopenedEquipmentLayer = findUniqueTopLayer(reopenedDocument, "改修済み設備");
    var reopenedEquipmentLibrary = findUniqueTopLayer(
      reopenedDocument,
      "__equipment_library__"
    );
    var reopenedEquipmentSlots = findUniqueTopLayer(
      reopenedDocument,
      "__equipment_slots__"
    );
    var reopenedEquipmentOutput = findUniqueTopLayer(
      reopenedDocument,
      "__equipment_output__"
    );
    writeJson(reportFile, {
      schemaVersion: 1,
      status: "pass",
      inputAi: inputFile.fsName,
      outputAi: outputFile.fsName,
      inputSaved: false,
      saveCount: 1,
      reopened: true,
      roomName: {
        position: positionRecord(reopenedRoomName),
        style: styleRecord(reopenedRoomName)
      },
      pointBounds: reopenedPointBounds,
      lifeInformation: {
        name: {
          position: positionRecord(reopenedLifeName),
          bounds: boundsRecord(reopenedLifeName.visibleBounds),
          style: styleRecord(reopenedLifeName)
        },
        distance: {
          position: positionRecord(reopenedLifeDistance),
          bounds: boundsRecord(reopenedLifeDistance.visibleBounds),
          style: styleRecord(reopenedLifeDistance)
        },
        rowOffsetPt: roundNumber(
          Number(reopenedLifeName.position[1]) - Number(reopenedLifeDistance.position[1])
        )
      },
      equipment: {
        fixedLayerVisible: !!reopenedEquipmentLayer.visible,
        fixedLayerPrintable: !!reopenedEquipmentLayer.printable,
        libraryLayerVisible: !!reopenedEquipmentLibrary.visible,
        slotLayerVisible: !!reopenedEquipmentSlots.visible,
        outputLayerVisible: !!reopenedEquipmentOutput.visible,
        outputLayerPrintable: !!reopenedEquipmentOutput.printable
      }
    });
    reopenedDocument.close(SaveOptions.DONOTSAVECHANGES);
    reopenedDocument = null;
    return reportFile.fsName;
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
