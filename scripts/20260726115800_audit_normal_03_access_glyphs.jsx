/* normal-03の駅名・徒歩数値・分の字形boundsを、非保存で監査する。 */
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
      var values = [];
      for (var index = 0; index < value.length; index++) {
        values.push(stringify(value[index]));
      }
      return "[" + values.join(",") + "]";
    }
    var entries = [];
    for (var key in value) {
      if (value.hasOwnProperty(key)) {
        entries.push(stringify(key) + ":" + stringify(value[key]));
      }
    }
    return "{" + entries.join(",") + "}";
  }

  function writeJson(file, value) {
    file.encoding = "UTF-8";
    if (!file.open("w")) throw new Error("レポートを書けません: " + file.fsName);
    file.write(stringify(value));
    file.close();
  }

  function boundsRecord(bounds) {
    return {
      left: Number(bounds[0]),
      top: Number(bounds[1]),
      right: Number(bounds[2]),
      bottom: Number(bounds[3]),
      width: Number(bounds[2]) - Number(bounds[0]),
      height: Number(bounds[1]) - Number(bounds[3])
    };
  }

  function findNamedTextFrame(documentRef, name) {
    var matches = [];
    for (var index = 0; index < documentRef.textFrames.length; index++) {
      if (String(documentRef.textFrames[index].name || "") === String(name)) {
        matches.push(documentRef.textFrames[index]);
      }
    }
    if (matches.length !== 1) {
      throw new Error("TextFrame count " + name + "=" + matches.length);
    }
    return matches[0];
  }

  function namedGroupCount(documentRef, name) {
    var count = 0;
    for (var index = 0; index < documentRef.groupItems.length; index++) {
      if (String(documentRef.groupItems[index].name || "") === String(name)) {
        count++;
      }
    }
    return count;
  }

  function namedTextFrameCount(documentRef, name) {
    var count = 0;
    for (var index = 0; index < documentRef.textFrames.length; index++) {
      if (String(documentRef.textFrames[index].name || "") === String(name)) {
        count += 1;
      }
    }
    return count;
  }

  function collectOutlineRecords(item, records) {
    var itemType = String(item.typename || "");
    if (itemType === "CompoundPathItem" || itemType === "PathItem") {
      records.push(boundsRecord(item.visibleBounds));
      return;
    }
    if (itemType !== "GroupItem") return;
    for (var index = 0; index < item.pageItems.length; index++) {
      if (item.pageItems[index].parent === item) {
        collectOutlineRecords(item.pageItems[index], records);
      }
    }
  }

  function outlinedGlyphRecords(frame) {
    var duplicate = frame.duplicate();
    var outline = duplicate.createOutline();
    var records = [];
    collectOutlineRecords(outline, records);
    records.sort(function (left, right) {
      return left.left - right.left;
    });
    outline.remove();
    return records;
  }

  function unionBounds(records) {
    if (!records.length) throw new Error("字形boundsがありません");
    var left = records[0].left;
    var top = records[0].top;
    var right = records[0].right;
    var bottom = records[0].bottom;
    for (var index = 1; index < records.length; index++) {
      left = Math.min(left, records[index].left);
      top = Math.max(top, records[index].top);
      right = Math.max(right, records[index].right);
      bottom = Math.min(bottom, records[index].bottom);
    }
    return {
      left: left,
      top: top,
      right: right,
      bottom: bottom,
      width: right - left,
      height: top - bottom
    };
  }

  if (!invocationArguments || invocationArguments.length < 2) {
    throw new Error("入力AIとレポートのパスが必要です");
  }
  var inputFile = new File(String(invocationArguments[0]));
  var reportFile = new File(String(invocationArguments[1]));
  if (!inputFile.exists) throw new Error("入力AIがありません: " + inputFile.fsName);

  var documentRef = null;
  try {
    app.userInteractionLevel = UserInteractionLevel.DONTDISPLAYALERTS;
    documentRef = app.open(inputFile);
    var walkingTime = findNamedTextFrame(documentRef, "walking_time");
    var stationName = findNamedTextFrame(documentRef, "station_name");
    var walkingText = String(walkingTime.contents || "").replace(/\r\n?/g, "\n");
    var digitMatch = walkingText.match(/^\d+/);
    var suffixIndex = walkingText.lastIndexOf("分");
    if (!digitMatch) throw new Error("徒歩数字がありません: " + walkingText);
    if (suffixIndex < 0) throw new Error("徒歩接尾辞がありません: " + walkingText);

    var glyphRecords = outlinedGlyphRecords(walkingTime);
    if (glyphRecords.length !== digitMatch[0].length + 1) {
      throw new Error(
        "徒歩字形数が不正です: expected=" +
        (digitMatch[0].length + 1) +
        " actual=" +
        glyphRecords.length
      );
    }
    var numericBounds = unionBounds(
      glyphRecords.slice(0, digitMatch[0].length)
    );
    var suffixBounds = glyphRecords[glyphRecords.length - 1];
    var stationGlyphRecords = outlinedGlyphRecords(stationName);
    var stationInkBounds = unionBounds(stationGlyphRecords);
    var numericFontSizes = [];
    for (var digitIndex = 0; digitIndex < digitMatch[0].length; digitIndex++) {
      numericFontSizes.push(
        Number(
          walkingTime.textRange.characters[digitIndex]
            .characterAttributes.size
        )
      );
    }

    writeJson(reportFile, {
      status: "pass",
      inputAi: inputFile.fsName,
      walkingTime: {
        finalText: walkingText,
        frameVisibleBounds: boundsRecord(walkingTime.visibleBounds),
        framePosition: {
          x: Number(walkingTime.position[0]),
          y: Number(walkingTime.position[1])
        },
        numericText: digitMatch[0],
        numericFontSizes: numericFontSizes,
        numericBounds: numericBounds,
        suffixText: "分",
        suffixFontSize: Number(
          walkingTime.textRange.characters[suffixIndex]
            .characterAttributes.size
        ),
        suffixBounds: suffixBounds,
        numericSuffixBottomDelta:
          Number(numericBounds.bottom) -
          Number(suffixBounds.bottom),
        staticWalkPrefixCount:
          namedGroupCount(documentRef, "static_walk_prefix_outline") +
          namedTextFrameCount(documentRef, "static_walk_prefix"),
        staticWalkSuffixCount: namedGroupCount(
          documentRef,
          "static_walk_suffix_outline"
        )
      },
      stationName: {
        finalText: String(stationName.contents || "").replace(/\r\n?/g, "\n"),
        characterCount: stationName.textRange.characters.length,
        fontSize: Number(
          stationName.textRange.characters[0].characterAttributes.size
        ),
        measurementMode: "outlined_glyph_visible_bounds",
        inkBounds: stationInkBounds,
        opticalBottom: stationInkBounds.bottom,
        frameVisibleBounds: boundsRecord(stationName.visibleBounds),
        framePosition: {
          x: Number(stationName.position[0]),
          y: Number(stationName.position[1])
        }
      }
    });

    documentRef.close(SaveOptions.DONOTSAVECHANGES);
    documentRef = null;
    return "normal-03 Access glyph audit=pass";
  } finally {
    if (documentRef) {
      try { documentRef.close(SaveOptions.DONOTSAVECHANGES); } catch (_) {}
    }
  }
}(arguments));
