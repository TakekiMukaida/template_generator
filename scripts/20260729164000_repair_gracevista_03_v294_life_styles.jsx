/*
 * gracevista-3の失敗済みv292から新しいimmutable successorを生成する。
 * frozen sourceはscalar style evidenceだけを取得して閉じ、document間object参照を持ち越さない。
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
      var values = [];
      for (var index = 0; index < value.length; index++) values.push(stringify(value[index]));
      return "[" + values.join(",") + "]";
    }
    var entries = [];
    for (var key in value) {
      if (value.hasOwnProperty(key)) entries.push(stringify(key) + ":" + stringify(value[key]));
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

  function scalar(value) {
    var number = Number(value);
    return isFinite(number) ? number : null;
  }

  function rounded(value) {
    var number = scalar(value);
    return number === null ? null : Math.round(number * 1000) / 1000;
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

  function findUniqueTextFrame(documentRef, name, expectedLayerPath) {
    var matches = [];
    for (var index = 0; index < documentRef.textFrames.length; index++) {
      var frame = documentRef.textFrames[index];
      if (
        String(frame.name || "") === String(name) &&
        layerPath(frame) === expectedLayerPath
      ) matches.push(frame);
    }
    if (matches.length !== 1) {
      throw new Error(
        "Expected one TextFrame " + expectedLayerPath + "/" + name +
        ", found " + matches.length
      );
    }
    return matches[0];
  }

  function firstNonSpaceIndex(line) {
    for (var index = 0; index < line.length; index++) {
      if (!/\s/.test(line.charAt(index))) return index;
    }
    return -1;
  }

  function sourceCharacterIndices(contents) {
    var normalized = String(contents || "").replace(/\r\n/g, "\n").replace(/\r/g, "\n");
    var lines = normalized.split("\n");
    if (lines.length < 2) throw new Error("Frozen life-information source has too few lines");
    var bulletPrefix = lines[0].match(/^\s*\u25A0\s*/);
    var nameStart = firstNonSpaceIndex(lines[0].replace(/^\s*\u25A0\s*/, ""));
    var distanceStart = firstNonSpaceIndex(lines[1]);
    if (nameStart < 0 || distanceStart < 0) throw new Error("Frozen style anchors are empty");
    return {
      name: (bulletPrefix ? bulletPrefix[0].length : 0) + nameStart,
      distance: lines[0].length + 1 + distanceStart
    };
  }

  function attributeRecord(attributes) {
    return {
      textFont: String(attributes.textFont.name || ""),
      size: rounded(attributes.size),
      leading: rounded(attributes.leading),
      tracking: rounded(attributes.tracking),
      horizontalScale: rounded(attributes.horizontalScale),
      verticalScale: rounded(attributes.verticalScale),
      baselineShift: rounded(attributes.baselineShift)
    };
  }

  function applyRecord(targetRange, record, doubleLeading) {
    var attributes = targetRange.characterAttributes;
    attributes.textFont = app.textFonts.getByName(record.textFont);
    if (record.size !== null) attributes.size = record.size;
    attributes.autoLeading = false;
    attributes.leading = doubleLeading;
    if (record.tracking !== null) attributes.tracking = record.tracking;
    if (record.horizontalScale !== null) {
      attributes.horizontalScale = record.horizontalScale;
    }
    if (record.verticalScale !== null) {
      attributes.verticalScale = record.verticalScale;
    }
    if (record.baselineShift !== null) {
      attributes.baselineShift = record.baselineShift;
    }
  }

  function saveAi(documentRef, outputFile) {
    if (outputFile.exists) throw new Error("Refusing to overwrite output AI");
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
  var frozenFile = new File(resolvePath(config.frozenSourceAi, configFile.parent));
  var inputFile = new File(resolvePath(config.inputAi, configFile.parent));
  var outputFile = new File(resolvePath(config.outputAi, configFile.parent));
  var reportFile = new File(resolvePath(config.reportJson, configFile.parent));
  if (!frozenFile.exists) throw new Error("Frozen source AI not found");
  if (!inputFile.exists) throw new Error("Input AI not found");
  if (outputFile.exists) throw new Error("Refusing to overwrite output AI");

  var frozenDocument = null;
  var inputDocument = null;
  var reopenedDocument = null;
  try {
    frozenDocument = app.open(frozenFile);
    var frozenFrame = findUniqueTextFrame(frozenDocument, "life_information_full", "テキスト");
    var indices = sourceCharacterIndices(frozenFrame.contents);
    var nameRecord = attributeRecord(
      frozenFrame.characters[indices.name].characterAttributes
    );
    var distanceRecord = attributeRecord(
      frozenFrame.characters[indices.distance].characterAttributes
    );
    var sourceLeading = distanceRecord.leading;
    if (sourceLeading === null || sourceLeading <= 0) {
      sourceLeading = distanceRecord.size * 1.2;
    }
    frozenDocument.close(SaveOptions.DONOTSAVECHANGES);
    frozenDocument = null;

    inputDocument = app.open(inputFile);
    var nameFrame = findUniqueTextFrame(inputDocument, "life_information_name", "テキスト");
    var distanceFrame = findUniqueTextFrame(
      inputDocument,
      "life_information_distance",
      "テキスト"
    );
    var before = {
      name: attributeRecord(nameFrame.textRange.characterAttributes),
      distance: attributeRecord(distanceFrame.textRange.characterAttributes)
    };
    applyRecord(nameFrame.textRange, nameRecord, sourceLeading * 2);
    applyRecord(distanceFrame.textRange, distanceRecord, sourceLeading * 2);
    saveAi(inputDocument, outputFile);
    inputDocument.close(SaveOptions.DONOTSAVECHANGES);
    inputDocument = null;
    $.sleep(750);

    reopenedDocument = app.open(outputFile);
    var reopenedName = findUniqueTextFrame(
      reopenedDocument,
      "life_information_name",
      "テキスト"
    );
    var reopenedDistance = findUniqueTextFrame(
      reopenedDocument,
      "life_information_distance",
      "テキスト"
    );
    writeJson(reportFile, {
      schemaVersion: 1,
      status: "pass",
      frozenSourceAi: frozenFile.fsName,
      inputAi: inputFile.fsName,
      outputAi: outputFile.fsName,
      inputSaved: false,
      saveCount: 1,
      reopened: true,
      sourceLeadingPt: rounded(sourceLeading),
      doubleLeadingPt: rounded(sourceLeading * 2),
      frozenStyles: {name: nameRecord, distance: distanceRecord},
      before: before,
      afterReopen: {
        name: attributeRecord(reopenedName.textRange.characterAttributes),
        distance: attributeRecord(reopenedDistance.textRange.characterAttributes)
      }
    });
    reopenedDocument.close(SaveOptions.DONOTSAVECHANGES);
    reopenedDocument = null;
    return reportFile.fsName;
  } finally {
    if (inputDocument) {
      try { inputDocument.close(SaveOptions.DONOTSAVECHANGES); } catch (_) {}
    }
    if (frozenDocument) {
      try { frozenDocument.close(SaveOptions.DONOTSAVECHANGES); } catch (_) {}
    }
    if (reopenedDocument) {
      try { reopenedDocument.close(SaveOptions.DONOTSAVECHANGES); } catch (_) {}
    }
  }
}(arguments));
