/*
 * gracevista-2 2026.07.29.4を失敗済みimmutable 2026.07.29.3から新規生成する。
 * 入力AIは保存せず、new_replaceの2 componentを92%へ縮小し、
 * flooring slotだけを固定frame内の非衝突中心へ移動する。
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

  function layerPathForLayer(layer) {
    var names = [];
    var current = layer;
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

  function collectLayers(container, output) {
    for (var index = 0; index < container.layers.length; index++) {
      var layer = container.layers[index];
      output.push(layer);
      collectLayers(layer, output);
    }
  }

  function findUniqueLayer(documentRef, expectedLayerPath) {
    var layers = [];
    var matches = [];
    collectLayers(documentRef, layers);
    for (var index = 0; index < layers.length; index++) {
      if (layerPathForLayer(layers[index]) === expectedLayerPath) {
        matches.push(layers[index]);
      }
    }
    if (matches.length !== 1) {
      throw new Error(
        "Expected one layer " + expectedLayerPath + ", found " + matches.length
      );
    }
    return matches[0];
  }

  function unlockLayerHierarchy(item) {
    var states = [];
    var current = item.typename === "Layer" ? item : item.parent;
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

  function layerVisibleBounds(layer) {
    var bounds = null;
    for (var index = 0; index < layer.pageItems.length; index++) {
      var itemBounds = layer.pageItems[index].visibleBounds;
      if (!bounds) {
        bounds = [
          Number(itemBounds[0]),
          Number(itemBounds[1]),
          Number(itemBounds[2]),
          Number(itemBounds[3])
        ];
      } else {
        bounds[0] = Math.min(bounds[0], Number(itemBounds[0]));
        bounds[1] = Math.max(bounds[1], Number(itemBounds[1]));
        bounds[2] = Math.max(bounds[2], Number(itemBounds[2]));
        bounds[3] = Math.min(bounds[3], Number(itemBounds[3]));
      }
    }
    if (!bounds) throw new Error("Component layer has no page items: " + layer.name);
    return bounds;
  }

  function scaleComponentLayer(layer, scalePercent) {
    var layerStates = unlockLayerHierarchy(layer);
    var beforeBounds = layerVisibleBounds(layer);
    var origin = {
      x: (beforeBounds[0] + beforeBounds[2]) / 2,
      y: (beforeBounds[1] + beforeBounds[3]) / 2
    };
    var directItems = [];
    for (var index = 0; index < layer.pageItems.length; index++) {
      var pageItem = layer.pageItems[index];
      if (pageItem.parent === layer) directItems.push(pageItem);
    }
    if (!directItems.length) {
      throw new Error("Component layer has no direct page items: " + layer.name);
    }
    var scale = Number(scalePercent) / 100;
    for (var itemIndex = 0; itemIndex < directItems.length; itemIndex++) {
      var item = directItems[itemIndex];
      try { item.locked = false; } catch (_) {}
      var beforeCenter = center(item);
      item.resize(
        scalePercent,
        scalePercent,
        true,
        true,
        true,
        true,
        scalePercent,
        Transformation.CENTER
      );
      var afterCenter = center(item);
      var targetCenter = {
        x: origin.x + (beforeCenter.x - origin.x) * scale,
        y: origin.y + (beforeCenter.y - origin.y) * scale
      };
      item.translate(
        targetCenter.x - afterCenter.x,
        targetCenter.y - afterCenter.y
      );
    }
    var afterBounds = layerVisibleBounds(layer);
    restoreLayerHierarchy(layerStates);
    return {
      layerPath: layerPathForLayer(layer),
      scalePercent: scalePercent,
      directItemCount: directItems.length,
      before: {
        width: roundNumber(beforeBounds[2] - beforeBounds[0]),
        height: roundNumber(beforeBounds[1] - beforeBounds[3])
      },
      after: {
        width: roundNumber(afterBounds[2] - afterBounds[0]),
        height: roundNumber(afterBounds[1] - afterBounds[3])
      }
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
  try {
    app.userInteractionLevel = UserInteractionLevel.DONTDISPLAYALERTS;
    documentRef = app.open(inputFile);
    var expectedLayerPath = "__equipment_slots__/new_replace";
    var moves = [];
    moves.push(moveToCenter(
      findUniquePathItem(documentRef, "new_replace.item.02", expectedLayerPath),
      {x: 745.496, y: -380.5}
    ));
    var scales = [];
    scales.push(scaleComponentLayer(
      findUniqueLayer(
        documentRef,
        "__equipment_library__/new_replace/all_wallpaper"
      ),
      92
    ));
    scales.push(scaleComponentLayer(
      findUniqueLayer(
        documentRef,
        "__equipment_library__/new_replace/flooring"
      ),
      92
    ));
    saveAi(documentRef, outputFile);
    writeJson(reportFile, {
      status: "pass",
      inputAi: inputFile.fsName,
      outputAi: outputFile.fsName,
      inputSaved: false,
      operation: "scale two components and move exact-named flooring slot",
      slotMoves: moves,
      componentScales: scales
    });
    documentRef.close(SaveOptions.DONOTSAVECHANGES);
    documentRef = null;
    return reportFile.fsName;
  } finally {
    if (documentRef) {
      try { documentRef.close(SaveOptions.DONOTSAVECHANGES); } catch (_) {}
    }
    try { app.userInteractionLevel = previousLevel; } catch (_) {}
  }
}(arguments));
