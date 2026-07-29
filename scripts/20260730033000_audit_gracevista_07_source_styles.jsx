/*
 * gracevista-07 frozen sourceの代表文字属性を保存なしで記録する。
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
  function layerPath(item) {
    var names = [];
    var current = item.parent;
    while (current && current.typename !== "Document") {
      if (current.typename === "Layer") names.unshift(String(current.name || ""));
      current = current.parent;
    }
    return names.join("/");
  }
  function frameByName(documentRef, name) {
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
  function colorRecord(color) {
    var record = {typename: String(color && color.typename || "")};
    if (!color) return record;
    if (color.typename === "CMYKColor") {
      record.cyan = Number(color.cyan);
      record.magenta = Number(color.magenta);
      record.yellow = Number(color.yellow);
      record.black = Number(color.black);
    } else if (color.typename === "RGBColor") {
      record.red = Number(color.red);
      record.green = Number(color.green);
      record.blue = Number(color.blue);
    } else if (color.typename === "GrayColor") {
      record.gray = Number(color.gray);
    } else if (color.typename === "SpotColor") {
      record.tint = Number(color.tint);
      record.spotName = String(color.spot && color.spot.name || "");
      record.base = colorRecord(color.spot && color.spot.color);
    }
    return record;
  }
  function characterRecord(character) {
    var attributes = character.characterAttributes;
    return {
      text: String(character.contents || ""),
      fontName: String(attributes.textFont && attributes.textFont.name || ""),
      size: Number(attributes.size),
      leading: Number(attributes.leading),
      horizontalScale: Number(attributes.horizontalScale),
      verticalScale: Number(attributes.verticalScale),
      baselineShift: Number(attributes.baselineShift),
      tracking: Number(attributes.tracking),
      strokeWeight: Number(attributes.strokeWeight),
      overprintFill: Boolean(attributes.overprintFill),
      overprintStroke: Boolean(attributes.overprintStroke),
      fillColor: colorRecord(attributes.fillColor),
      strokeColor: colorRecord(attributes.strokeColor)
    };
  }
  function firstCharacter(frame, text, afterParagraphIndex) {
    var start = Number(afterParagraphIndex || 0);
    for (var paragraphIndex = start; paragraphIndex < frame.paragraphs.length; paragraphIndex++) {
      var paragraph = frame.paragraphs[paragraphIndex];
      for (var index = 0; index < paragraph.characters.length; index++) {
        if (String(paragraph.characters[index].contents || "") === text) {
          return paragraph.characters[index];
        }
      }
    }
    throw new Error("Character not found: " + text);
  }
  if (!invocationArguments || invocationArguments.length < 1) {
    throw new Error("Source AI path is required");
  }
  var sourceFile = new File(String(invocationArguments[0]));
  var documentRef = null;
  var previousLevel = app.userInteractionLevel;
  try {
    app.userInteractionLevel = UserInteractionLevel.DONTDISPLAYALERTS;
    documentRef = app.open(sourceFile);
    var life = frameByName(documentRef, "life_information_full");
    var feature = frameByName(documentRef, "feature_points_full");
    var report = {
      inputAi: sourceFile.fsName,
      life: {
        bullet: characterRecord(life.paragraphs[0].characters[0]),
        name: characterRecord(firstCharacter(life, "江", 0)),
        distance: characterRecord(firstCharacter(life, "約", 1))
      },
      feature: {
        bullet: characterRecord(feature.paragraphs[0].characters[0]),
        body: characterRecord(firstCharacter(feature, "フ", 0)),
        plus: characterRecord(firstCharacter(feature, "＋", 1))
      }
    };
    documentRef.close(SaveOptions.DONOTSAVECHANGES);
    documentRef = null;
    return stringify(report);
  } finally {
    if (documentRef) {
      try { documentRef.close(SaveOptions.DONOTSAVECHANGES); } catch (_) {}
    }
    try { app.userInteractionLevel = previousLevel; } catch (_) {}
  }
}(arguments));
