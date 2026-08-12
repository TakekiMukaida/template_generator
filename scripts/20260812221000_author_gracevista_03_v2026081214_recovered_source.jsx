#target illustrator

/*
 * 復元された元AIを正本に、gracevista-3 2026.08.12.14の名前付き契約を作る。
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
      var arrayValues = [];
      for (var arrayIndex = 0; arrayIndex < value.length; arrayIndex += 1) {
        arrayValues.push(stringify(value[arrayIndex]));
      }
      return "[" + arrayValues.join(",") + "]";
    }
    var objectValues = [];
    for (var key in value) {
      if (value.hasOwnProperty(key)) {
        objectValues.push(stringify(key) + ":" + stringify(value[key]));
      }
    }
    return "{" + objectValues.join(",") + "}";
  }

  function readJson(file) {
    file.encoding = "UTF-8";
    if (!file.open("r")) throw new Error("設定を開けません: " + file.fsName);
    var payload = parseJson(file.read());
    file.close();
    return payload;
  }

  function writeJson(file, payload) {
    if (!file.parent.exists && !file.parent.create()) {
      throw new Error("証跡ディレクトリを作成できません: " + file.parent.fsName);
    }
    file.encoding = "UTF-8";
    if (!file.open("w")) throw new Error("証跡を書き込めません: " + file.fsName);
    file.write(stringify(payload));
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
      bottom: roundNumber(bounds[3])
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

  function withUnlockedAncestors(item, operation) {
    var states = [];
    var current = item;
    while (current && current.typename !== "Document") {
      states.push({
        item: current,
        locked: current.locked,
        hidden: current.hidden,
        visible: current.visible
      });
      try { current.locked = false; } catch (_) {}
      try { current.hidden = false; } catch (_) {}
      try { current.visible = true; } catch (_) {}
      current = current.parent;
    }
    operation();
    for (var index = states.length - 1; index >= 0; index -= 1) {
      try { states[index].item.locked = states[index].locked; } catch (_) {}
      try { states[index].item.hidden = states[index].hidden; } catch (_) {}
      try { states[index].item.visible = states[index].visible; } catch (_) {}
    }
  }

  function uniqueTextFrame(documentRef, name) {
    var matches = [];
    for (var index = 0; index < documentRef.textFrames.length; index += 1) {
      try {
        if (String(documentRef.textFrames[index].name || "") === name) {
          matches.push(documentRef.textFrames[index]);
        }
      } catch (_) {}
    }
    if (matches.length !== 1) {
      throw new Error(name + " TextFrameは1件必要です: " + matches.length);
    }
    return matches[0];
  }

  function uniqueLayer(documentRef, name) {
    var matches = [];
    for (var index = 0; index < documentRef.layers.length; index += 1) {
      if (String(documentRef.layers[index].name || "") === name) {
        matches.push(documentRef.layers[index]);
      }
    }
    if (matches.length !== 1) {
      throw new Error(name + " top-level Layerは1件必要です: " + matches.length);
    }
    return matches[0];
  }

  function ensureLayerDoesNotExist(documentRef, name) {
    for (var index = 0; index < documentRef.layers.length; index += 1) {
      if (String(documentRef.layers[index].name || "") === name) {
        throw new Error("既存Layerを上書きしません: " + name);
      }
    }
  }

  function addBoundsLayer(documentRef, layerName, boundsByName) {
    ensureLayerDoesNotExist(documentRef, layerName);
    var layer = documentRef.layers.add();
    layer.name = layerName;
    layer.locked = false;
    layer.visible = true;
    layer.printable = false;
    for (var name in boundsByName) {
      if (!boundsByName.hasOwnProperty(name)) continue;
      var bounds = boundsByName[name];
      var width = Number(bounds.right) - Number(bounds.left);
      var height = Number(bounds.top) - Number(bounds.bottom);
      var path = layer.pathItems.rectangle(
        Number(bounds.top),
        Number(bounds.left),
        width,
        height
      );
      path.name = name;
      path.note = "template logical bounds";
      path.filled = false;
      path.stroked = false;
    }
    layer.visible = false;
    layer.printable = false;
    layer.locked = true;
  }

  function descendantPageItemCount(container) {
    var count = 0;
    for (var index = 0; index < container.pageItems.length; index += 1) {
      var item = container.pageItems[index];
      count += 1;
      if (item.typename === "GroupItem") {
        count += descendantPageItemCount(item);
      }
    }
    return count;
  }

  function findLivingRaster(documentRef, expectedBounds) {
    var matches = [];
    for (var index = 0; index < documentRef.rasterItems.length; index += 1) {
      var raster = documentRef.rasterItems[index];
      var bounds = raster.geometricBounds;
      if (
        Math.abs(Number(bounds[0]) - Number(expectedBounds.left)) < 0.1 &&
        Math.abs(Number(bounds[1]) - Number(expectedBounds.top)) < 0.1 &&
        Math.abs(Number(bounds[2]) - Number(expectedBounds.right)) < 0.1 &&
        Math.abs(Number(bounds[3]) - Number(expectedBounds.bottom)) < 0.1
      ) {
        matches.push(raster);
      }
    }
    if (matches.length !== 1) {
      throw new Error("リビング元画像は1件必要です: " + matches.length);
    }
    return matches[0];
  }

  function nameLivingSlot(documentRef, expectedBounds) {
    var raster = findLivingRaster(documentRef, expectedBounds);
    var group = raster.parent;
    if (!group || group.typename !== "GroupItem" || !group.clipped) {
      throw new Error("リビング元画像のclipping groupが見つかりません");
    }
    var clippingPaths = [];
    for (var index = 0; index < group.pathItems.length; index += 1) {
      if (group.pathItems[index].clipping) clippingPaths.push(group.pathItems[index]);
    }
    if (clippingPaths.length !== 1) {
      throw new Error("リビングclipping pathは1件必要です: " + clippingPaths.length);
    }
    withUnlockedAncestors(group, function () {
      group.name = "img_living";
      raster.name = "img_living__placeholder";
      clippingPaths[0].name = "img_living__clip";
    });
    return {
      groupPath: layerPath(group) + "/" + group.name,
      rasterBounds: boundsRecord(raster.geometricBounds)
    };
  }

  function normalizeCanonicalFrames(documentRef, lifeY) {
    var price = uniqueTextFrame(documentRef, "prise");
    withUnlockedAncestors(price, function () { price.name = "price"; });

    var lifeName = uniqueTextFrame(documentRef, "life_information_name");
    var lifeDistance = uniqueTextFrame(documentRef, "life_information_distance");
    withUnlockedAncestors(lifeName, function () {
      lifeName.name = "school_names";
      lifeName.position = [Number(lifeName.position[0]), Number(lifeY)];
      lifeName.textRange.characterAttributes.leading = 10;
      lifeName.textRange.characterAttributes.textFont =
        app.textFonts.getByName("KozMinPr6N-Bold");
    });
    withUnlockedAncestors(lifeDistance, function () {
      lifeDistance.name = "school_distances";
      lifeDistance.position = [Number(lifeDistance.position[0]), Number(lifeY)];
      lifeDistance.textRange.characterAttributes.leading = 10;
    });
  }

  function copyDetailStyle(sourceFrame, destinationFrame) {
    var sourceAttributes = sourceFrame.textRange.characterAttributes;
    var destinationAttributes = destinationFrame.textRange.characterAttributes;
    destinationAttributes.textFont = sourceAttributes.textFont;
    destinationAttributes.size = sourceAttributes.size;
    destinationAttributes.fillColor = sourceAttributes.fillColor;
    destinationAttributes.strokeColor = sourceAttributes.strokeColor;
    destinationAttributes.tracking = sourceAttributes.tracking;
    destinationAttributes.leading = sourceAttributes.leading;
    destinationAttributes.horizontalScale = sourceAttributes.horizontalScale;
    destinationAttributes.verticalScale = sourceAttributes.verticalScale;
    destinationAttributes.baselineShift = sourceAttributes.baselineShift;
    destinationFrame.textRange.paragraphAttributes.justification = Justification.LEFT;
  }

  function convertDetailToWritablePointText(documentRef) {
    ensureLayerDoesNotExist(documentRef, "__dynamic_text_detail_output__");
    var destination = documentRef.layers.add();
    destination.name = "__dynamic_text_detail_output__";
    destination.locked = false;
    destination.visible = true;
    destination.printable = true;
    var detail = uniqueTextFrame(documentRef, "detail");
    var lineContents = [];
    for (var lineIndex = 0; lineIndex < detail.lines.length; lineIndex += 1) {
      lineContents.push(String(detail.lines[lineIndex].contents || ""));
    }
    var pointDetail = null;
    withUnlockedAncestors(detail, function () {
      pointDetail = destination.textFrames.pointText(
        [Number(detail.position[0]), Number(detail.position[1])],
        TextOrientation.HORIZONTAL
      );
      pointDetail.name = "detail";
      pointDetail.contents = lineContents.join("\r");
      copyDetailStyle(detail, pointDetail);
      detail.remove();
    });
    if (!pointDetail || pointDetail.parent !== destination) {
      throw new Error("detailを専用ポイントテキストへ変換できません");
    }
    return destination;
  }

  function saveCandidate(documentRef, outputFile) {
    var options = new IllustratorSaveOptions();
    options.pdfCompatible = true;
    options.compressed = true;
    try { options.embedICCProfile = true; } catch (_) {}
    documentRef.saveAs(outputFile, options);
  }

  function sourceStyle(frame) {
    var attributes = frame.textRange.characterAttributes;
    return {
      postScriptName: String(attributes.textFont.name),
      fontSize: roundNumber(attributes.size),
      leading: roundNumber(attributes.leading),
      position: {
        x: roundNumber(frame.position[0]),
        y: roundNumber(frame.position[1])
      }
    };
  }

  if (!invocationArguments || !invocationArguments.length) {
    throw new Error("設定ファイルのパスが必要です");
  }
  var configFile = new File(String(invocationArguments[0]));
  var config = readJson(configFile);
  var inputFile = new File(resolvePath(config.inputAi, configFile.parent));
  var outputFile = new File(resolvePath(config.outputAi, configFile.parent));
  var reportFile = new File(resolvePath(config.reportJson, configFile.parent));
  var previousInteractionLevel = app.userInteractionLevel;
  var documentRef = null;
  var reopenedDocument = null;
  var stage = "preflight";

  if (!inputFile.exists) throw new Error("入力AIがありません: " + inputFile.fsName);
  if (outputFile.exists) throw new Error("出力AIを上書きしません: " + outputFile.fsName);
  if (reportFile.exists) throw new Error("既存証跡を上書きしません: " + reportFile.fsName);

  try {
    app.userInteractionLevel = UserInteractionLevel.DONTDISPLAYALERTS;
    stage = "open-copy";
    documentRef = app.open(inputFile);

    stage = "normalize-canonical-frames";
    normalizeCanonicalFrames(documentRef, config.lifeInformationY);

    stage = "convert-detail-to-writable-point-text";
    convertDetailToWritablePointText(documentRef);

    stage = "add-logical-bounds";
    addBoundsLayer(documentRef, "__text_bounds_debug__", config.logicalBounds);
    addBoundsLayer(documentRef, "__plan_bounds_debug__", {plan: config.planBounds});

    stage = "name-living-slot";
    var livingSlot = nameLivingSlot(documentRef, config.livingRasterBounds);

    stage = "preserve-fixed-equipment";
    var fixedLayer = uniqueLayer(documentRef, "リフォームコンテンツ");
    fixedLayer.locked = false;
    fixedLayer.visible = true;
    fixedLayer.printable = true;
    var fixedPageItemCount = descendantPageItemCount(fixedLayer);
    if (fixedPageItemCount < 10) {
      throw new Error("固定設備の構成要素が不足しています: " + fixedPageItemCount);
    }

    stage = "resolve-contract";
    for (var index = 0; index < config.canonicalNames.length; index += 1) {
      uniqueTextFrame(documentRef, String(config.canonicalNames[index]));
    }

    stage = "save-once";
    saveCandidate(documentRef, outputFile);
    documentRef.close(SaveOptions.DONOTSAVECHANGES);
    documentRef = null;

    stage = "reopen-audit";
    reopenedDocument = app.open(outputFile);
    for (var reopenIndex = 0; reopenIndex < config.canonicalNames.length; reopenIndex += 1) {
      uniqueTextFrame(reopenedDocument, String(config.canonicalNames[reopenIndex]));
    }
    var reopenedFixedLayer = uniqueLayer(reopenedDocument, "リフォームコンテンツ");
    var textBoundsLayer = uniqueLayer(reopenedDocument, "__text_bounds_debug__");
    var planBoundsLayer = uniqueLayer(reopenedDocument, "__plan_bounds_debug__");
    var reopenedReport = {
      status: "pass",
      stage: "complete",
      inputAi: inputFile.fsName,
      outputAi: outputFile.fsName,
      saveCount: 1,
      reopened: true,
      canonicalTextFrameCount: config.canonicalNames.length,
      fixedEquipment: {
        layer: reopenedFixedLayer.name,
        visible: reopenedFixedLayer.visible,
        printable: reopenedFixedLayer.printable,
        pageItemCount: descendantPageItemCount(reopenedFixedLayer)
      },
      debugLayers: {
        textVisible: textBoundsLayer.visible,
        textPrintable: textBoundsLayer.printable,
        planVisible: planBoundsLayer.visible,
        planPrintable: planBoundsLayer.printable
      },
      lifeInformation: {
        name: sourceStyle(uniqueTextFrame(reopenedDocument, "school_names")),
        distance: sourceStyle(uniqueTextFrame(reopenedDocument, "school_distances"))
      },
      livingSlot: livingSlot
    };
    var detailFrame = uniqueTextFrame(reopenedDocument, "detail");
    reopenedReport.detail = {
      layerPath: layerPath(detailFrame),
      kind: String(detailFrame.kind),
      bounds: boundsRecord(detailFrame.geometricBounds)
    };
    reopenedDocument.close(SaveOptions.DONOTSAVECHANGES);
    reopenedDocument = null;
    reopenedReport.openDocumentsAfter = app.documents.length;
    writeJson(reportFile, reopenedReport);
  } catch (error) {
    if (reopenedDocument) {
      try { reopenedDocument.close(SaveOptions.DONOTSAVECHANGES); } catch (_) {}
    }
    if (documentRef) {
      try { documentRef.close(SaveOptions.DONOTSAVECHANGES); } catch (_) {}
    }
    try {
      writeJson(reportFile, {
        status: "fail",
        stage: stage,
        message: String(error.message || error),
        line: Number(error.line || 0),
        openDocumentsAfter: app.documents.length
      });
    } catch (_) {}
    throw error;
  } finally {
    try { app.userInteractionLevel = previousInteractionLevel; } catch (_) {}
  }
}(arguments));
