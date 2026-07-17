/* Audit per-character typography for named TextFrames in one or more AI files. */
(function (invocationArguments) {
  function parseJson(text) {
    var cleaned = String(text || "").replace(/^\uFEFF/, "");
    if (typeof JSON !== "undefined" && JSON.parse) return JSON.parse(cleaned);
    return eval("(" + cleaned + ")");
  }

  function readJson(file) {
    file.encoding = "UTF-8";
    if (!file.open("r")) throw new Error("Cannot open config: " + file.fsName);
    var value = parseJson(file.read());
    file.close();
    return value;
  }

  function resolvePath(value, baseFolder) {
    var raw = String(value || "");
    if (/^(\/|[A-Za-z]:[\\\/])/.test(raw)) return raw;
    return baseFolder.fsName + "/" + raw.replace(/^\.\//, "");
  }

  function roundNumber(value) {
    var number = Number(value);
    return isFinite(number) ? Math.round(number * 1000) / 1000 : null;
  }

  function stringifyJson(value) {
    if (typeof JSON !== "undefined" && JSON.stringify) return JSON.stringify(value, null, 2);
    return legacyStringify(value, 0);
  }

  function legacyStringify(value, depth) {
    if (value === null) return "null";
    var valueType = typeof value;
    if (valueType === "string") {
      return '"' + value
        .replace(/\\/g, "\\\\")
        .replace(/"/g, '\\"')
        .replace(/\r/g, "\\r")
        .replace(/\n/g, "\\n")
        .replace(/\t/g, "\\t") + '"';
    }
    if (valueType === "number") return isFinite(value) ? String(value) : "null";
    if (valueType === "boolean") return value ? "true" : "false";
    if (value instanceof Array) {
      var arrayParts = [];
      for (var arrayIndex = 0; arrayIndex < value.length; arrayIndex++) {
        arrayParts.push(legacyStringify(value[arrayIndex], depth + 1));
      }
      return "[" + arrayParts.join(",") + "]";
    }
    var objectParts = [];
    for (var key in value) {
      if (!value.hasOwnProperty(key)) continue;
      objectParts.push(legacyStringify(String(key), depth + 1) + ":" + legacyStringify(value[key], depth + 1));
    }
    return "{" + objectParts.join(",") + "}";
  }

  function boundsObject(bounds) {
    return {
      left: roundNumber(bounds[0]),
      top: roundNumber(bounds[1]),
      right: roundNumber(bounds[2]),
      bottom: roundNumber(bounds[3])
    };
  }

  function colorObject(color) {
    if (!color) return null;
    var typename = String(color.typename || "");
    var output = {typename: typename};
    if (typename === "CMYKColor") {
      output.cyan = roundNumber(color.cyan);
      output.magenta = roundNumber(color.magenta);
      output.yellow = roundNumber(color.yellow);
      output.black = roundNumber(color.black);
    } else if (typename === "RGBColor") {
      output.red = roundNumber(color.red);
      output.green = roundNumber(color.green);
      output.blue = roundNumber(color.blue);
    } else if (typename === "GrayColor") {
      output.gray = roundNumber(color.gray);
    } else if (typename === "SpotColor") {
      output.tint = roundNumber(color.tint);
      try { output.spotName = String(color.spot.name || ""); } catch (_) { output.spotName = ""; }
    }
    return output;
  }

  function findNamedFrames(documentRef, names) {
    var requested = {};
    var includeAll = names.length === 0;
    for (var nameIndex = 0; nameIndex < names.length; nameIndex++) {
      requested[String(names[nameIndex])] = true;
    }
    var frames = [];
    for (var frameIndex = 0; frameIndex < documentRef.textFrames.length; frameIndex++) {
      var frame = documentRef.textFrames[frameIndex];
      var name = String(frame.name || "");
      if (!includeAll && !requested[name]) continue;
      var characters = [];
      for (var characterIndex = 0; characterIndex < frame.characters.length; characterIndex++) {
        var character = frame.characters[characterIndex];
        var attributes = character.characterAttributes;
        var characterBounds = null;
        try { characterBounds = boundsObject(character.geometricBounds); } catch (_) {}
        characters.push({
          index: characterIndex,
          text: String(character.contents || ""),
          postScriptName: String(attributes.textFont && attributes.textFont.name || ""),
          fontSize: roundNumber(attributes.size),
          horizontalScale: roundNumber(attributes.horizontalScale),
          verticalScale: roundNumber(attributes.verticalScale),
          baselineShift: roundNumber(attributes.baselineShift),
          tracking: roundNumber(attributes.tracking),
          leading: roundNumber(attributes.leading),
          fillColor: colorObject(attributes.fillColor),
          strokeColor: colorObject(attributes.strokeColor),
          strokeWeight: roundNumber(attributes.strokeWeight),
          overprintFill: Boolean(attributes.overprintFill),
          overprintStroke: Boolean(attributes.overprintStroke),
          geometricBounds: characterBounds
        });
      }
      frames.push({
        name: name,
        contents: String(frame.contents || ""),
        position: {x: roundNumber(frame.position[0]), y: roundNumber(frame.position[1])},
        geometricBounds: boundsObject(frame.geometricBounds),
        visibleBounds: boundsObject(frame.visibleBounds),
        characters: characters
      });
    }
    return frames;
  }

  if (!invocationArguments || !invocationArguments.length) throw new Error("Config path is required");
  var configFile = new File(String(invocationArguments[0]));
  var config = readJson(configFile);
  var documents = config.documents || [];
  var names = config.names || [];
  var results = [];
  var previousLevel = app.userInteractionLevel;
  try {
    app.userInteractionLevel = UserInteractionLevel.DONTDISPLAYALERTS;
    for (var documentIndex = 0; documentIndex < documents.length; documentIndex++) {
      var documentSpec = documents[documentIndex] || {};
      var inputFile = new File(resolvePath(documentSpec.inputAi, configFile.parent));
      if (!inputFile.exists) throw new Error("Input AI not found: " + inputFile.fsName);
      var documentRef = app.open(inputFile);
      try {
        results.push({
          label: String(documentSpec.label || inputFile.name),
          inputAi: inputFile.fsName,
          frames: findNamedFrames(documentRef, names)
        });
      } finally {
        documentRef.close(SaveOptions.DONOTSAVECHANGES);
      }
    }
  } finally {
    app.userInteractionLevel = previousLevel;
  }

  var outputFile = new File(resolvePath(config.outputJson, configFile.parent));
  if (!outputFile.parent.exists) outputFile.parent.create();
  outputFile.encoding = "UTF-8";
  if (!outputFile.open("w")) throw new Error("Cannot write audit: " + outputFile.fsName);
  outputFile.write(stringifyJson({documents: results}));
  outputFile.close();
  return outputFile.fsName;
}(
  typeof AUDIT_TEXT_CHARACTER_STYLES_ARGUMENTS !== "undefined" ?
    AUDIT_TEXT_CHARACTER_STYLES_ARGUMENTS :
    (typeof arguments !== "undefined" ? arguments : [])
));
