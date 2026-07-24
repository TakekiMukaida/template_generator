/* normal-03のpoint2/point3を任意入力対応の派生1枠へ統合し、管理レイヤーを非表示化する。 */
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
      var entries = [];
      for (var index = 0; index < value.length; index++) entries.push(stringify(value[index]));
      return "[" + entries.join(",") + "]";
    }
    var parts = [];
    for (var key in value) {
      if (value.hasOwnProperty(key)) parts.push(stringify(key) + ":" + stringify(value[key]));
    }
    return "{" + parts.join(",") + "}";
  }

  function readJson(file) {
    file.encoding = "UTF-8";
    if (!file.open("r")) throw new Error("Cannot open config: " + file.fsName);
    var result = parseJson(file.read());
    file.close();
    return result;
  }

  function resolvePath(value, baseFolder) {
    var raw = String(value || "");
    if (/^(\/|[A-Za-z]:[\\\/])/.test(raw)) return raw;
    return baseFolder.fsName + "/" + raw.replace(/^\.\//, "");
  }

  function ensureParent(file) {
    if (file.parent.exists) return;
    if (!file.parent.create()) throw new Error("Cannot create folder: " + file.parent.fsName);
  }

  function findRootLayer(documentRef, name) {
    var matches = [];
    for (var index = 0; index < documentRef.layers.length; index++) {
      if (String(documentRef.layers[index].name || "") === String(name)) {
        matches.push(documentRef.layers[index]);
      }
    }
    if (matches.length !== 1) {
      throw new Error("Expected one root layer " + name + ", found " + matches.length);
    }
    return matches[0];
  }

  function unlockLayerTree(layer) {
    layer.visible = true;
    layer.locked = false;
    for (var index = 0; index < layer.layers.length; index++) unlockLayerTree(layer.layers[index]);
  }

  function findTextFrame(documentRef, name) {
    var matches = [];
    for (var index = 0; index < documentRef.textFrames.length; index++) {
      if (String(documentRef.textFrames[index].name || "") === String(name)) {
        matches.push(documentRef.textFrames[index]);
      }
    }
    if (matches.length !== 1) {
      throw new Error("Expected one TextFrame " + name + ", found " + matches.length);
    }
    return matches[0];
  }

  function findDirectPath(layer, name) {
    var matches = [];
    for (var index = 0; index < layer.pathItems.length; index++) {
      var path = layer.pathItems[index];
      if (path.parent === layer && String(path.name || "") === String(name)) matches.push(path);
    }
    if (matches.length !== 1) {
      throw new Error("Expected one direct path " + name + " in " + layer.name + ", found " + matches.length);
    }
    return matches[0];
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

  function removeExactNamedPageItem(documentRef, name) {
    var matches = [];
    for (var index = 0; index < documentRef.pageItems.length; index++) {
      if (String(documentRef.pageItems[index].name || "") === String(name)) {
        matches.push(documentRef.pageItems[index]);
      }
    }
    if (matches.length !== 1) {
      throw new Error("Expected one page item " + name + ", found " + matches.length);
    }
    matches[0].locked = false;
    matches[0].hidden = false;
    matches[0].remove();
  }

  if (!invocationArguments || !invocationArguments.length) throw new Error("Config path is required");
  var configFile = new File(String(invocationArguments[0]));
  var config = readJson(configFile);
  var inputFile = new File(resolvePath(config.inputAi, configFile.parent));
  var outputFile = new File(resolvePath(config.outputAi, configFile.parent));
  var reportFile = new File(resolvePath(config.reportJson, configFile.parent));
  if (!inputFile.exists) throw new Error("Input AI not found: " + inputFile.fsName);
  if (outputFile.exists) throw new Error("Refusing to overwrite output AI: " + outputFile.fsName);
  ensureParent(outputFile);
  ensureParent(reportFile);

  var previousLevel = app.userInteractionLevel;
  var previousDialogs = app.displayDialogs;
  var documentRef = null;
  var report = {
    status: "fail",
    inputAi: inputFile.fsName,
    outputAi: outputFile.fsName,
    sourceFrames: {},
    derivedFrame: null,
    logicalBounds: {},
    removedDecoration: String(config.separatorItemName),
    hiddenManagementLayers: []
  };
  try {
    app.userInteractionLevel = UserInteractionLevel.DONTDISPLAYALERTS;
    app.displayDialogs = DialogModes.NO;
    documentRef = app.open(inputFile);

    var textLayer = findRootLayer(documentRef, String(config.textLayer));
    var boundsLayer = findRootLayer(documentRef, String(config.textBoundsLayer));
    unlockLayerTree(textLayer);
    unlockLayerTree(boundsLayer);

    var point2 = findTextFrame(documentRef, String(config.point2Name));
    var point3 = findTextFrame(documentRef, String(config.point3Name));
    point2.locked = false;
    point2.hidden = false;
    point3.locked = false;
    point3.hidden = false;
    report.sourceFrames.point2 = {
      name: String(point2.name),
      contents: String(point2.contents),
      bounds: boundsRecord(point2)
    };
    report.sourceFrames.point3 = {
      name: String(point3.name),
      contents: String(point3.contents),
      bounds: boundsRecord(point3)
    };

    var derived = point2.duplicate(textLayer, ElementPlacement.PLACEATBEGINNING);
    derived.name = String(config.targetName);
    derived.contents = String(point2.contents) + String(config.separator) + String(point3.contents);
    derived.textRange.paragraphAttributes.justification = Justification.CENTER;
    var initialDerivedBounds = derived.visibleBounds;
    var initialCenterX = (Number(initialDerivedBounds[0]) + Number(initialDerivedBounds[2])) / 2;
    var deltaX = Number(config.targetAnchor.x) - initialCenterX;
    var deltaY = Number(config.targetAnchor.y) - Number(initialDerivedBounds[1]);
    derived.translate(deltaX, deltaY);
    report.derivedFrame = {
      name: String(derived.name),
      contents: String(derived.contents),
      position: {
        x: Number(derived.position[0]),
        y: Number(derived.position[1])
      },
      alignmentDelta: {
        x: deltaX,
        y: deltaY
      },
      bounds: boundsRecord(derived)
    };
    point2.remove();
    point3.remove();

    var point2Bound = findDirectPath(boundsLayer, String(config.point2Name));
    var point3Bound = findDirectPath(boundsLayer, String(config.point3Name));
    report.logicalBounds.point2 = boundsRecord(point2Bound);
    report.logicalBounds.point3 = boundsRecord(point3Bound);
    point2Bound.locked = false;
    point2Bound.hidden = false;
    point3Bound.locked = false;
    point3Bound.hidden = false;
    point2Bound.remove();
    point3Bound.remove();

    var targetBounds = config.targetBounds;
    var targetPath = boundsLayer.pathItems.rectangle(
      Number(targetBounds.top),
      Number(targetBounds.left),
      Number(targetBounds.right) - Number(targetBounds.left),
      Number(targetBounds.top) - Number(targetBounds.bottom)
    );
    targetPath.name = String(config.targetName);
    targetPath.note = "normal-03 derived logical bounds: join_nonempty(point2, point3)";
    targetPath.closed = true;
    targetPath.clipping = false;
    targetPath.guides = false;
    targetPath.filled = false;
    targetPath.stroked = false;
    targetPath.opacity = 100;
    targetPath.locked = false;
    targetPath.hidden = false;
    report.logicalBounds.target = boundsRecord(targetPath);

    removeExactNamedPageItem(documentRef, String(config.separatorItemName));

    var managementLayers = config.hiddenManagementLayers || [];
    for (var layerIndex = 0; layerIndex < managementLayers.length; layerIndex++) {
      var managementLayer = findRootLayer(documentRef, String(managementLayers[layerIndex]));
      unlockLayerTree(managementLayer);
      managementLayer.printable = false;
      managementLayer.visible = false;
      managementLayer.locked = false;
      report.hiddenManagementLayers.push({
        name: String(managementLayer.name),
        visible: !!managementLayer.visible,
        printable: !!managementLayer.printable,
        locked: !!managementLayer.locked
      });
    }

    if (findTextFrame(documentRef, String(config.targetName)).name !== String(config.targetName)) {
      throw new Error("Derived TextFrame verification failed");
    }
    if (findDirectPath(boundsLayer, String(config.targetName)).name !== String(config.targetName)) {
      throw new Error("Derived logical bound verification failed");
    }

    var saveOptions = new IllustratorSaveOptions();
    saveOptions.pdfCompatible = true;
    saveOptions.compressed = true;
    documentRef.saveAs(outputFile, saveOptions);
    report.status = "pass";

    reportFile.encoding = "UTF-8";
    if (!reportFile.open("w")) throw new Error("Cannot write report: " + reportFile.fsName);
    reportFile.write(stringify(report));
    reportFile.close();

    documentRef.close(SaveOptions.DONOTSAVECHANGES);
    documentRef = null;
    return "normal-03 optional point3 patch=pass output=" + outputFile.fsName;
  } finally {
    if (documentRef) {
      try { documentRef.close(SaveOptions.DONOTSAVECHANGES); } catch (_) {}
    }
    app.userInteractionLevel = previousLevel;
    app.displayDialogs = previousDialogs;
  }
}(arguments));
