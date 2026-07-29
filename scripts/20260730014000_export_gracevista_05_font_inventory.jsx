/*
 * gracevista-05 Gate 1用のread-only全TextFrame font inventory。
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
    if (!file.open("r")) throw new Error("Cannot open config: " + file.fsName);
    var result = parseJson(file.read());
    file.close();
    return result;
  }

  function writeJson(file, payload) {
    if (!file.parent.exists && !file.parent.create()) {
      throw new Error("Cannot create output folder: " + file.parent.fsName);
    }
    file.encoding = "UTF-8";
    if (!file.open("w")) throw new Error("Cannot write output: " + file.fsName);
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

  function sortedKeys(object) {
    var keys = [];
    for (var key in object) {
      if (object.hasOwnProperty(key)) keys.push(key);
    }
    keys.sort();
    return keys;
  }

  if (!invocationArguments || !invocationArguments.length) {
    throw new Error("Config path is required");
  }
  var configFile = new File(String(invocationArguments[0]));
  var config = readJson(configFile);
  var inputFile = new File(String(config.inputAi));
  var outputFile = new File(String(config.outputJson));
  if (!inputFile.exists) throw new Error("Input AI missing: " + inputFile.fsName);
  if (outputFile.exists) throw new Error("Refusing overwrite: " + outputFile.fsName);

  var previousLevel = app.userInteractionLevel;
  var documentRef = null;
  try {
    app.userInteractionLevel = UserInteractionLevel.DONTDISPLAYALERTS;
    documentRef = app.open(inputFile);
    var globalCounts = {};
    var frames = [];
    var unresolvedCharacterCount = 0;
    for (var frameIndex = 0; frameIndex < documentRef.textFrames.length; frameIndex++) {
      var frame = documentRef.textFrames[frameIndex];
      var frameCounts = {};
      var characterCount = frame.characters.length;
      if (characterCount === 0) {
        try {
          var emptyFont = String(frame.textRange.characterAttributes.textFont.name || "");
          if (emptyFont) frameCounts[emptyFont] = 1;
        } catch (_) {
          unresolvedCharacterCount++;
        }
      }
      for (var characterIndex = 0; characterIndex < characterCount; characterIndex++) {
        try {
          var fontName = String(
            frame.characters[characterIndex].characterAttributes.textFont.name || ""
          );
          if (!fontName) {
            unresolvedCharacterCount++;
          } else {
            frameCounts[fontName] = Number(frameCounts[fontName] || 0) + 1;
            globalCounts[fontName] = Number(globalCounts[fontName] || 0) + 1;
          }
        } catch (_) {
          unresolvedCharacterCount++;
        }
      }
      frames.push({
        name: String(frame.name || ""),
        layerPath: layerPath(frame),
        characterCount: characterCount,
        fonts: sortedKeys(frameCounts)
      });
    }
    var fontNames = sortedKeys(globalCounts);
    var inventory = [];
    for (var fontIndex = 0; fontIndex < fontNames.length; fontIndex++) {
      inventory.push({
        postScriptName: fontNames[fontIndex],
        characterCount: globalCounts[fontNames[fontIndex]]
      });
    }
    writeJson(outputFile, {
      schemaVersion: 1,
      status: unresolvedCharacterCount === 0 ? "pass" : "fail",
      inputAi: inputFile.fsName,
      textFrameCount: documentRef.textFrames.length,
      inventory: inventory,
      unresolvedCharacterCount: unresolvedCharacterCount,
      frames: frames,
      releaseReady: false
    });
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
