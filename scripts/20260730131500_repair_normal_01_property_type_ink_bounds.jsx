/* normal-01の物件種別を、元アウトラインの実インクboundsへ合わせたライブ文字に修復する。 */
(function () {
  var REFERENCE_TEXT = "新規リノベーション物件";
  var TARGET_FONT = "GenWanMin2JP-SB";
  var SOURCE_OUTLINE_NAME = "property_type__renovation_outline";
  var EXPECTED_GLYPH_COUNT = 11;
  var FIT_ITERATIONS = 8;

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

  function copyBounds(bounds) {
    return [
      Number(bounds[0]),
      Number(bounds[1]),
      Number(bounds[2]),
      Number(bounds[3])
    ];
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

  function findGroupItem(documentRef, name) {
    var matches = [];
    var index;
    for (index = 0; index < documentRef.groupItems.length; index += 1) {
      if (String(documentRef.groupItems[index].name || "") === name) {
        matches.push(documentRef.groupItems[index]);
      }
    }
    if (matches.length !== 1) {
      throw new Error(name + " GroupItem must be exact-one, actual=" + matches.length);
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

  function directChildren(group) {
    var children = [];
    var index;
    var item;
    for (index = 0; index < group.pageItems.length; index += 1) {
      item = group.pageItems[index];
      if (item.parent === group) {
        children.push(item);
      }
    }
    return children;
  }

  function unwrapSingleGroup(group) {
    var current = group;
    var children = directChildren(current);
    while (children.length === 1 && String(children[0].typename) === "GroupItem") {
      current = children[0];
      children = directChildren(current);
    }
    return current;
  }

  function glyphBounds(group) {
    var container = unwrapSingleGroup(group);
    var children = directChildren(container);
    var records = [];
    var index;
    for (index = 0; index < children.length; index += 1) {
      records.push(copyBounds(children[index].visibleBounds));
    }
    records.sort(function (left, right) {
      return Number(left[0]) - Number(right[0]);
    });
    if (records.length !== EXPECTED_GLYPH_COUNT) {
      throw new Error(
        "outline glyph count must be " + EXPECTED_GLYPH_COUNT +
        ", actual=" + records.length
      );
    }
    return records;
  }

  function measureTextInk(textFrame) {
    var duplicate = textFrame.duplicate();
    var outlined = duplicate.createOutline();
    app.redraw();
    var measurement = {
      bounds: copyBounds(outlined.visibleBounds),
      glyphBounds: glyphBounds(outlined)
    };
    outlined.remove();
    return measurement;
  }

  function width(bounds) {
    return Number(bounds[2]) - Number(bounds[0]);
  }

  function height(bounds) {
    return Number(bounds[1]) - Number(bounds[3]);
  }

  function median(values) {
    var sorted = values.slice(0).sort(function (left, right) {
      return Number(left) - Number(right);
    });
    var middle = Math.floor(sorted.length / 2);
    if (sorted.length % 2 === 1) return Number(sorted[middle]);
    return (Number(sorted[middle - 1]) + Number(sorted[middle])) / 2;
  }

  function fitFontSizeToInkHeight(textFrame, targetHeight) {
    var index;
    var measurement;
    var currentHeight;
    var currentSize;
    for (index = 0; index < FIT_ITERATIONS; index += 1) {
      measurement = measureTextInk(textFrame);
      currentHeight = height(measurement.bounds);
      currentSize = Number(textFrame.textRange.characterAttributes.size);
      if (!isFinite(currentHeight) || currentHeight <= 0 || !isFinite(currentSize)) {
        throw new Error("property_type ink-height fitting could not measure live text");
      }
      textFrame.textRange.characterAttributes.size =
        currentSize * targetHeight / currentHeight;
    }
  }

  function fitHorizontalScaleToGlyphWidths(textFrame, sourceGlyphBounds) {
    var index;
    var iteration;
    var measurement;
    var ratios;
    var currentScale;
    for (iteration = 0; iteration < 4; iteration += 1) {
      measurement = measureTextInk(textFrame);
      ratios = [];
      for (index = 0; index < sourceGlyphBounds.length; index += 1) {
        ratios.push(
          width(sourceGlyphBounds[index]) /
          width(measurement.glyphBounds[index])
        );
      }
      currentScale =
        Number(textFrame.textRange.characterAttributes.horizontalScale);
      textFrame.textRange.characterAttributes.horizontalScale =
        currentScale * median(ratios);
    }
  }

  function fitTrackingToInkWidth(textFrame, targetWidth) {
    var lower = -300;
    var upper = 500;
    var bestTracking = 0;
    var bestError = Number.MAX_VALUE;
    var iteration;
    var tracking;
    var currentWidth;
    var error;
    for (iteration = 0; iteration < 28; iteration += 1) {
      tracking = (lower + upper) / 2;
      textFrame.textRange.characterAttributes.tracking = tracking;
      currentWidth = width(measureTextInk(textFrame).bounds);
      error = Math.abs(currentWidth - targetWidth);
      if (error < bestError) {
        bestError = error;
        bestTracking = tracking;
      }
      if (currentWidth < targetWidth) {
        lower = tracking;
      } else {
        upper = tracking;
      }
    }
    textFrame.textRange.characterAttributes.tracking = bestTracking;
  }

  function alignInkBounds(textFrame, targetBounds) {
    var iteration;
    var measurement;
    for (iteration = 0; iteration < 3; iteration += 1) {
      measurement = measureTextInk(textFrame);
      textFrame.translate(
        Number(targetBounds[0]) - Number(measurement.bounds[0]),
        Number(targetBounds[1]) - Number(measurement.bounds[1])
      );
      app.redraw();
    }
  }

  function glyphComparison(sourceGlyphBounds, candidateGlyphBounds) {
    var records = [];
    var index;
    for (index = 0; index < sourceGlyphBounds.length; index += 1) {
      records.push({
        index: index,
        source: boundsRecord(sourceGlyphBounds[index]),
        candidate: boundsRecord(candidateGlyphBounds[index]),
        widthDelta: round(
          width(candidateGlyphBounds[index]) - width(sourceGlyphBounds[index])
        ),
        leftDelta: round(
          Number(candidateGlyphBounds[index][0]) -
          Number(sourceGlyphBounds[index][0])
        )
      });
    }
    return records;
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
  var sourceFile = new File(bundleDir.fsName + "/input/source-outline.ai");
  var inputFile = new File(bundleDir.fsName + "/input/base_templete.ai");
  var outputDir = new Folder(bundleDir.fsName + "/output");
  var outputAi = new File(outputDir.fsName + "/base_templete.ai");
  var outputPdf = new File(outputDir.fsName + "/property-type-ink-fit.pdf");
  var reportFile = new File(outputDir.fsName + "/property-type-ink-fit-report.json");
  var sourceDocument = null;
  var candidateDocument = null;
  var previousInteractionLevel = app.userInteractionLevel;

  try {
    if (!sourceFile.exists) throw new Error("Source outline AI not found: " + sourceFile.fsName);
    if (!inputFile.exists) throw new Error("Input AI not found: " + inputFile.fsName);
    if (!outputDir.exists && !outputDir.create()) {
      throw new Error("Cannot create output directory: " + outputDir.fsName);
    }

    app.userInteractionLevel = UserInteractionLevel.DONTDISPLAYALERTS;
    sourceDocument = app.open(sourceFile);
    var sourceOutline = findGroupItem(sourceDocument, SOURCE_OUTLINE_NAME);
    var sourceBounds = copyBounds(sourceOutline.visibleBounds);
    var sourceGlyphBounds = glyphBounds(sourceOutline);

    candidateDocument = app.open(inputFile);
    var propertyTypeFrame = findTextFrame(candidateDocument, "property_type");
    var priceFrame = findTextFrame(candidateDocument, "price");
    unlockItem(propertyTypeFrame);

    propertyTypeFrame.contents = REFERENCE_TEXT;
    propertyTypeFrame.opacity = 100;
    propertyTypeFrame.textRange.characterAttributes.textFont =
      app.textFonts.getByName(TARGET_FONT);
    propertyTypeFrame.textRange.characterAttributes.fillColor =
      priceFrame.textRange.characterAttributes.fillColor;
    propertyTypeFrame.textRange.characterAttributes.horizontalScale = 100;
    propertyTypeFrame.textRange.characterAttributes.verticalScale = 100;
    propertyTypeFrame.textRange.characterAttributes.tracking = 64;
    propertyTypeFrame.textRange.paragraphAttributes.justification =
      Justification.CENTER;

    fitFontSizeToInkHeight(propertyTypeFrame, height(sourceBounds));
    fitHorizontalScaleToGlyphWidths(propertyTypeFrame, sourceGlyphBounds);
    fitTrackingToInkWidth(propertyTypeFrame, width(sourceBounds));
    alignInkBounds(propertyTypeFrame, sourceBounds);

    var candidateInk = measureTextInk(propertyTypeFrame);

    replaceFile(outputAi);
    var aiOptions = new IllustratorSaveOptions();
    aiOptions.pdfCompatible = true;
    aiOptions.compressed = true;
    try { aiOptions.embedICCProfile = true; } catch (_) {}
    candidateDocument.saveAs(outputAi, aiOptions);

    replaceFile(outputPdf);
    var pdfOptions = new PDFSaveOptions();
    pdfOptions.compatibility = PDFCompatibility.ACROBAT8;
    pdfOptions.generateThumbnails = true;
    pdfOptions.embedICCProfile = true;
    pdfOptions.preserveEditability = true;
    pdfOptions.viewAfterSaving = false;
    pdfOptions.saveMultipleArtboards = false;
    candidateDocument.saveAs(outputPdf, pdfOptions);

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
      sourceOutlineName: SOURCE_OUTLINE_NAME,
      sourceInkBounds: boundsRecord(sourceBounds),
      candidateInkBounds: boundsRecord(candidateInk.bounds),
      candidateTextFrameVisibleBounds: boundsRecord(propertyTypeFrame.visibleBounds),
      glyphComparison: glyphComparison(
        sourceGlyphBounds,
        candidateInk.glyphBounds
      )
    });
  } finally {
    try {
      if (candidateDocument) {
        candidateDocument.close(SaveOptions.DONOTSAVECHANGES);
      }
    } catch (_) {}
    try {
      if (sourceDocument) sourceDocument.close(SaveOptions.DONOTSAVECHANGES);
    } catch (_) {}
    try { app.userInteractionLevel = previousInteractionLevel; } catch (_) {}
  }
}());
