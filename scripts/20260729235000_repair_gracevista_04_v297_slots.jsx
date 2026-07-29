/*
 * gracevista-4 v2026.07.29.7:
 * hidden equipment slotsのall_wallpaper/flooring衝突だけを解消してsave-onceする。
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
      var items = [];
      for (var index = 0; index < value.length; index++) {
        items.push(stringify(value[index]));
      }
      return "[" + items.join(",") + "]";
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
    if (!file.open("r")) throw new Error("Cannot read config");
    var value = parseJson(file.read());
    file.close();
    return value;
  }
  function writeJson(file, value) {
    if (!file.parent.exists && !file.parent.create()) {
      throw new Error("Cannot create report folder");
    }
    file.encoding = "UTF-8";
    if (!file.open("w")) throw new Error("Cannot write report");
    file.write(stringify(value));
    file.close();
  }
  function round(value) {
    return Math.round(Number(value) * 1000) / 1000;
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
  function findUniquePath(documentRef, name, expectedLayerPath) {
    var matches = [];
    for (var index = 0; index < documentRef.pathItems.length; index++) {
      var item = documentRef.pathItems[index];
      if (
        String(item.name || "") === name &&
        layerPath(item) === expectedLayerPath
      ) matches.push(item);
    }
    if (matches.length !== 1) {
      throw new Error("Expected one slot " + expectedLayerPath + "/" + name +
        ", found " + matches.length);
    }
    return matches[0];
  }
  function findUniqueTopLayer(documentRef, name) {
    var matches = [];
    for (var index = 0; index < documentRef.layers.length; index++) {
      if (String(documentRef.layers[index].name || "") === name) {
        matches.push(documentRef.layers[index]);
      }
    }
    if (matches.length !== 1) {
      throw new Error("Expected one top layer " + name + ", found " + matches.length);
    }
    return matches[0];
  }
  function center(item) {
    var bounds = item.geometricBounds;
    return {
      x: round((Number(bounds[0]) + Number(bounds[2])) / 2),
      y: round((Number(bounds[1]) + Number(bounds[3])) / 2)
    };
  }
  function near(actual, expected) {
    return Math.abs(Number(actual) - Number(expected)) <= 0.01;
  }
  function moveSlot(documentRef, move) {
    var path = findUniquePath(
      documentRef,
      String(move.name),
      "__equipment_slots__/new_replace"
    );
    var before = center(path);
    if (!near(before.x, move.expectedCenterX)) {
      throw new Error(
        "Unexpected source center for " + move.name + ": " + before.x
      );
    }
    if (
      move.expectedCenterY !== undefined &&
      !near(before.y, move.expectedCenterY)
    ) {
      throw new Error(
        "Unexpected source center Y for " + move.name + ": " + before.y
      );
    }
    var targetY =
      move.targetCenterY === undefined ? before.y : Number(move.targetCenterY);
    path.locked = false;
    path.hidden = false;
    path.translate(
      Number(move.targetCenterX) - before.x,
      targetY - before.y
    );
    var after = center(path);
    if (!near(after.x, move.targetCenterX) || !near(after.y, targetY)) {
      throw new Error("Slot move did not reach target for " + move.name);
    }
    return {name: String(move.name), before: before, after: after};
  }
  function saveAi(documentRef, outputFile) {
    if (outputFile.exists) throw new Error("Refusing to overwrite output AI");
    if (!outputFile.parent.exists && !outputFile.parent.create()) {
      throw new Error("Cannot create output folder");
    }
    var options = new IllustratorSaveOptions();
    options.pdfCompatible = true;
    options.compressed = true;
    try { options.embedICCProfile = true; } catch (_) {}
    documentRef.saveAs(outputFile, options);
  }

  if (!invocationArguments || !invocationArguments.length) {
    throw new Error("Config required");
  }
  var config = readJson(new File(String(invocationArguments[0])));
  var inputFile = new File(String(config.inputAi));
  var outputFile = new File(String(config.outputAi));
  var reportFile = new File(String(config.reportJson));
  var documentRef = null;
  var reopenedDocument = null;
  var previousLevel = app.userInteractionLevel;
  try {
    app.userInteractionLevel = UserInteractionLevel.DONTDISPLAYALERTS;
    documentRef = app.open(inputFile);
    var slotsLayer = findUniqueTopLayer(documentRef, "__equipment_slots__");
    slotsLayer.locked = false;
    slotsLayer.visible = true;
    var moved = [];
    for (var moveIndex = 0; moveIndex < config.moves.length; moveIndex++) {
      moved.push(moveSlot(documentRef, config.moves[moveIndex]));
    }
    slotsLayer.visible = false;
    slotsLayer.printable = false;
    saveAi(documentRef, outputFile);
    documentRef.close(SaveOptions.DONOTSAVECHANGES);
    documentRef = null;
    $.sleep(1500);

    reopenedDocument = app.open(outputFile);
    var verified = [];
    for (var verifyIndex = 0; verifyIndex < config.moves.length; verifyIndex++) {
      var move = config.moves[verifyIndex];
      var verifiedPath = findUniquePath(
        reopenedDocument,
        String(move.name),
        "__equipment_slots__/new_replace"
      );
      var verifiedCenter = center(verifiedPath);
      var expectedY =
        move.targetCenterY === undefined ?
          verifiedCenter.y :
          Number(move.targetCenterY);
      if (
        !near(verifiedCenter.x, move.targetCenterX) ||
        !near(verifiedCenter.y, expectedY)
      ) {
        throw new Error("Reopen verification failed for " + move.name);
      }
      verified.push({name: String(move.name), center: verifiedCenter});
    }
    var reopenedSlotsLayer =
      findUniqueTopLayer(reopenedDocument, "__equipment_slots__");
    if (reopenedSlotsLayer.visible || reopenedSlotsLayer.printable) {
      throw new Error("Equipment slots layer visibility changed");
    }
    writeJson(reportFile, {
      schemaVersion: 1,
      status: "pass",
      inputAi: inputFile.fsName,
      outputAi: outputFile.fsName,
      saveCount: 1,
      reopened: true,
      intentionalAiContentChange: true,
      changeScope: "two hidden new_replace equipment slot centers",
      moved: moved,
      verifiedAfterReopen: verified,
      artboardCount: reopenedDocument.artboards.length,
      textFrameCount: reopenedDocument.textFrames.length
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
