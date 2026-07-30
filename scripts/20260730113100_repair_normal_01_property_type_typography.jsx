/* normal-01の物件種別を、元アウトライン相当の編集可能なライブ文字へ修復する。 */
(function () {
  var REFERENCE_TEXT = "新規リノベーション物件";
  var TARGET_FONT = "GenWanMin2JP-SB";
  var TARGET_BOUNDS = [420.794, -155.978, 603.338, -171.912];
  var TARGET_HORIZONTAL_SCALE = 160;
  var MAX_FIT_ITERATIONS = 12;

  function round(value) {
    return Math.round(Number(value) * 1000) / 1000;
  }

  function boundsRecord(bounds) {
    return {
      left: round(bounds[0]),
      top: round(bounds[1]),
      right: round(bounds[2]),
      bottom: round(bounds[3]),
      width: round(bounds[2] - bounds[0]),
      height: round(bounds[1] - bounds[3])
    };
  }

  function findTextFrame(documentRef, name) {
    var matches = [];
    var index;
    for (index = 0; index < documentRef.textFrames.length; index += 1) {
      if (String(documentRef.textFrames[index].name || "") === name) {
        matches.push(documentRef.textFrames[index]);
      }
    }
    if (matches.length !== 1) {
      throw new Error(name + " TextFrame must be exact-one, actual=" + matches.length);
    }
    return matches[0];
  }

  function unlockItem(item) {
    try { item.locked = false; } catch (_) {}
    try { item.hidden = false; } catch (_) {}
    try {
      if (item.layer) {
        item.layer.locked = false;
        item.layer.visible = true;
      }
    } catch (_) {}
  }

  function visibleHeight(textFrame) {
    var bounds = textFrame.visibleBounds;
    return Number(bounds[1]) - Number(bounds[3]);
  }

  function visibleWidth(textFrame) {
    var bounds = textFrame.visibleBounds;
    return Number(bounds[2]) - Number(bounds[0]);
  }

  function fitFontSizeToHeight(textFrame, targetHeight) {
    var index;
    var currentHeight;
    var currentSize;
    for (index = 0; index < MAX_FIT_ITERATIONS; index += 1) {
      app.redraw();
      currentHeight = visibleHeight(textFrame);
      currentSize = Number(textFrame.textRange.characterAttributes.size);
      if (!isFinite(currentHeight) || currentHeight <= 0 || !isFinite(currentSize)) {
        throw new Error("property_type height fitting could not measure live text");
      }
      textFrame.textRange.characterAttributes.size = currentSize * targetHeight / currentHeight;
    }
  }

  function fitTrackingToWidth(textFrame, targetWidth) {
    var lower = -500;
    var upper = 500;
    var bestTracking = 0;
    var bestError = Number.MAX_VALUE;
    var iteration;
    var tracking;
    var width;
    var error;
    for (iteration = 0; iteration < 24; iteration += 1) {
      tracking = (lower + upper) / 2;
      textFrame.textRange.characterAttributes.tracking = tracking;
      app.redraw();
      width = visibleWidth(textFrame);
      error = Math.abs(width - targetWidth);
      if (error < bestError) {
        bestError = error;
        bestTracking = tracking;
      }
      if (width < targetWidth) {
        lower = tracking;
      } else {
        upper = tracking;
      }
    }
    textFrame.textRange.characterAttributes.tracking = bestTracking;
  }

  function placeAtReferenceBounds(textFrame) {
    var actualBounds = textFrame.visibleBounds;
    textFrame.translate(
      TARGET_BOUNDS[0] - Number(actualBounds[0]),
      TARGET_BOUNDS[1] - Number(actualBounds[1])
    );
    app.redraw();
  }

  function colorRecord(color) {
    var record = {
      typename: String(color.typename || "")
    };
    try { record.tint = round(color.tint); } catch (_) {}
    try { record.spotName = String(color.spot.name || ""); } catch (_) {}
    return record;
  }

  function stringifyJson(value) {
    if (typeof JSON !== "undefined" && JSON.stringify) {
      return JSON.stringify(value, null, 2);
    }
    if (value === null) return "null";
    if (typeof value === "string") {
      return '"' + value.replace(/\\/g, "\\\\").replace(/"/g, '\\"')
        .replace(/\r/g, "\\r").replace(/\n/g, "\\n") + '"';
    }
    if (typeof value === "number" || typeof value === "boolean") return String(value);
    if (value instanceof Array) {
      var values = [];
      var arrayIndex;
      for (arrayIndex = 0; arrayIndex < value.length; arrayIndex += 1) {
        values.push(stringifyJson(value[arrayIndex]));
      }
      return "[" + values.join(",") + "]";
    }
    var pairs = [];
    var key;
    for (key in value) {
      if (value.hasOwnProperty(key)) {
        pairs.push(stringifyJson(key) + ":" + stringifyJson(value[key]));
      }
    }
    return "{" + pairs.join(",") + "}";
  }

  function writeJson(file, value) {
    file.encoding = "UTF-8";
    if (!file.open("w")) throw new Error("Cannot write report: " + file.fsName);
    file.write(stringifyJson(value));
    file.close();
  }

  function replaceFile(file) {
    if (file.exists && !file.remove()) {
      throw new Error("Cannot replace output: " + file.fsName);
    }
  }

  var scriptFile = new File($.fileName);
  var bundleDir = scriptFile.parent;
  var inputFile = new File(bundleDir.fsName + "/input/base_templete.ai");
  var outputDir = new Folder(bundleDir.fsName + "/output");
  var outputAi = new File(outputDir.fsName + "/base_templete.ai");
  var outputPdf = new File(outputDir.fsName + "/property-type-reference.pdf");
  var reportFile = new File(outputDir.fsName + "/property-type-typography-report.json");
  var documentRef = null;
  var previousInteractionLevel = app.userInteractionLevel;

  try {
    if (!inputFile.exists) throw new Error("Input AI not found: " + inputFile.fsName);
    if (!outputDir.exists && !outputDir.create()) {
      throw new Error("Cannot create output directory: " + outputDir.fsName);
    }

    app.userInteractionLevel = UserInteractionLevel.DONTDISPLAYALERTS;
    documentRef = app.open(inputFile);

    var propertyTypeFrame = findTextFrame(documentRef, "property_type");
    var priceFrame = findTextFrame(documentRef, "price");
    unlockItem(propertyTypeFrame);

    propertyTypeFrame.contents = REFERENCE_TEXT;
    propertyTypeFrame.opacity = 100;
    propertyTypeFrame.textRange.characterAttributes.textFont =
      app.textFonts.getByName(TARGET_FONT);
    propertyTypeFrame.textRange.characterAttributes.fillColor =
      priceFrame.textRange.characterAttributes.fillColor;
    propertyTypeFrame.textRange.characterAttributes.horizontalScale =
      TARGET_HORIZONTAL_SCALE;
    propertyTypeFrame.textRange.characterAttributes.verticalScale = 100;
    propertyTypeFrame.textRange.characterAttributes.tracking = 0;
    propertyTypeFrame.textRange.paragraphAttributes.justification =
      Justification.CENTER;

    fitFontSizeToHeight(
      propertyTypeFrame,
      TARGET_BOUNDS[1] - TARGET_BOUNDS[3]
    );
    fitTrackingToWidth(
      propertyTypeFrame,
      TARGET_BOUNDS[2] - TARGET_BOUNDS[0]
    );
    placeAtReferenceBounds(propertyTypeFrame);

    replaceFile(outputAi);
    var aiOptions = new IllustratorSaveOptions();
    aiOptions.pdfCompatible = true;
    aiOptions.compressed = true;
    try { aiOptions.embedICCProfile = true; } catch (_) {}
    documentRef.saveAs(outputAi, aiOptions);

    replaceFile(outputPdf);
    var pdfOptions = new PDFSaveOptions();
    pdfOptions.compatibility = PDFCompatibility.ACROBAT8;
    pdfOptions.generateThumbnails = true;
    pdfOptions.embedICCProfile = true;
    pdfOptions.preserveEditability = true;
    pdfOptions.viewAfterSaving = false;
    pdfOptions.saveMultipleArtboards = false;
    documentRef.saveAs(outputPdf, pdfOptions);

    writeJson(reportFile, {
      targetTextFrame: "property_type",
      typename: String(propertyTypeFrame.typename || ""),
      kind: String(propertyTypeFrame.kind || ""),
      contents: String(propertyTypeFrame.contents || ""),
      opacity: round(propertyTypeFrame.opacity),
      font: {
        family: String(propertyTypeFrame.textRange.characterAttributes.textFont.family || ""),
        style: String(propertyTypeFrame.textRange.characterAttributes.textFont.style || ""),
        postScriptName: String(propertyTypeFrame.textRange.characterAttributes.textFont.name || "")
      },
      fontSize: round(propertyTypeFrame.textRange.characterAttributes.size),
      horizontalScale: round(propertyTypeFrame.textRange.characterAttributes.horizontalScale),
      verticalScale: round(propertyTypeFrame.textRange.characterAttributes.verticalScale),
      tracking: round(propertyTypeFrame.textRange.characterAttributes.tracking),
      fill: colorRecord(propertyTypeFrame.textRange.characterAttributes.fillColor),
      visibleBounds: boundsRecord(propertyTypeFrame.visibleBounds),
      referenceVisibleBounds: boundsRecord(TARGET_BOUNDS)
    });
  } finally {
    try {
      if (documentRef) documentRef.close(SaveOptions.DONOTSAVECHANGES);
    } catch (_) {}
    try { app.userInteractionLevel = previousInteractionLevel; } catch (_) {}
  }
}());
