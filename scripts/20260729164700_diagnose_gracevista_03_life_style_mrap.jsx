/*
 * Frozen sourceの文字属性をv292のin-memory documentへ1項目ずつ適用する。
 * documentは保存せずに閉じ、MRAPを起こす属性を特定する。
 */
(function (invocationArguments) {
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
      for (var index = 0; index < value.length; index++) items.push(stringify(value[index]));
      return "[" + items.join(",") + "]";
    }
    var entries = [];
    for (var key in value) {
      if (value.hasOwnProperty(key)) entries.push(stringify(key) + ":" + stringify(value[key]));
    }
    return "{" + entries.join(",") + "}";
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

  function findFrame(documentRef, name) {
    var found = null;
    var count = 0;
    for (var index = 0; index < documentRef.textFrames.length; index++) {
      var frame = documentRef.textFrames[index];
      if (String(frame.name || "") === name && layerPath(frame) === "テキスト") {
        found = frame;
        count++;
      }
    }
    if (count !== 1) throw new Error(name + " count=" + count);
    return found;
  }

  function record(attributes) {
    return {
      fontName: String(attributes.textFont.name || ""),
      size: Number(attributes.size),
      leading: Number(attributes.leading),
      tracking: Number(attributes.tracking),
      horizontalScale: Number(attributes.horizontalScale),
      verticalScale: Number(attributes.verticalScale),
      baselineShift: Number(attributes.baselineShift)
    };
  }

  function attempt(results, label, callback) {
    try {
      callback();
      results.push({property: label, status: "pass"});
    } catch (error) {
      results.push({
        property: label,
        status: "fail",
        message: String(error),
        line: error && error.line ? Number(error.line) : null
      });
    }
  }

  if (!invocationArguments || invocationArguments.length < 2) {
    throw new Error("frozen and input paths are required");
  }
  var frozenFile = new File(String(invocationArguments[0]));
  var inputFile = new File(String(invocationArguments[1]));
  var frozenDocument = null;
  var inputDocument = null;
  try {
    frozenDocument = app.open(frozenFile);
    var sourceFrame = findFrame(frozenDocument, "life_information_full");
    var lines = String(sourceFrame.contents).replace(/\r\n/g, "\n")
      .replace(/\r/g, "\n").split("\n");
    var bulletPrefix = lines[0].match(/^\s*\u25A0\s*/);
    var nameIndex = bulletPrefix ? bulletPrefix[0].length : 0;
    while (nameIndex < lines[0].length && /\s/.test(lines[0].charAt(nameIndex))) nameIndex++;
    var distanceIndex = lines[0].length + 1;
    while (
      distanceIndex < String(sourceFrame.contents).length &&
      /\s/.test(String(sourceFrame.contents).charAt(distanceIndex))
    ) distanceIndex++;
    var nameRecord = record(sourceFrame.characters[nameIndex].characterAttributes);
    var distanceRecord = record(
      sourceFrame.characters[distanceIndex].characterAttributes
    );
    frozenDocument.close(SaveOptions.DONOTSAVECHANGES);
    frozenDocument = null;

    inputDocument = app.open(inputFile);
    var target = findFrame(inputDocument, "life_information_name").textRange;
    var attributes = target.characterAttributes;
    var results = [];
    var targetBefore = {
      name: record(attributes),
      distance: record(
        findFrame(inputDocument, "life_information_distance")
          .textRange.characterAttributes
      )
    };
    attempt(results, "textFont", function () {
      attributes.textFont = app.textFonts.getByName(nameRecord.fontName);
    });
    attempt(results, "size", function () { attributes.size = nameRecord.size; });
    attempt(results, "autoLeading", function () { attributes.autoLeading = false; });
    attempt(results, "leading", function () {
      attributes.leading = distanceRecord.leading * 2;
    });
    attempt(results, "tracking", function () {
      attributes.tracking = nameRecord.tracking;
    });
    attempt(results, "horizontalScale", function () {
      attributes.horizontalScale = nameRecord.horizontalScale;
    });
    attempt(results, "verticalScale", function () {
      attributes.verticalScale = nameRecord.verticalScale;
    });
    attempt(results, "baselineShift", function () {
      attributes.baselineShift = nameRecord.baselineShift;
    });
    var distanceTarget = findFrame(
      inputDocument,
      "life_information_distance"
    ).textRange;
    var distanceAttributes = distanceTarget.characterAttributes;
    attempt(results, "distance.textFont", function () {
      distanceAttributes.textFont = app.textFonts.getByName(distanceRecord.fontName);
    });
    attempt(results, "distance.size", function () {
      distanceAttributes.size = distanceRecord.size;
    });
    attempt(results, "distance.autoLeading", function () {
      distanceAttributes.autoLeading = false;
    });
    attempt(results, "distance.leading", function () {
      distanceAttributes.leading = distanceRecord.leading * 2;
    });
    attempt(results, "distance.tracking", function () {
      distanceAttributes.tracking = distanceRecord.tracking;
    });
    attempt(results, "distance.horizontalScale", function () {
      distanceAttributes.horizontalScale = distanceRecord.horizontalScale;
    });
    attempt(results, "distance.verticalScale", function () {
      distanceAttributes.verticalScale = distanceRecord.verticalScale;
    });
    attempt(results, "distance.baselineShift", function () {
      distanceAttributes.baselineShift = distanceRecord.baselineShift;
    });
    inputDocument.close(SaveOptions.DONOTSAVECHANGES);
    inputDocument = null;
    return stringify({
      source: {name: nameRecord, distance: distanceRecord},
      targetBefore: targetBefore,
      assignments: results
    });
  } finally {
    if (inputDocument) {
      try { inputDocument.close(SaveOptions.DONOTSAVECHANGES); } catch (_) {}
    }
    if (frozenDocument) {
      try { frozenDocument.close(SaveOptions.DONOTSAVECHANGES); } catch (_) {}
    }
  }
}(arguments));
