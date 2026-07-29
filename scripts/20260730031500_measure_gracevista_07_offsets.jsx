/*
 * gracevista-07のfresh source行を一時アウトライン化し、字形の実座標だけを測る。
 * AIは保存せず、文書をDONOTSAVECHANGESで閉じる。
 */
(function (invocationArguments) {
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
  function writeJson(file, payload) {
    if (!file.parent.exists && !file.parent.create()) {
      throw new Error("Cannot create evidence folder");
    }
    file.encoding = "UTF-8";
    if (!file.open("w")) throw new Error("Cannot write evidence");
    file.write(stringify(payload));
    file.close();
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
    var matches = [];
    for (var index = 0; index < documentRef.textFrames.length; index++) {
      var frame = documentRef.textFrames[index];
      if (
        String(frame.name || "") === name &&
        layerPath(frame) === "テキスト"
      ) matches.push(frame);
    }
    if (matches.length !== 1) {
      throw new Error("Expected one source frame " + name + ", found " + matches.length);
    }
    return matches[0];
  }
  function splitLines(value) {
    return String(value || "").replace(/\r\n/g, "\n")
      .replace(/\r/g, "\n").split("\n");
  }
  function leafBounds(item, rows) {
    if (
      item.typename === "GroupItem" &&
      item.pageItems &&
      item.pageItems.length
    ) {
      for (var index = 0; index < item.pageItems.length; index++) {
        leafBounds(item.pageItems[index], rows);
      }
      return;
    }
    try {
      var record = boundsRecord(item.visibleBounds);
      record.typename = String(item.typename || "");
      rows.push(record);
    } catch (_) {}
  }
  function measureLine(frame, line, lineIndex, leading) {
    var duplicate = frame.duplicate();
    duplicate.contents = line;
    duplicate.position = [
      Number(frame.position[0]),
      Number(frame.position[1]) - Number(lineIndex) * Number(leading)
    ];
    var textBounds = boundsRecord(duplicate.visibleBounds);
    var outline = duplicate.createOutline();
    var rows = [];
    leafBounds(outline, rows);
    rows.sort(function (left, right) {
      if (left.left !== right.left) return left.left - right.left;
      return right.top - left.top;
    });
    var outlineBounds = boundsRecord(outline.visibleBounds);
    outline.remove();
    return {
      lineIndex: lineIndex,
      sourceText: line,
      textBounds: textBounds,
      outlineBounds: outlineBounds,
      leafBoundsLeftToRight: rows
    };
  }
  if (!invocationArguments || invocationArguments.length < 2) {
    throw new Error("inputAi and outputJson are required");
  }
  var inputFile = new File(String(invocationArguments[0]));
  var outputFile = new File(String(invocationArguments[1]));
  if (!inputFile.exists) throw new Error("Input AI not found");
  var documentRef = null;
  var previousLevel = app.userInteractionLevel;
  try {
    app.userInteractionLevel = UserInteractionLevel.DONTDISPLAYALERTS;
    documentRef = app.open(inputFile);
    var names = ["life_information_full", "feature_points_full"];
    var result = {status: "pass", inputAi: inputFile.fsName, frames: {}};
    for (var nameIndex = 0; nameIndex < names.length; nameIndex++) {
      var name = names[nameIndex];
      var frame = findFrame(documentRef, name);
      var leading = Number(frame.textRange.characterAttributes.leading);
      var lines = splitLines(frame.contents);
      var measurements = [];
      for (var lineIndex = 0; lineIndex < lines.length; lineIndex++) {
        measurements.push(measureLine(frame, lines[lineIndex], lineIndex, leading));
      }
      result.frames[name] = {
        sourcePosition: {
          x: roundNumber(frame.position[0]),
          y: roundNumber(frame.position[1])
        },
        sourceVisibleBounds: boundsRecord(frame.visibleBounds),
        sourceLeadingPt: roundNumber(leading),
        sourceLines: lines,
        lineMeasurements: measurements
      };
      if (name === "life_information_full") {
        var lifeNames = [];
        var lifeDistances = [];
        for (var lifeIndex = 0; lifeIndex < lines.length; lifeIndex += 2) {
          lifeNames.push(lines[lifeIndex].replace(/^\s*\u25A0\s+/, ""));
          lifeDistances.push(lines[lifeIndex + 1].replace(/^\s+/, ""));
        }
        result.frames[name].derivedMeasurements = {
          namesAtSourceAnchor: measureLine(
            frame,
            lifeNames.join("\r"),
            0,
            leading * 2
          ),
          distancesAtSourceAnchor: measureLine(
            frame,
            lifeDistances.join("\r"),
            0,
            leading * 2
          ),
          bulletsAtSourceAnchor: measureLine(
            frame,
            ["\u25A0", "\u25A0", "\u25A0", "\u25A0", "\u25A0"].join("\r"),
            0,
            leading * 2
          )
        };
      }
      if (name === "feature_points_full") {
        var fourthLines = [
          lines[0].replace(/^\s*\u25A0\s+/, ""),
          lines[1].replace(/^\s+/, "")
        ];
        result.frames[name].derivedMeasurements = {
          fourthAtSourceAnchor: measureLine(
            frame,
            fourthLines.join("\r"),
            0,
            leading
          ),
          fifthAtSourceAnchor: measureLine(
            frame,
            lines[2].replace(/^\s*\u25A0\s+/, ""),
            0,
            leading
          ),
          bulletsAtSourceAnchor: measureLine(
            frame,
            "\u25A0\r\r\u25A0",
            0,
            leading
          )
        };
      }
    }
    writeJson(outputFile, result);
    documentRef.close(SaveOptions.DONOTSAVECHANGES);
    documentRef = null;
    return outputFile.fsName;
  } finally {
    if (documentRef) {
      try { documentRef.close(SaveOptions.DONOTSAVECHANGES); } catch (_) {}
    }
    try { app.userInteractionLevel = previousLevel; } catch (_) {}
  }
}(arguments));
