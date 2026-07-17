/* Read-only extractor for named and unnamed Illustrator TextFrames.
 *
 * Used only to establish the legacy source-reference's rendered literals
 * before a canonical 18-key visual-reference fixture is generated.
 */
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

  function round(value) {
    var number = Number(value);
    return isFinite(number) ? Math.round(number * 1000) / 1000 : null;
  }

  function escapeJson(value) {
    return String(value)
      .replace(/\\/g, "\\\\")
      .replace(/"/g, "\\\"")
      .replace(/\r/g, "\\r")
      .replace(/\n/g, "\\n")
      .replace(/\t/g, "\\t");
  }

  function stringify(value) {
    if (typeof JSON !== "undefined" && JSON.stringify) return JSON.stringify(value, null, 2);
    if (value === null) return "null";
    if (typeof value === "string") return '"' + escapeJson(value) + '"';
    if (typeof value === "number" || typeof value === "boolean") return String(value);
    if (value instanceof Array) {
      var items = [];
      for (var i = 0; i < value.length; i++) items.push(stringify(value[i]));
      return "[" + items.join(",") + "]";
    }
    var pairs = [];
    for (var key in value) if (value.hasOwnProperty(key)) pairs.push(stringify(String(key)) + ":" + stringify(value[key]));
    return "{" + pairs.join(",") + "}";
  }

  function layerPath(item) {
    var names = [];
    var node = item;
    while (node && node.parent) {
      node = node.parent;
      if (node.typename === "Layer") names.unshift(String(node.name || ""));
      if (node.typename === "Document") break;
    }
    return names.join("/");
  }

  if (!invocationArguments || invocationArguments.length < 1) throw new Error("Config path is required");
  var configFile = new File(String(invocationArguments[0]));
  var config = readJson(configFile);
  var inputFile = new File(resolvePath(config.inputAi, configFile.parent));
  var outputFile = new File(resolvePath(config.outputJson, configFile.parent));
  if (!inputFile.exists) throw new Error("Input AI not found: " + inputFile.fsName);

  var documentRef = null;
  var previousLevel = app.userInteractionLevel;
  try {
    app.userInteractionLevel = UserInteractionLevel.DONTDISPLAYALERTS;
    documentRef = app.open(inputFile);
    var frames = [];
    for (var index = 0; index < documentRef.textFrames.length; index++) {
      var frame = documentRef.textFrames[index];
      frames.push({
        index: index,
        name: String(frame.name || ""),
        contents: String(frame.contents || ""),
        layerPath: layerPath(frame),
        position: {x: round(frame.position[0]), y: round(frame.position[1])},
        visibleBounds: {left: round(frame.visibleBounds[0]), top: round(frame.visibleBounds[1]), right: round(frame.visibleBounds[2]), bottom: round(frame.visibleBounds[3])}
      });
    }
    var result = {inputAi: inputFile.fsName, frameCount: frames.length, frames: frames};
    if (!outputFile.parent.exists && !outputFile.parent.create()) throw new Error("Cannot create output directory");
    outputFile.encoding = "UTF-8";
    if (!outputFile.open("w")) throw new Error("Cannot write output: " + outputFile.fsName);
    outputFile.write(stringify(result) + "\n");
    outputFile.close();
    return outputFile.fsName;
  } finally {
    try { if (documentRef) documentRef.close(SaveOptions.DONOTSAVECHANGES); } catch (_) {}
    try { app.userInteractionLevel = previousLevel; } catch (_) {}
  }
}(arguments));
