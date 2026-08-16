(function (scriptArguments) {
  function readText(file) {
    file.encoding = "UTF-8";
    if (!file.open("r")) throw new Error("Cannot open JSON: " + file.fsName);
    var text = file.read();
    file.close();
    return text;
  }

  function writeText(file, text) {
    file.encoding = "UTF-8";
    if (!file.open("w")) throw new Error("Cannot write JSON: " + file.fsName);
    file.write(text);
    file.close();
  }

  function parseJson(text) {
    return eval("(" + text + ")");
  }

  function escapeJsonString(value) {
    return String(value)
      .replace(/\\/g, "\\\\")
      .replace(/\"/g, "\\\"")
      .replace(/\r/g, "\\r")
      .replace(/\n/g, "\\n")
      .replace(/\t/g, "\\t");
  }

  function stringifyJson(value) {
    if (value === null) return "null";
    if (typeof value === "string") return "\"" + escapeJsonString(value) + "\"";
    if (typeof value === "number" || typeof value === "boolean") return String(value);
    if (value instanceof Array) {
      var arrayParts = [];
      for (var arrayIndex = 0; arrayIndex < value.length; arrayIndex += 1) {
        arrayParts.push(stringifyJson(value[arrayIndex]));
      }
      return "[" + arrayParts.join(",") + "]";
    }
    var objectParts = [];
    for (var key in value) {
      if (!value.hasOwnProperty(key)) continue;
      objectParts.push("\"" + escapeJsonString(key) + "\":" + stringifyJson(value[key]));
    }
    return "{" + objectParts.join(",") + "}";
  }

  function unlockLayers(layers, states) {
    for (var index = 0; index < layers.length; index += 1) {
      var layer = layers[index];
      states.push({ layer: layer, locked: layer.locked, visible: layer.visible });
      layer.locked = false;
      layer.visible = true;
      unlockLayers(layer.layers, states);
    }
  }

  function restoreLayers(states) {
    for (var index = states.length - 1; index >= 0; index -= 1) {
      states[index].layer.visible = states[index].visible;
      states[index].layer.locked = states[index].locked;
    }
  }

  function findOrCreateRootLayer(documentRef, name) {
    for (var index = 0; index < documentRef.layers.length; index += 1) {
      if (String(documentRef.layers[index].name || "") === name) {
        return documentRef.layers[index];
      }
    }
    var layer = documentRef.layers.add();
    layer.name = name;
    return layer;
  }

  function layerPath(item) {
    var names = [];
    var current = item.parent;
    while (current) {
      var typeName = String(current.typename || "");
      if (typeName === "Layer") names.unshift(String(current.name || ""));
      if (typeName === "Document") break;
      current = current.parent;
    }
    return names.join("/");
  }

  function waitUntilReady(documentRef) {
    for (var attempt = 0; attempt < 30; attempt += 1) {
      try {
        var count = documentRef.pageItems.length;
        app.activeDocument = documentRef;
        if (count >= 0) return;
      } catch (_) {}
      $.sleep(200);
    }
    throw new Error("Illustrator document did not become ready");
  }

  function collectNamedItems(documentRef, name) {
    var textFrames = [];
    var paths = [];
    for (var textIndex = 0; textIndex < documentRef.textFrames.length; textIndex += 1) {
      var frame = null;
      try { frame = documentRef.textFrames[textIndex]; } catch (_) { continue; }
      try {
        if (String(frame.name || "") === name) textFrames.push(frame);
      } catch (_) {}
    }
    if (textFrames.length === 0) {
      try {
        var exactFrame = documentRef.textFrames.getByName(name);
        if (exactFrame && String(exactFrame.name || "") === name) textFrames.push(exactFrame);
      } catch (_) {}
    }
    for (var pathIndex = 0; pathIndex < documentRef.pathItems.length; pathIndex += 1) {
      var path = null;
      try { path = documentRef.pathItems[pathIndex]; } catch (_) { continue; }
      try {
        if (String(path.name || "") === name) paths.push(path);
      } catch (_) {}
    }
    if (paths.length === 0) {
      try {
        var exactPath = documentRef.pathItems.getByName(name);
        if (exactPath && String(exactPath.name || "") === name) paths.push(exactPath);
      } catch (_) {}
    }
    return { textFrames: textFrames, paths: paths };
  }

  function assertExactPair(documentRef, name) {
    var items = collectNamedItems(documentRef, name);
    if (items.textFrames.length !== 1 || items.paths.length !== 1) {
      throw new Error(
        "Expected one TextFrame and one PathItem for " + name +
        ", found text=" + items.textFrames.length +
        " path=" + items.paths.length
      );
    }
    return items;
  }

  function assertMissing(documentRef, name) {
    var items = collectNamedItems(documentRef, name);
    if (items.textFrames.length || items.paths.length) {
      throw new Error("Expected no remaining item named " + name);
    }
  }

  function run(config) {
    if (app.documents.length !== 0) {
      throw new Error("Refusing to repair while Illustrator documents are open");
    }
    var inputFile = new File(config.inputAi);
    if (!inputFile.exists) throw new Error("Input AI is missing: " + inputFile.fsName);
    var documentRef = app.open(inputFile);
    waitUntilReady(documentRef);
    var layerStates = [];
    var report = {
      schemaVersion: 1,
      status: "fail",
      inputAi: inputFile.fsName,
      renames: [],
      removals: [],
      protectedBackgroundMoves: [],
      savedAndReopened: false,
      stage: "open",
      issues: []
    };
    try {
      if (config.verifyOnly === true) {
        report.stage = "verify_only";
        for (var existingRenameIndex = 0; existingRenameIndex < config.renames.length; existingRenameIndex += 1) {
          var existingRename = config.renames[existingRenameIndex];
          assertMissing(documentRef, existingRename.from);
          assertExactPair(documentRef, existingRename.to);
          report.renames.push({ from: existingRename.from, to: existingRename.to });
        }
        for (var existingRemovalIndex = 0; existingRemovalIndex < config.fixedTextRemovals.length; existingRemovalIndex += 1) {
          var existingRemoval = config.fixedTextRemovals[existingRemovalIndex];
          assertMissing(documentRef, existingRemoval.from);
          var existingFixedItems = collectNamedItems(documentRef, existingRemoval.fixedName);
          if (existingFixedItems.textFrames.length !== 1 || existingFixedItems.paths.length !== 0) {
            throw new Error("Fixed text verification failed: " + existingRemoval.fixedName);
          }
          report.removals.push({ from: existingRemoval.from, fixedName: existingRemoval.fixedName });
        }
        var existingMoves = config.protectedBackgroundMoves || [];
        for (var existingMoveIndex = 0; existingMoveIndex < existingMoves.length; existingMoveIndex += 1) {
          var existingMove = existingMoves[existingMoveIndex];
          var existingMoveItems = collectNamedItems(documentRef, existingMove.name);
          if (existingMoveItems.textFrames.length !== 1 || existingMoveItems.paths.length !== 0) {
            throw new Error("Protected fixed text verification failed: " + existingMove.name);
          }
          if (layerPath(existingMoveItems.textFrames[0]) !== existingMove.layer) {
            throw new Error("Protected fixed text layer mismatch: " + existingMove.name);
          }
          report.protectedBackgroundMoves.push(existingMove);
        }
        report.savedAndReopened = true;
        report.status = "pass";
        return report.status;
      }

      report.stage = "unlock";
      unlockLayers(documentRef.layers, layerStates);
      report.stage = "rename";
      for (var renameIndex = 0; renameIndex < config.renames.length; renameIndex += 1) {
        var rename = config.renames[renameIndex];
        var pair = collectNamedItems(documentRef, rename.from);
        var existingPair = collectNamedItems(documentRef, rename.to);
        if (
          pair.textFrames.length + existingPair.textFrames.length !== 1
          || pair.paths.length + existingPair.paths.length !== 1
        ) {
          throw new Error(
            "Expected one split-safe TextFrame and PathItem for " + rename.from +
            " -> " + rename.to +
            ", old text=" + pair.textFrames.length +
            " path=" + pair.paths.length +
            ", new text=" + existingPair.textFrames.length +
            " path=" + existingPair.paths.length
          );
        }
        if (pair.paths.length === 1) pair.paths[0].name = rename.to;
        // Area-text paths can reset the owning TextFrame name. Rename the
        // PathItem first, then make the TextFrame name the final mutation.
        if (pair.textFrames.length === 1) {
          pair.textFrames[0].name = rename.to;
          // Illustrator does not always dirty an area-text frame when only
          // its name changes. Persist a harmless note with the contract name
          // so the rename survives save/reopen.
          pair.textFrames[0].note = "auto-flyer runtime target: " + rename.to;
        }
        report.renames.push({ from: rename.from, to: rename.to });
      }
      for (var removalIndex = 0; removalIndex < config.fixedTextRemovals.length; removalIndex += 1) {
        var removal = config.fixedTextRemovals[removalIndex];
        var removalPair = assertExactPair(documentRef, removal.from);
        removalPair.paths[0].remove();
        removalPair.textFrames[0].name = removal.fixedName;
        removalPair.textFrames[0].note = "auto-flyer fixed decoration: " + removal.fixedName;
        report.removals.push({ from: removal.from, fixedName: removal.fixedName });
      }
      var protectedMoves = config.protectedBackgroundMoves || [];
      for (var moveIndex = 0; moveIndex < protectedMoves.length; moveIndex += 1) {
        var move = protectedMoves[moveIndex];
        var moveItems = collectNamedItems(documentRef, move.name);
        if (moveItems.textFrames.length !== 1 || moveItems.paths.length !== 0) {
          throw new Error("Expected one fixed TextFrame and no PathItem for " + move.name);
        }
        var protectedLayer = findOrCreateRootLayer(documentRef, move.layer);
        protectedLayer.locked = false;
        protectedLayer.visible = true;
        protectedLayer.printable = true;
        protectedLayer.zOrder(ZOrderMethod.BRINGTOFRONT);
        moveItems.textFrames[0].move(protectedLayer, ElementPlacement.PLACEATEND);
        moveItems.textFrames[0].note = "auto-flyer fixed decoration: " + move.name;
        report.protectedBackgroundMoves.push(move);
      }
      report.stage = "restore_layers";
      restoreLayers(layerStates);
      report.stage = "save";
      documentRef.save();
      report.stage = "close_after_save";
      documentRef.close(SaveOptions.DONOTSAVECHANGES);
      $.sleep(1500);
      report.stage = "reopen";
      documentRef = app.open(inputFile);
      waitUntilReady(documentRef);
      report.stage = "verify";
      for (var verifyRenameIndex = 0; verifyRenameIndex < config.renames.length; verifyRenameIndex += 1) {
        var verifiedRename = config.renames[verifyRenameIndex];
        assertMissing(documentRef, verifiedRename.from);
        assertExactPair(documentRef, verifiedRename.to);
      }
      for (var verifyRemovalIndex = 0; verifyRemovalIndex < config.fixedTextRemovals.length; verifyRemovalIndex += 1) {
        var verifiedRemoval = config.fixedTextRemovals[verifyRemovalIndex];
        assertMissing(documentRef, verifiedRemoval.from);
        var fixedItems = collectNamedItems(documentRef, verifiedRemoval.fixedName);
        if (fixedItems.textFrames.length !== 1 || fixedItems.paths.length !== 0) {
          throw new Error("Fixed text verification failed: " + verifiedRemoval.fixedName);
        }
      }
      var verifyMoves = config.protectedBackgroundMoves || [];
      for (var verifyMoveIndex = 0; verifyMoveIndex < verifyMoves.length; verifyMoveIndex += 1) {
        var verifiedMove = verifyMoves[verifyMoveIndex];
        var verifiedMoveItems = collectNamedItems(documentRef, verifiedMove.name);
        if (verifiedMoveItems.textFrames.length !== 1 || verifiedMoveItems.paths.length !== 0) {
          throw new Error("Protected fixed text verification failed: " + verifiedMove.name);
        }
        if (layerPath(verifiedMoveItems.textFrames[0]) !== verifiedMove.layer) {
          throw new Error("Protected fixed text layer mismatch: " + verifiedMove.name);
        }
      }
      report.savedAndReopened = true;
      report.status = "pass";
    } catch (error) {
      report.issues.push(String(error));
      throw error;
    } finally {
      try {
        if (documentRef) documentRef.close(SaveOptions.DONOTSAVECHANGES);
      } catch (_) {}
      writeText(new File(config.outputReport), stringifyJson(report));
    }
    return report.status;
  }

  var argumentsList = scriptArguments;
  if (!argumentsList || !argumentsList.length) {
    throw new Error("Config path argument is required");
  }
  var configFile = new File(argumentsList[0]);
  var config = parseJson(readText(configFile));
  return run(config);
}(arguments));
