/*
 * gracevista-07を凍結predecessorからimmutable outputへ1回だけ保存する。
 * life/追加訴求の合成frameをcanonical direct exact framesとfixed bulletsへ分割する。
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
      var entries = [];
      for (var index = 0; index < value.length; index++) {
        entries.push(stringify(value[index]));
      }
      return "[" + entries.join(",") + "]";
    }
    var parts = [];
    for (var key in value) {
      if (value.hasOwnProperty(key)) {
        parts.push(stringify(key) + ":" + stringify(value[key]));
      }
    }
    return "{" + parts.join(",") + "}";
  }
  function readJson(file) {
    file.encoding = "UTF-8";
    if (!file.open("r")) throw new Error("Cannot open config");
    var result = parseJson(file.read());
    file.close();
    return result;
  }
  function writeJson(file, payload) {
    if (!file.parent.exists && !file.parent.create()) {
      throw new Error("Cannot create report folder");
    }
    file.encoding = "UTF-8";
    if (!file.open("w")) throw new Error("Cannot write report");
    file.write(stringify(payload));
    file.close();
  }
  function resolvePath(value, baseFolder) {
    var raw = String(value || "");
    if (/^(\/|[A-Za-z]:[\\\/])/.test(raw)) return raw;
    return baseFolder.fsName + "/" + raw.replace(/^\.\//, "");
  }
  function roundNumber(value) {
    return Math.round(Number(value) * 1000) / 1000;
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
  function findUniqueLayer(documentRef, name) {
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
  function findUniqueFrame(documentRef, name, expectedLayerPath) {
    var matches = [];
    for (var index = 0; index < documentRef.textFrames.length; index++) {
      var frame = documentRef.textFrames[index];
      if (
        String(frame.name || "") === name &&
        layerPath(frame) === expectedLayerPath
      ) matches.push(frame);
    }
    if (matches.length !== 1) {
      throw new Error(
        "Expected one frame " + expectedLayerPath + "/" + name +
        ", found " + matches.length
      );
    }
    return matches[0];
  }
  function findUniquePath(documentRef, name, expectedLayerPath) {
    var matches = [];
    for (var index = 0; index < documentRef.pathItems.length; index++) {
      var path = documentRef.pathItems[index];
      if (
        String(path.name || "") === name &&
        layerPath(path) === expectedLayerPath
      ) matches.push(path);
    }
    if (matches.length !== 1) {
      throw new Error(
        "Expected one path " + expectedLayerPath + "/" + name +
        ", found " + matches.length
      );
    }
    return matches[0];
  }
  function countNamed(collection, name) {
    var count = 0;
    for (var index = 0; index < collection.length; index++) {
      if (String(collection[index].name || "") === name) count++;
    }
    return count;
  }
  function splitLines(value) {
    return String(value || "").replace(/\r\n/g, "\n")
      .replace(/\r/g, "\n").split("\n");
  }
  function setPathBounds(path, record) {
    path.left = Number(record.left);
    path.top = Number(record.top);
    path.width = Number(record.right) - Number(record.left);
    path.height = Number(record.top) - Number(record.bottom);
  }
  function cloneColor(color) {
    if (!color || color.typename === "NoColor") return new NoColor();
    if (color.typename === "CMYKColor") {
      var cmyk = new CMYKColor();
      cmyk.cyan = Number(color.cyan);
      cmyk.magenta = Number(color.magenta);
      cmyk.yellow = Number(color.yellow);
      cmyk.black = Number(color.black);
      return cmyk;
    }
    if (color.typename === "RGBColor") {
      var rgb = new RGBColor();
      rgb.red = Number(color.red);
      rgb.green = Number(color.green);
      rgb.blue = Number(color.blue);
      return rgb;
    }
    if (color.typename === "GrayColor") {
      var gray = new GrayColor();
      gray.gray = Number(color.gray);
      return gray;
    }
    if (color.typename === "SpotColor") {
      var spot = new SpotColor();
      spot.spot = color.spot;
      spot.tint = Number(color.tint);
      return spot;
    }
    throw new Error("Unsupported source color " + color.typename);
  }
  function copyCharacterStyle(source, target) {
    var properties = [
      "textFont", "size", "strokeWeight", "tracking",
      "horizontalScale", "verticalScale", "baselineShift",
      "akiLeft", "akiRight", "Tsume", "proportionalMetrics"
    ];
    for (var index = 0; index < properties.length; index++) {
      try { target[properties[index]] = source[properties[index]]; } catch (_) {}
    }
    target.fillColor = cloneColor(source.fillColor);
    target.strokeColor = cloneColor(source.strokeColor);
    try { target.overprintFill = Boolean(source.overprintFill); } catch (_) {}
    try { target.overprintStroke = Boolean(source.overprintStroke); } catch (_) {}
  }
  function setFrameStyle(frame, sourceCharacter, leading) {
    copyCharacterStyle(
      sourceCharacter.characterAttributes,
      frame.textRange.characterAttributes
    );
    frame.textRange.characterAttributes.autoLeading = false;
    frame.textRange.characterAttributes.leading = Number(leading);
    for (var index = 0; index < frame.paragraphs.length; index++) {
      try {
        frame.paragraphs[index].paragraphAttributes.justification =
          Justification.LEFT;
        frame.paragraphs[index].paragraphAttributes.leftIndent = 0;
        frame.paragraphs[index].paragraphAttributes.rightIndent = 0;
        frame.paragraphs[index].paragraphAttributes.firstLineIndent = 0;
      } catch (_) {}
    }
  }
  function firstCharacterIndexMatching(frame, pattern, startIndex) {
    for (
      var index = Number(startIndex || 0);
      index < frame.characters.length;
      index++
    ) {
      if (pattern.test(String(frame.characters[index].contents || ""))) {
        return index;
      }
    }
    throw new Error("Required source character style sample was not found");
  }
  function frameRecord(frame) {
    return {
      name: String(frame.name || ""),
      contents: String(frame.contents || ""),
      layerPath: layerPath(frame),
      position: {
        x: roundNumber(frame.position[0]),
        y: roundNumber(frame.position[1])
      },
      visibleBounds: boundsRecord(frame.visibleBounds)
    };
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
    throw new Error("Config path is required");
  }
  var configFile = new File(String(invocationArguments[0]));
  var config = readJson(configFile);
  var inputFile = new File(resolvePath(config.inputAi, configFile.parent));
  var outputFile = new File(resolvePath(config.outputAi, configFile.parent));
  var reportFile = new File(resolvePath(config.reportJson, configFile.parent));
  if (!inputFile.exists) throw new Error("Input AI not found");
  if (outputFile.exists) throw new Error("Refusing to overwrite output AI");

  var previousLevel = app.userInteractionLevel;
  var documentRef = null;
  var reopenedDocument = null;
  try {
    app.userInteractionLevel = UserInteractionLevel.DONTDISPLAYALERTS;
    documentRef = app.open(inputFile);

    var lifeFrame =
      findUniqueFrame(documentRef, "life_information_full", "テキスト");
    var lifeBound = findUniquePath(
      documentRef,
      "life_information_full",
      "__text_bounds_debug__"
    );
    if (String(lifeFrame.kind) !== "TextType.POINTTEXT") {
      throw new Error("life_information_full must be point text");
    }
    var lifeLines = splitLines(lifeFrame.contents);
    if (lifeLines.length !== 10) {
      throw new Error("Expected ten life lines, found " + lifeLines.length);
    }
    var lifeNames = [];
    var lifeDistances = [];
    for (var lifeIndex = 0; lifeIndex < lifeLines.length; lifeIndex += 2) {
      if (!/^\s*\u25A0\s+/.test(lifeLines[lifeIndex])) {
        throw new Error("Malformed life name line " + lifeIndex);
      }
      lifeNames.push(lifeLines[lifeIndex].replace(/^\s*\u25A0\s+/, ""));
      lifeDistances.push(lifeLines[lifeIndex + 1].replace(/^\s+/, ""));
    }
    var lifePosition = [
      Number(lifeFrame.position[0]),
      Number(lifeFrame.position[1])
    ];
    var lifeLeading = Number(lifeFrame.textRange.characterAttributes.leading);
    var lifeNameStyleIndex =
      firstCharacterIndexMatching(lifeFrame, /[^\s\u25A0]/, 0);
    var lifeDistanceStart =
      String(lifeFrame.contents).indexOf(lifeLines[1]);
    var lifeDistanceStyleIndex =
      firstCharacterIndexMatching(lifeFrame, /[^\s]/, lifeDistanceStart);

    var lifeBullets = lifeFrame.duplicate();
    lifeBullets.name = "life_information_bullets_fixed";
    lifeBullets.contents = "\u25A0\r\u25A0\r\u25A0\r\u25A0\r\u25A0";
    setFrameStyle(lifeBullets, lifeFrame.characters[0], lifeLeading * 2);
    lifeBullets.position = lifePosition;

    var lifeName = lifeFrame.duplicate();
    lifeName.name = "life_information_name";
    lifeName.contents = lifeNames.join("\r");
    setFrameStyle(
      lifeName,
      lifeFrame.characters[lifeNameStyleIndex],
      lifeLeading * 2
    );
    lifeName.position = [
      lifePosition[0] + Number(config.lifeNameOffsetXPt),
      lifePosition[1]
    ];

    var lifeDistance = lifeFrame.duplicate();
    lifeDistance.name = "life_information_distance";
    lifeDistance.contents = lifeDistances.join("\r");
    setFrameStyle(
      lifeDistance,
      lifeFrame.characters[lifeDistanceStyleIndex],
      lifeLeading * 2
    );
    lifeDistance.position = [
      lifePosition[0] + Number(config.lifeDistanceOffsetXPt),
      lifePosition[1] - lifeLeading
    ];

    var lifeNameBound = lifeBound.duplicate();
    lifeNameBound.name = "life_information_name";
    setPathBounds(lifeNameBound, config.lifeNameBoundsPt);
    var lifeDistanceBound = lifeBound.duplicate();
    lifeDistanceBound.name = "life_information_distance";
    setPathBounds(lifeDistanceBound, config.lifeDistanceBoundsPt);
    lifeFrame.remove();
    lifeBound.remove();

    var featureFrame =
      findUniqueFrame(documentRef, "feature_points_full", "テキスト");
    var featureBound = findUniquePath(
      documentRef,
      "feature_points_full",
      "__text_bounds_debug__"
    );
    if (String(featureFrame.kind) !== "TextType.POINTTEXT") {
      throw new Error("feature_points_full must be point text");
    }
    var featureLines = splitLines(featureFrame.contents);
    if (
      featureLines.length !== 3 ||
      !/^\u25A0/.test(featureLines[0]) ||
      !/^\u25A0/.test(featureLines[2])
    ) throw new Error("Expected two source feature bullets across three lines");
    var featurePosition = [
      Number(featureFrame.position[0]),
      Number(featureFrame.position[1])
    ];
    var featureLeading =
      Number(featureFrame.textRange.characterAttributes.leading);
    var featureBodyStyleIndex =
      firstCharacterIndexMatching(featureFrame, /[^\s\u25A0]/, 0);
    var fourthValue = [
      featureLines[0].replace(/^\s*\u25A0\s+/, ""),
      featureLines[1].replace(/^\s+/, "")
    ].join("\r");
    var fifthValue = featureLines[2].replace(/^\s*\u25A0\s+/, "");

    var featureBullets = featureFrame.duplicate();
    featureBullets.name = "selling_point_bullets_fixed";
    featureBullets.contents = "\u25A0\r\r\u25A0";
    setFrameStyle(featureBullets, featureFrame.characters[0], featureLeading);
    featureBullets.position = featurePosition;

    var fourthFrame = featureFrame.duplicate();
    fourthFrame.name = "additional_selling_point_4";
    fourthFrame.contents = fourthValue;
    setFrameStyle(
      fourthFrame,
      featureFrame.characters[featureBodyStyleIndex],
      featureLeading
    );
    fourthFrame.position = [
      featurePosition[0] + Number(config.featureBodyOffsetXPt),
      featurePosition[1]
    ];
    if (fourthFrame.paragraphs.length !== 2) {
      throw new Error("Fourth point must contain two source lines");
    }
    fourthFrame.paragraphs[1].paragraphAttributes.leftIndent =
      Number(config.featureSecondLineIndentPt);

    var fifthFrame = featureFrame.duplicate();
    fifthFrame.name = "additional_selling_point_5";
    fifthFrame.contents = fifthValue;
    setFrameStyle(
      fifthFrame,
      featureFrame.characters[featureBodyStyleIndex],
      featureLeading
    );
    fifthFrame.position = [
      featurePosition[0] + Number(config.featureBodyOffsetXPt),
      featurePosition[1] - featureLeading * 2
    ];

    var fourthBound = featureBound.duplicate();
    fourthBound.name = "additional_selling_point_4";
    setPathBounds(fourthBound, config.fourthPointBoundsPt);
    var fifthBound = featureBound.duplicate();
    fifthBound.name = "additional_selling_point_5";
    setPathBounds(fifthBound, config.fifthPointBoundsPt);
    featureFrame.remove();
    featureBound.remove();

    var renovationFrame = findUniqueFrame(
      documentRef,
      "renovation_summary_inline",
      "背景"
    );
    var renovationBeforeMove = frameRecord(renovationFrame);
    var textLayer = findUniqueLayer(documentRef, "テキスト");
    renovationFrame.move(textLayer, ElementPlacement.PLACEATBEGINNING);
    var renovationAfterMove = frameRecord(renovationFrame);
    if (renovationAfterMove.layerPath !== "テキスト") {
      throw new Error("renovation_summary_inline layer move failed");
    }
    if (
      Math.abs(renovationBeforeMove.position.x - renovationAfterMove.position.x) >
        0.001 ||
      Math.abs(renovationBeforeMove.position.y - renovationAfterMove.position.y) >
        0.001
    ) throw new Error("renovation_summary_inline moved geometrically");

    var hiddenLayers = [
      "__text_bounds_debug__",
      "__plan_bounds_debug__",
      "__equipment_library__",
      "__equipment_slots__"
    ];
    for (var hiddenIndex = 0; hiddenIndex < hiddenLayers.length; hiddenIndex++) {
      var hiddenLayer = findUniqueLayer(documentRef, hiddenLayers[hiddenIndex]);
      hiddenLayer.visible = false;
      hiddenLayer.printable = false;
    }
    var removedNames = ["life_information_full", "feature_points_full"];
    for (var removedIndex = 0; removedIndex < removedNames.length; removedIndex++) {
      if (
        countNamed(documentRef.textFrames, removedNames[removedIndex]) !== 0 ||
        countNamed(documentRef.pathItems, removedNames[removedIndex]) !== 0
      ) throw new Error("Old composite target remains: " + removedNames[removedIndex]);
    }

    saveAi(documentRef, outputFile);
    documentRef.close(SaveOptions.DONOTSAVECHANGES);
    documentRef = null;

    reopenedDocument = app.open(outputFile);
    var expectedFrames = [
      "life_information_name",
      "life_information_distance",
      "life_information_bullets_fixed",
      "additional_selling_point_4",
      "additional_selling_point_5",
      "selling_point_bullets_fixed",
      "renovation_summary_inline"
    ];
    var reopenedFrames = {};
    for (var reopenedIndex = 0; reopenedIndex < expectedFrames.length; reopenedIndex++) {
      var reopenedName = expectedFrames[reopenedIndex];
      reopenedFrames[reopenedName] = frameRecord(
        findUniqueFrame(reopenedDocument, reopenedName, "テキスト")
      );
    }
    var dynamicFrames = [
      "life_information_name",
      "life_information_distance",
      "additional_selling_point_4",
      "additional_selling_point_5"
    ];
    var reopenedBounds = {};
    for (var boundIndex = 0; boundIndex < dynamicFrames.length; boundIndex++) {
      var dynamicName = dynamicFrames[boundIndex];
      reopenedBounds[dynamicName] = boundsRecord(
        findUniquePath(
          reopenedDocument,
          dynamicName,
          "__text_bounds_debug__"
        ).geometricBounds
      );
    }
    var layerFlags = {};
    for (var layerIndex = 0; layerIndex < hiddenLayers.length; layerIndex++) {
      var reopenedLayer =
        findUniqueLayer(reopenedDocument, hiddenLayers[layerIndex]);
      layerFlags[hiddenLayers[layerIndex]] = {
        visible: Boolean(reopenedLayer.visible),
        printable: Boolean(reopenedLayer.printable)
      };
      if (reopenedLayer.visible || reopenedLayer.printable) {
        throw new Error("Hidden layer reopened visible/printable");
      }
    }
    var report = {
      status: "pass",
      inputAi: inputFile.fsName,
      outputAi: outputFile.fsName,
      inputSaved: false,
      saveCount: 1,
      closedAfterSave: true,
      reopened: true,
      sourceLifeLines: {names: lifeNames, distances: lifeDistances},
      sourceSellingRows: {
        additional_selling_point_4: fourthValue,
        additional_selling_point_5: fifthValue
      },
      offsetsPt: {
        lifeNameX: Number(config.lifeNameOffsetXPt),
        lifeDistanceX: Number(config.lifeDistanceOffsetXPt),
        featureBodyX: Number(config.featureBodyOffsetXPt),
        featureSecondLineIndent: Number(config.featureSecondLineIndentPt)
      },
      reopenedFrames: reopenedFrames,
      reopenedBounds: reopenedBounds,
      reopenedLayerFlags: layerFlags,
      renovationLayerMove: {
        before: renovationBeforeMove,
        after: renovationAfterMove,
        emptyRenderOwnership: "runtime_removable_text_layer_source"
      }
    };
    writeJson(reportFile, report);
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
