/*
 * gracevista-3 2026.08.14.3を現行STATIC_PASS AIから新規生成する。
 * 元デザインの物件名、部屋番号、改修見出し、生活情報の物理枠を分離する。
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
      size: roundNumber(attributes.size),
      leading: roundNumber(attributes.leading),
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
    for (var index = 0; index < layer.layers.length; index += 1) {
      unlockLayerTree(layer.layers[index]);
    }
  }

  function setPosition(frame, position) {
    frame.position = [Number(position.x), Number(position.y)];
  }

  function setPathBounds(path, bounds) {
    path.left = Number(bounds.left);
    path.top = Number(bounds.top);
    path.width = Number(bounds.right) - Number(bounds.left);
    path.height = Number(bounds.top) - Number(bounds.bottom);
  }

  function applyStyle(frame, style) {
    var attributes = frame.textRange.characterAttributes;
    if (style.postScriptName) attributes.textFont = app.textFonts.getByName(style.postScriptName);
    if (style.size !== undefined) attributes.size = Number(style.size);
    if (style.leading !== undefined) {
      attributes.autoLeading = false;
      attributes.leading = Number(style.leading);
    }
    if (style.tracking !== undefined) attributes.tracking = Number(style.tracking);
    if (style.baselineShift !== undefined) attributes.baselineShift = Number(style.baselineShift);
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
    var textBoundsLayer = findUniqueTopLayer(inputDocument, "__text_bounds_debug__");
    unlockLayerTree(textBoundsLayer);

    currentStage = "split-room-text";
    var roomName = findUniqueTextFrame(inputDocument, "room_name", "テキスト");
    var roomNumber = roomName.duplicate();
    roomName.contents = config.roomName.sourceText;
    roomName.name = "room_name";
    setPosition(roomName, config.roomName.position);
    roomNumber.contents = config.roomNumber.sourceText;
    roomNumber.name = "room_number";
    setPosition(roomNumber, config.roomNumber.position);

    currentStage = "split-room-bounds";
    var roomNameBounds = findUniquePathItem(inputDocument, "room_name", "__text_bounds_debug__");
    roomNameBounds.locked = false;
    roomNameBounds.parent.locked = false;
    var roomNumberBounds = roomNameBounds.duplicate();
    roomNameBounds.name = "room_name";
    setPathBounds(roomNameBounds, config.roomName.bounds);
    roomNumberBounds.name = "room_number";
    setPathBounds(roomNumberBounds, config.roomNumber.bounds);

    currentStage = "split-renovation-text";
    var renovation = findUniqueTextFrame(inputDocument, "renovation_summary_inline", "テキスト");
    var completion = renovation.duplicate();
    renovation.contents = config.renovation.propertyType.sourceText;
    renovation.name = "property_type";
    setPosition(renovation, config.renovation.propertyType.position);
    applyStyle(renovation, config.renovation.propertyType.style);
    completion.contents = config.renovation.completion.sourceText;
    completion.name = "completion_date_and_is_it_done";
    setPosition(completion, config.renovation.completion.position);
    applyStyle(completion, config.renovation.completion.style);

    currentStage = "split-renovation-bounds";
    var renovationBounds = findUniquePathItem(inputDocument, "renovation_summary_inline", "__text_bounds_debug__");
    renovationBounds.locked = false;
    renovationBounds.parent.locked = false;
    var completionBounds = renovationBounds.duplicate();
    renovationBounds.name = "property_type";
    setPathBounds(renovationBounds, config.renovation.propertyType.bounds);
    completionBounds.name = "completion_date_and_is_it_done";
    setPathBounds(completionBounds, config.renovation.completion.bounds);

    currentStage = "life-information";
    var lifeName = findUniqueTextFrame(inputDocument, "life_information_name", "テキスト");
    var lifeDistance = findUniqueTextFrame(inputDocument, "life_information_distance", "テキスト");
    lifeName.contents = config.lifeInformation.sourceNames;
    setPosition(lifeName, config.lifeInformation.namePosition);
    setPosition(lifeDistance, config.lifeInformation.distancePosition);
    applyStyle(lifeName, config.lifeInformation.nameStyle);
    applyStyle(lifeDistance, config.lifeInformation.distanceStyle);
    var lifeNameBounds = findUniquePathItem(inputDocument, "life_information_name", "__text_bounds_debug__");
    var lifeDistanceBounds = findUniquePathItem(inputDocument, "life_information_distance", "__text_bounds_debug__");
    lifeNameBounds.locked = false;
    lifeNameBounds.parent.locked = false;
    lifeDistanceBounds.locked = false;
    lifeDistanceBounds.parent.locked = false;
    setPathBounds(lifeNameBounds, config.lifeInformation.nameBounds);
    setPathBounds(lifeDistanceBounds, config.lifeInformation.distanceBounds);
    findUniqueTextFrame(inputDocument, "life_information_bullets_fixed", "テキスト").remove();

    currentStage = "selling-point-bounds";
    var sellingPointNames = ["point1", "point2", "point3"];
    for (var sellingPointIndex = 0; sellingPointIndex < sellingPointNames.length; sellingPointIndex += 1) {
      var sellingPointName = sellingPointNames[sellingPointIndex];
      var sellingPointBounds = findUniquePathItem(
        inputDocument,
        sellingPointName,
        "__text_bounds_debug__"
      );
      sellingPointBounds.locked = false;
      sellingPointBounds.parent.locked = false;
      setPathBounds(sellingPointBounds, config.sellingPointBounds[sellingPointName]);
    }

    currentStage = "equipment";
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
    textBoundsLayer.visible = false;
    textBoundsLayer.printable = false;

    currentStage = "save";
    saveAi(inputDocument, outputFile);
    inputDocument.close(SaveOptions.DONOTSAVECHANGES);
    inputDocument = null;

    currentStage = "reopen";
    reopenedDocument = app.open(outputFile);
    var reopenedRoomName = findUniqueTextFrame(reopenedDocument, "room_name", "テキスト");
    var reopenedRoomNumber = findUniqueTextFrame(reopenedDocument, "room_number", "テキスト");
    var reopenedPropertyType = findUniqueTextFrame(reopenedDocument, "property_type", "テキスト");
    var reopenedCompletion = findUniqueTextFrame(reopenedDocument, "completion_date_and_is_it_done", "テキスト");
    var reopenedLifeName = findUniqueTextFrame(reopenedDocument, "life_information_name", "テキスト");
    var reopenedLifeDistance = findUniqueTextFrame(reopenedDocument, "life_information_distance", "テキスト");
    var reopenedEquipmentLayer = findUniqueTopLayer(reopenedDocument, "改修済み設備");
    writeJson(reportFile, {
      schemaVersion: 1,
      status: "pass",
      inputAi: inputFile.fsName,
      outputAi: outputFile.fsName,
      inputSaved: false,
      saveCount: 1,
      reopened: true,
      roomName: frameRecord(reopenedRoomName),
      roomNumber: frameRecord(reopenedRoomNumber),
      renovation: {
        propertyType: frameRecord(reopenedPropertyType),
        completion: frameRecord(reopenedCompletion)
      },
      lifeInformation: {
        name: frameRecord(reopenedLifeName),
        distance: frameRecord(reopenedLifeDistance)
      },
      equipment: {
        fixedLayerVisible: !!reopenedEquipmentLayer.visible,
        fixedLayerPrintable: !!reopenedEquipmentLayer.printable
      }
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
