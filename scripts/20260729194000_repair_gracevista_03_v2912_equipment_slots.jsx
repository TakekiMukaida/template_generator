/*
 * gracevista-3 2026.07.29.12を失敗済みimmutable 2026.07.29.11から新規生成する。
 * 入力AIは保存せず、new_replaceの2 item slotだけを衝突しない中心へ移動する。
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

  function layerPath(item) {
    var names = [];
    var current = item.parent;
    while (current && current.typename !== "Document") {
      if (current.typename === "Layer") names.unshift(String(current.name || ""));
      current = current.parent;
    }
    return names.join("/");
  }

  function center(item) {
    var bounds = item.geometricBounds;
    return {
      x: (Number(bounds[0]) + Number(bounds[2])) / 2,
      y: (Number(bounds[1]) + Number(bounds[3])) / 2
    };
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
    var current = item.parent;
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

  function moveToCenter(item, targetCenter) {
    var layerStates = unlockLayerHierarchy(item);
    try { item.locked = false; } catch (_) {}
    var before = center(item);
    item.translate(
      Number(targetCenter.x) - before.x,
      Number(targetCenter.y) - before.y
    );
    var after = center(item);
    if (
      Math.abs(after.x - Number(targetCenter.x)) > 0.01 ||
      Math.abs(after.y - Number(targetCenter.y)) > 0.01
    ) {
      throw new Error("Slot center move failed: " + String(item.name || ""));
    }
    restoreLayerHierarchy(layerStates);
    return {
      name: String(item.name || ""),
      before: {x: roundNumber(before.x), y: roundNumber(before.y)},
      after: {x: roundNumber(after.x), y: roundNumber(after.y)}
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
  var outputFile = new File(resolvePath(config.outputAi, configFile.parent));
  var reportFile = new File(resolvePath(config.reportJson, configFile.parent));
  if (!inputFile.exists) throw new Error("Input AI not found: " + inputFile.fsName);
  if (outputFile.exists) {
    throw new Error("Refusing to overwrite output AI: " + outputFile.fsName);
  }

  var previousLevel = app.userInteractionLevel;
  var documentRef = null;
  var reopenedDocument = null;
  try {
    app.userInteractionLevel = UserInteractionLevel.DONTDISPLAYALERTS;
    documentRef = app.open(inputFile);
    var expectedLayerPath = "__equipment_slots__/new_replace";
    var moves = [];
    moves.push(moveToCenter(
      findUniquePathItem(documentRef, "new_replace.item.01", expectedLayerPath),
      {x: 720.693, y: -425.074}
    ));
    moves.push(moveToCenter(
      findUniquePathItem(documentRef, "new_replace.item.02", expectedLayerPath),
      {x: 719.55, y: -456.012}
    ));
    saveAi(documentRef, outputFile);
    documentRef.close(SaveOptions.DONOTSAVECHANGES);
    documentRef = null;
    $.sleep(1000);
    reopenedDocument = app.open(outputFile);
    var reopenItem01 = findUniquePathItem(
      reopenedDocument,
      "new_replace.item.01",
      expectedLayerPath
    );
    var reopenItem02 = findUniquePathItem(
      reopenedDocument,
      "new_replace.item.02",
      expectedLayerPath
    );
    var reopenCenters = {
      item01: center(reopenItem01),
      item02: center(reopenItem02)
    };
    if (
      Math.abs(reopenCenters.item01.x - 720.693) > 0.01 ||
      Math.abs(reopenCenters.item01.y - -425.074) > 0.01 ||
      Math.abs(reopenCenters.item02.x - 719.55) > 0.01 ||
      Math.abs(reopenCenters.item02.y - -456.012) > 0.01
    ) {
      throw new Error("Slot centers changed after reopen");
    }
    writeJson(reportFile, {
      status: "pass",
      inputAi: inputFile.fsName,
      outputAi: outputFile.fsName,
      inputSaved: false,
      operation: "move two exact-named new_replace slots",
      slotMoves: moves,
      saveCount: 1,
      reopened: true,
      reopenCenters: {
        item01: {
          x: roundNumber(reopenCenters.item01.x),
          y: roundNumber(reopenCenters.item01.y)
        },
        item02: {
          x: roundNumber(reopenCenters.item02.x),
          y: roundNumber(reopenCenters.item02.y)
        }
      }
    });
    reopenedDocument.close(SaveOptions.DONOTSAVECHANGES);
    reopenedDocument = null;
    return reportFile.fsName;
  } finally {
    if (documentRef) {
      try { documentRef.close(SaveOptions.DONOTSAVECHANGES); } catch (_) {}
    }
    if (reopenedDocument) {
      try { reopenedDocument.close(SaveOptions.DONOTSAVECHANGES); } catch (_) {}
    }
    try { app.userInteractionLevel = previousLevel; } catch (_) {}
  }
}(arguments));
