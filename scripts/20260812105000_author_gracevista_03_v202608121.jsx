#target illustrator

/*
 * gracevista-3 2026.08.12.1を、視覚評価済みの文字契約で一度だけ保存する。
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

  function uniqueTextFrame(documentRef, name) {
    var matchCount = 0;
    var matchIndex = -1;
    for (var index = 0; index < documentRef.textFrames.length; index += 1) {
      try {
        var frame = documentRef.textFrames[index];
        if (String(frame.name || "") === name) {
          matchCount += 1;
          matchIndex = index;
        }
      } catch (_) {}
    }
    if (matchCount !== 1) {
      throw new Error(name + " TextFrameは1件必要です: " + matchCount);
    }
    return documentRef.textFrames[matchIndex];
  }

  function uniqueLogicalBound(documentRef, name) {
    var matchCount = 0;
    var matchIndex = -1;
    for (var index = 0; index < documentRef.pathItems.length; index += 1) {
      try {
        var path = documentRef.pathItems[index];
        if (
          String(path.name || "") === name &&
          layerPath(path) === "__text_bounds_debug__"
        ) {
          matchCount += 1;
          matchIndex = index;
        }
      } catch (_) {}
    }
    if (matchCount !== 1) {
      throw new Error(name + " logical boundは1件必要です: " + matchCount);
    }
    return documentRef.pathItems[matchIndex];
  }

  function setLogicalBounds(path, bounds) {
    var ancestors = [];
    var current = path.parent;
    while (current && current.typename !== "Document") {
      ancestors.push({
        item: current,
        locked: current.locked,
        visible: current.visible
      });
      try { current.locked = false; } catch (_) {}
      try { current.visible = true; } catch (_) {}
      current = current.parent;
    }
    var pathLocked = path.locked;
    var pathHidden = path.hidden;
    try { path.locked = false; } catch (_) {}
    try { path.hidden = false; } catch (_) {}
    path.left = Number(bounds.left);
    path.top = Number(bounds.top);
    path.width = Number(bounds.right) - Number(bounds.left);
    path.height = Number(bounds.top) - Number(bounds.bottom);
    try { path.locked = pathLocked; } catch (_) {}
    try { path.hidden = pathHidden; } catch (_) {}
    for (var index = ancestors.length - 1; index >= 0; index -= 1) {
      try { ancestors[index].item.locked = ancestors[index].locked; } catch (_) {}
      try { ancestors[index].item.visible = ancestors[index].visible; } catch (_) {}
    }
  }

  function setFont(frame, postScriptName) {
    frame.textRange.characterAttributes.textFont = app.textFonts.getByName(postScriptName);
  }

  function sourceStyle(frame) {
    var characterAttributes = frame.textRange.characterAttributes;
    return {
      postScriptName: String(characterAttributes.textFont.name),
      fontSize: roundNumber(characterAttributes.size),
      leading: roundNumber(characterAttributes.leading),
      horizontalScale: roundNumber(characterAttributes.horizontalScale),
      verticalScale: roundNumber(characterAttributes.verticalScale),
      baselineShift: roundNumber(characterAttributes.baselineShift),
      orientation: String(frame.orientation),
      layerPath: layerPath(frame)
    };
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
  var canonicalNames = config.canonicalNames;
  var logicalBounds = config.logicalBounds;
  var previousInteractionLevel = app.userInteractionLevel;
  var documentRef = null;
  var reopenedDocument = null;
  var stage = "preflight";

  if (!inputFile.exists) throw new Error("入力AIがありません: " + inputFile.fsName);
  if (outputFile.exists) throw new Error("出力AIを上書きしません: " + outputFile.fsName);
  if (reportFile.exists) throw new Error("既存証跡を上書きしません: " + reportFile.fsName);

  try {
    app.userInteractionLevel = UserInteractionLevel.DONTDISPLAYALERTS;
    stage = "open-input";
    documentRef = app.open(inputFile);

    stage = "resolve-contract";
    for (var nameIndex = 0; nameIndex < canonicalNames.length; nameIndex += 1) {
      uniqueTextFrame(documentRef, String(canonicalNames[nameIndex]));
    }

    stage = "apply-logical-bounds";
    for (var boundName in logicalBounds) {
      if (!logicalBounds.hasOwnProperty(boundName)) continue;
      setLogicalBounds(
        uniqueLogicalBound(documentRef, boundName),
        logicalBounds[boundName]
      );
    }

    stage = "apply-source-styles";
    stage = "save-once";
    saveCandidate(documentRef, outputFile);
    documentRef.close(SaveOptions.DONOTSAVECHANGES);
    documentRef = null;

    stage = "reopen-audit";
    reopenedDocument = app.open(outputFile);
    var reopenedBounds = {};
    var reopenedStyles = {};
    for (var reopenIndex = 0; reopenIndex < canonicalNames.length; reopenIndex += 1) {
      var canonicalName = String(canonicalNames[reopenIndex]);
      uniqueTextFrame(reopenedDocument, canonicalName);
    }
    for (var reopenedBoundName in logicalBounds) {
      if (!logicalBounds.hasOwnProperty(reopenedBoundName)) continue;
      reopenedBounds[reopenedBoundName] = boundsRecord(
        uniqueLogicalBound(reopenedDocument, reopenedBoundName).geometricBounds
      );
    }
    reopenedStyles.life_information_name = sourceStyle(
      uniqueTextFrame(reopenedDocument, "life_information_name")
    );
    reopenedStyles.life_information_distance = sourceStyle(
      uniqueTextFrame(reopenedDocument, "life_information_distance")
    );
    reopenedStyles.room_name = sourceStyle(
      uniqueTextFrame(reopenedDocument, "room_name")
    );
    reopenedDocument.close(SaveOptions.DONOTSAVECHANGES);
    reopenedDocument = null;

    writeJson(reportFile, {
      status: "pass",
      stage: "complete",
      inputAi: inputFile.fsName,
      outputAi: outputFile.fsName,
      saveCount: 1,
      reopened: true,
      canonicalTextFrameCount: canonicalNames.length,
      logicalBounds: reopenedBounds,
      sourceStyles: reopenedStyles,
      openDocumentsAfter: app.documents.length
    });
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
