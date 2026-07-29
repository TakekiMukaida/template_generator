/*
 * gracevista-4 frozen sourceのbullet/name/distance文字属性を保存なしで記録する。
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
  function optionalFrameByName(documentRef, name) {
    var found = null;
    var count = 0;
    for (var index = 0; index < documentRef.textFrames.length; index++) {
      var frame = documentRef.textFrames[index];
      if (String(frame.name || "") === name && layerPath(frame) === "テキスト") {
        found = frame;
        count++;
      }
    }
    if (count > 1) throw new Error(name + " count=" + count);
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
  function boundsRecord(bounds) {
    return {
      left: Number(bounds[0]),
      top: Number(bounds[1]),
      right: Number(bounds[2]),
      bottom: Number(bounds[3])
    };
  }
  function frameRecord(frame, character) {
    return {
      position: [Number(frame.position[0]), Number(frame.position[1])],
      geometricBounds: boundsRecord(frame.geometricBounds),
      visibleBounds: boundsRecord(frame.visibleBounds),
      character: characterRecord(character)
    };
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
    var sourceFrame = optionalFrameByName(documentRef, "life_information_full");
    var report;
    if (sourceFrame) {
      var contents = String(sourceFrame.contents || "");
      var nameIndex = contents.indexOf("千");
      var distanceIndex = contents.indexOf("約");
      if (nameIndex < 0 || distanceIndex < 0) {
        throw new Error("Source life sample characters are missing");
      }
      report = {
        inputAi: sourceFile.fsName,
        bullet: frameRecord(sourceFrame, sourceFrame.characters[0]),
        name: frameRecord(sourceFrame, sourceFrame.characters[nameIndex]),
        distance: frameRecord(sourceFrame, sourceFrame.characters[distanceIndex])
      };
    } else {
      var bulletFrame = frameByName(
        documentRef,
        "life_information_bullets_fixed"
      );
      var nameFrame = frameByName(documentRef, "life_information_name");
      var distanceFrame = frameByName(documentRef, "life_information_distance");
      report = {
        inputAi: sourceFile.fsName,
        bullet: frameRecord(bulletFrame, bulletFrame.characters[0]),
        name: frameRecord(nameFrame, nameFrame.characters[0]),
        distance: frameRecord(distanceFrame, distanceFrame.characters[0])
      };
    }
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
