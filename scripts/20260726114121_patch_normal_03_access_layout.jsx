/* normal-03のAccess欄を、動的な徒歩分数と駅名の下端揃えへ変更する。 */
(function (invocationArguments) {
  if (typeof DialogModes === "undefined") { var DialogModes = { NO: 3 }; }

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
    if (!file.open("r")) throw new Error("設定を開けません: " + file.fsName);
    var value = parseJson(file.read());
    file.close();
    return value;
  }

  function writeJson(file, value) {
    file.encoding = "UTF-8";
    if (!file.open("w")) throw new Error("レポートを書けません: " + file.fsName);
    file.write(stringify(value));
    file.close();
  }

  function resolvePath(value, baseFolder) {
    var raw = String(value || "");
    if (/^(\/|[A-Za-z]:[\\\/])/.test(raw)) return raw;
    return baseFolder.fsName + "/" + raw.replace(/^\.\//, "");
  }

  function ensureParent(file) {
    if (!file.parent.exists && !file.parent.create()) {
      throw new Error("出力先を作成できません: " + file.parent.fsName);
    }
  }

  function boundsRecord(item) {
    var bounds = item.geometricBounds;
    return {
      left: Number(bounds[0]),
      top: Number(bounds[1]),
      right: Number(bounds[2]),
      bottom: Number(bounds[3])
    };
  }

  function collectLayerStates(layer, states) {
    states.push({
      layer: layer,
      visible: !!layer.visible,
      printable: !!layer.printable,
      locked: !!layer.locked
    });
    for (var index = 0; index < layer.layers.length; index++) {
      collectLayerStates(layer.layers[index], states);
    }
  }

  function unlockLayers(states) {
    for (var index = 0; index < states.length; index++) {
      try { states[index].layer.locked = false; } catch (_) {}
      try { states[index].layer.visible = true; } catch (_) {}
    }
  }

  function restoreLayers(states) {
    for (var index = states.length - 1; index >= 0; index--) {
      try { states[index].layer.printable = states[index].printable; } catch (_) {}
      try { states[index].layer.visible = states[index].visible; } catch (_) {}
      try { states[index].layer.locked = states[index].locked; } catch (_) {}
    }
  }

  function findRootLayer(documentRef, name) {
    var matches = [];
    for (var index = 0; index < documentRef.layers.length; index++) {
      if (String(documentRef.layers[index].name || "") === String(name)) {
        matches.push(documentRef.layers[index]);
      }
    }
    if (matches.length !== 1) {
      throw new Error("root layer count " + name + "=" + matches.length);
    }
    return matches[0];
  }

  function findNamedGroups(documentRef, name) {
    var matches = [];
    for (var index = 0; index < documentRef.groupItems.length; index++) {
      if (String(documentRef.groupItems[index].name || "") === String(name)) {
        matches.push(documentRef.groupItems[index]);
      }
    }
    return matches;
  }

  function findNamedTextFrames(documentRef, name) {
    var matches = [];
    for (var index = 0; index < documentRef.textFrames.length; index++) {
      if (String(documentRef.textFrames[index].name || "") === String(name)) {
        matches.push(documentRef.textFrames[index]);
      }
    }
    return matches;
  }

  function findDirectPath(layer, name) {
    var matches = [];
    for (var index = 0; index < layer.pathItems.length; index++) {
      var item = layer.pathItems[index];
      if (item.parent === layer && String(item.name || "") === String(name)) {
        matches.push(item);
      }
    }
    if (matches.length !== 1) {
      throw new Error("direct path count " + name + "=" + matches.length);
    }
    return matches[0];
  }

  function findNamedTextFrame(documentRef, name) {
    var matches = [];
    for (var index = 0; index < documentRef.textFrames.length; index++) {
      if (String(documentRef.textFrames[index].name || "") === String(name)) {
        matches.push(documentRef.textFrames[index]);
      }
    }
    if (matches.length !== 1) {
      throw new Error("TextFrame count " + name + "=" + matches.length);
    }
    return matches[0];
  }

  function replaceLogicalBound(layer, spec) {
    var oldPath = findDirectPath(layer, String(spec.name));
    var before = boundsRecord(oldPath);
    var note = String(oldPath.note || "normal-03 runtime logical bounds");
    oldPath.locked = false;
    oldPath.hidden = false;
    oldPath.remove();

    var replacement = layer.pathItems.rectangle(
      Number(spec.top),
      Number(spec.left),
      Number(spec.right) - Number(spec.left),
      Number(spec.top) - Number(spec.bottom)
    );
    replacement.name = String(spec.name);
    replacement.note = note;
    replacement.closed = true;
    replacement.clipping = false;
    replacement.guides = false;
    replacement.filled = false;
    replacement.stroked = false;
    replacement.opacity = 100;
    replacement.locked = false;
    replacement.hidden = false;
    return { before: before, after: boundsRecord(replacement) };
  }

  if (!invocationArguments || !invocationArguments.length) {
    throw new Error("設定ファイルのパスが必要です");
  }

  var configFile = new File(String(invocationArguments[0]));
  var config = readJson(configFile);
  var inputFile = new File(resolvePath(config.inputAi, configFile.parent));
  var outputFile = new File(resolvePath(config.outputAi, configFile.parent));
  var reportFile = new File(resolvePath(config.reportJson, configFile.parent));
  if (!inputFile.exists) throw new Error("入力AIがありません: " + inputFile.fsName);
  if (outputFile.exists) throw new Error("既存出力を上書きしません: " + outputFile.fsName);
  if (inputFile.fsName === outputFile.fsName) throw new Error("入力AIへの上書きを禁止します");
  ensureParent(outputFile);
  ensureParent(reportFile);

  var previousInteractionLevel = app.userInteractionLevel;
  var previousDialogs = app.displayDialogs;
  var documentRef = null;
  var layerStates = [];
  try {
    app.userInteractionLevel = UserInteractionLevel.DONTDISPLAYALERTS;
    app.displayDialogs = DialogModes.NO;
    documentRef = app.open(inputFile);

    for (var rootIndex = 0; rootIndex < documentRef.layers.length; rootIndex++) {
      collectLayerStates(documentRef.layers[rootIndex], layerStates);
    }
    unlockLayers(layerStates);

    var suffixName = String(config.staticSuffixGroupName);
    var prefixGroupName = config.staticPrefixGroupName ?
      String(config.staticPrefixGroupName) : "";
    var prefixTextFrameName = config.staticPrefixTextFrameName ?
      String(config.staticPrefixTextFrameName) : "";
    if (!prefixGroupName && !prefixTextFrameName) {
      throw new Error("fixed prefix target is missing");
    }
    if (prefixGroupName && prefixTextFrameName) {
      throw new Error("fixed prefix target must be either group or text frame");
    }
    var suffixGroups = findNamedGroups(documentRef, suffixName);
    var prefixItemsBefore = prefixGroupName ?
      findNamedGroups(documentRef, prefixGroupName) :
      findNamedTextFrames(documentRef, prefixTextFrameName);
    if (suffixGroups.length !== 1) {
      throw new Error("fixed suffix count " + suffixName + "=" + suffixGroups.length);
    }
    if (prefixItemsBefore.length !== 1) {
      throw new Error(
        "fixed prefix count " +
        (prefixGroupName || prefixTextFrameName) +
        "=" + prefixItemsBefore.length
      );
    }
    var suffixBefore = boundsRecord(suffixGroups[0]);
    suffixGroups[0].locked = false;
    suffixGroups[0].hidden = false;
    suffixGroups[0].remove();

    var textBoundsLayer = findRootLayer(documentRef, "__text_bounds_debug__");
    var logicalBoundChange = replaceLogicalBound(
      textBoundsLayer,
      config.walkingTimeLogicalBounds
    );
    var walkingTimeFrame = findNamedTextFrame(documentRef, "walking_time");
    var walkingTimeContentsBefore = String(walkingTimeFrame.contents || "");
    var walkingTimeTrackingBefore = Number(
      walkingTimeFrame.textRange.characters[0].characterAttributes.tracking
    );
    walkingTimeFrame.textRange.characterAttributes.tracking = Number(
      config.walkingTimeTracking
    );
    if (config.hasOwnProperty("walkingTimeSourceText")) {
      walkingTimeFrame.contents = String(config.walkingTimeSourceText);
      walkingTimeFrame.textRange.characterAttributes.tracking = Number(
        config.walkingTimeTracking
      );
      walkingTimeFrame.textRange.characterAttributes.baselineShift = 0;
      walkingTimeFrame.textRange.characters[1].characterAttributes.size =
        Number(config.walkingTimeSpaceFontSize);
      walkingTimeFrame.textRange.characters[2].characterAttributes.size =
        Number(config.walkingTimeSuffixFontSize);
      walkingTimeFrame.textRange.characters[2]
        .characterAttributes.baselineShift =
        Number(config.walkingTimeSuffixBaselineShift);
    }
    var walkingTimeTrackingAfter = Number(
      walkingTimeFrame.textRange.characters[0].characterAttributes.tracking
    );
    var suffixCountAfter = findNamedGroups(documentRef, suffixName).length;
    var prefixCountAfter = prefixGroupName ?
      findNamedGroups(documentRef, prefixGroupName).length :
      findNamedTextFrames(documentRef, prefixTextFrameName).length;
    if (suffixCountAfter !== 0) {
      throw new Error("fixed suffix remains count=" + suffixCountAfter);
    }
    if (prefixCountAfter !== 1) {
      throw new Error("fixed prefix changed count=" + prefixCountAfter);
    }

    restoreLayers(layerStates);
    var saveOptions = new IllustratorSaveOptions();
    saveOptions.pdfCompatible = true;
    saveOptions.compressed = true;
    documentRef.saveAs(outputFile, saveOptions);

    writeJson(reportFile, {
      status: "pass",
      inputAi: inputFile.fsName,
      outputAi: outputFile.fsName,
      staticWalkPrefixCountBefore: prefixItemsBefore.length,
      staticWalkPrefixCountAfter: prefixCountAfter,
      staticWalkSuffixCountBefore: suffixGroups.length,
      staticWalkSuffixCountAfter: suffixCountAfter,
      staticWalkSuffixBoundsBefore: suffixBefore,
      walkingTimeLogicalBounds: logicalBoundChange,
      walkingTimeContentsBefore: walkingTimeContentsBefore,
      walkingTimeContentsAfter: String(walkingTimeFrame.contents || ""),
      walkingTimeTrackingBefore: walkingTimeTrackingBefore,
      walkingTimeTrackingAfter: walkingTimeTrackingAfter,
      walkingTimeSuffixBaselineShift: Number(
        walkingTimeFrame.textRange.characters[
          walkingTimeFrame.textRange.characters.length - 1
        ].characterAttributes.baselineShift
      ),
      dividerLeftPt: Number(config.accessDividerLeftPt),
      dividerClearancePt:
        Number(config.accessDividerLeftPt) -
        Number(logicalBoundChange.after.right)
    });

    documentRef.close(SaveOptions.DONOTSAVECHANGES);
    documentRef = null;
    return "normal-03 access layout patch=pass output=" + outputFile.fsName;
  } finally {
    if (documentRef) {
      try { documentRef.close(SaveOptions.DONOTSAVECHANGES); } catch (_) {}
    }
    app.userInteractionLevel = previousInteractionLevel;
    app.displayDialogs = previousDialogs;
  }
}(arguments));
