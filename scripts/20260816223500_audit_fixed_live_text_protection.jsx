(function (scriptArguments) {
  function readText(file) {
    file.encoding = "UTF-8";
    if (!file.open("r")) throw new Error("Cannot read config: " + file.fsName);
    var value = file.read();
    file.close();
    return value;
  }

  function parseJson(text) { return eval("(" + text + ")"); }
  function escapeJson(value) {
    return String(value).replace(/\\/g, "\\\\").replace(/\"/g, "\\\"")
      .replace(/\r/g, "\\r").replace(/\n/g, "\\n").replace(/\t/g, "\\t");
  }
  function stringify(value) {
    if (value === null || value === undefined) return "null";
    if (typeof value === "string") return "\"" + escapeJson(value) + "\"";
    if (typeof value === "number" || typeof value === "boolean") return String(value);
    if (value instanceof Array) {
      var arrayValues = [];
      for (var arrayIndex = 0; arrayIndex < value.length; arrayIndex += 1) {
        arrayValues.push(stringify(value[arrayIndex]));
      }
      return "[" + arrayValues.join(",") + "]";
    }
    var entries = [];
    for (var key in value) {
      if (value.hasOwnProperty(key)) entries.push(stringify(key) + ":" + stringify(value[key]));
    }
    return "{" + entries.join(",") + "}";
  }
  function writeJson(file, value) {
    file.encoding = "UTF-8";
    if (!file.open("w")) throw new Error("Cannot write report: " + file.fsName);
    file.write(stringify(value));
    file.close();
  }
  function layerPath(item) {
    var names = [];
    var current = item.parent;
    while (current) {
      var typeName = String(current.typename || "");
      if (typeName === "Layer") names.unshift(String(current.name || ""));
      if (typeName === "Document") break;
      current = current.parent;
    }
    return names.join("/");
  }
  function matchingFrames(documentRef, name) {
    var matches = [];
    for (var index = 0; index < documentRef.textFrames.length; index += 1) {
      try {
        if (String(documentRef.textFrames[index].name || "") === name) {
          matches.push(documentRef.textFrames[index]);
        }
      } catch (_) {}
    }
    return matches;
  }
  function matchingPaths(documentRef, name) {
    var count = 0;
    for (var index = 0; index < documentRef.pathItems.length; index += 1) {
      try { if (String(documentRef.pathItems[index].name || "") === name) count += 1; } catch (_) {}
    }
    return count;
  }

  if (!scriptArguments || !scriptArguments.length) throw new Error("Config path is required");
  var config = parseJson(readText(new File(String(scriptArguments[0]))));
  if (app.documents.length !== 0) throw new Error("Refusing audit while documents are open");
  var documentRef = app.open(new File(config.inputAi));
  var issues = [];
  var records = [];
  try {
    var contract = config.contract;
    for (var itemIndex = 0; itemIndex < contract.items.length; itemIndex += 1) {
      var spec = contract.items[itemIndex];
      var frames = matchingFrames(documentRef, String(spec.name));
      var pathCount = matchingPaths(documentRef, String(spec.name));
      var record = {
        name: String(spec.name),
        textFrameCount: frames.length,
        pathItemCount: pathCount,
        contents: frames.length === 1 ? String(frames[0].contents || "") : null,
        layerPath: frames.length === 1 ? layerPath(frames[0]) : null,
        font: null
      };
      try { record.font = String(frames[0].characters[0].characterAttributes.textFont.name || ""); } catch (_) {}
      records.push(record);
      if (frames.length !== 1) issues.push("fixed TextFrame count mismatch: " + spec.name);
      if (pathCount !== 0) issues.push("fixed text must not have a runtime bound: " + spec.name);
      if (record.contents !== String(spec.contents)) issues.push("fixed text contents mismatch: " + spec.name);
      if (record.layerPath !== String(contract.layer)) issues.push("fixed text layer mismatch: " + spec.name);
      if (record.font !== String(spec.sourceStyle)) issues.push("fixed text font mismatch: " + spec.name);
    }
    var report = {
      schemaVersion: 1,
      status: issues.length ? "fail" : "pass",
      inputAi: config.inputAi,
      protectionLayer: contract.layer,
      runtimeProtectionMarker: contract.runtimeProtectionMarker,
      records: records,
      issues: issues
    };
    writeJson(new File(config.outputJson), report);
    if (issues.length) throw new Error(issues.join("; "));
    return "pass";
  } finally {
    try { documentRef.close(SaveOptions.DONOTSAVECHANGES); } catch (_) {}
  }
}(arguments));
