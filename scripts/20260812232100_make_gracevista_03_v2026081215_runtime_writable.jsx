#target illustrator

/*
 * 元AIレイアウトを変えず、実行時に更新する写真・間取りの配置先だけを編集可能にする。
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

  function findNamedPageItems(documentRef, name) {
    var matches = [];
    for (var index = 0; index < documentRef.pageItems.length; index += 1) {
      try {
        if (String(documentRef.pageItems[index].name || "") === name) {
          matches.push(documentRef.pageItems[index]);
        }
      } catch (_) {}
    }
    return matches;
  }

  function uniqueNamedPageItem(documentRef, name) {
    var matches = findNamedPageItems(documentRef, name);
    if (matches.length !== 1) {
      throw new Error(name + " PageItemは1件必要です: " + matches.length);
    }
    return matches[0];
  }

  function setUnlockedVisible(item) {
    var current = item;
    while (current && current.typename !== "Document") {
      try { current.locked = false; } catch (_) {}
      try { current.hidden = false; } catch (_) {}
      try { current.visible = true; } catch (_) {}
      current = current.parent;
    }
  }

  function makePhotoSlotWritable(documentRef) {
    var group = uniqueNamedPageItem(documentRef, "img_living");
    var placeholder = uniqueNamedPageItem(documentRef, "img_living__placeholder");
    var clip = uniqueNamedPageItem(documentRef, "img_living__clip");
    setUnlockedVisible(group);
    setUnlockedVisible(placeholder);
    setUnlockedVisible(clip);
    return {
      name: String(group.name),
      locked: Boolean(group.locked),
      placeholderLocked: Boolean(placeholder.locked),
      clipLocked: Boolean(clip.locked)
    };
  }

  function makePlanDestinationWritable(documentRef) {
    var layer = uniqueLayer(documentRef, "図面");
    layer.locked = false;
    layer.visible = true;
    layer.printable = true;
    for (var index = 0; index < layer.pageItems.length; index += 1) {
      setUnlockedVisible(layer.pageItems[index]);
    }
    return {
      layer: String(layer.name),
      locked: Boolean(layer.locked),
      visible: Boolean(layer.visible),
      printable: Boolean(layer.printable)
    };
  }

  function selectWritableRuntimeLayer(documentRef) {
    var layer = documentRef.layers.add();
    layer.name = "__runtime_placement__";
    layer.locked = false;
    layer.visible = true;
    layer.printable = true;
    documentRef.activeLayer = layer;
    return String(documentRef.activeLayer.name || "");
  }

  function saveCandidate(documentRef, outputFile) {
    var options = new IllustratorSaveOptions();
    options.pdfCompatible = true;
    options.compressed = true;
    try { options.embedICCProfile = true; } catch (_) {}
    documentRef.saveAs(outputFile, options);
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
    stage = "open-predecessor-copy";
    documentRef = app.open(inputFile);
    stage = "make-photo-slot-writable";
    makePhotoSlotWritable(documentRef);
    stage = "make-plan-destination-writable";
    makePlanDestinationWritable(documentRef);
    stage = "select-writable-runtime-layer";
    selectWritableRuntimeLayer(documentRef);
    stage = "save-once";
    saveCandidate(documentRef, outputFile);
    documentRef.close(SaveOptions.DONOTSAVECHANGES);
    documentRef = null;

    stage = "reopen-audit";
    reopenedDocument = app.open(outputFile);
    var report = {
      status: "pass",
      stage: "complete",
      saveCount: 1,
      reopened: true,
      photoSlot: makePhotoSlotWritable(reopenedDocument),
      planDestination: makePlanDestinationWritable(reopenedDocument),
      activeLayer: String(reopenedDocument.activeLayer.name || "")
    };
    reopenedDocument.close(SaveOptions.DONOTSAVECHANGES);
    reopenedDocument = null;
    report.openDocumentsAfter = app.documents.length;
    writeJson(reportFile, report);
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
