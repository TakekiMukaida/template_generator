/*
 * gracevista-06 sourceの交通3枠について、祖先groupとtop layer順をread-only exportする。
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
  function boundsRecord(item) {
    var bounds = item.visibleBounds;
    return {
      left: roundNumber(bounds[0]),
      top: roundNumber(bounds[1]),
      right: roundNumber(bounds[2]),
      bottom: roundNumber(bounds[3])
    };
  }
  function itemRecord(item) {
    var result = {
      typename: String(item.typename || ""),
      name: String(item.name || ""),
      uuid: String(item.uuid || ""),
      hidden: Boolean(item.hidden),
      locked: Boolean(item.locked),
      opacity: Number(item.opacity)
    };
    try { result.bounds = boundsRecord(item); } catch (_) {}
    try { result.clipped = Boolean(item.clipped); } catch (_) {}
    try { result.clipping = Boolean(item.clipping); } catch (_) {}
    try { result.zOrderPosition = Number(item.zOrderPosition); } catch (_) {}
    try { result.pageItemCount = Number(item.pageItems.length); } catch (_) {}
    return result;
  }
  function findUniqueFrame(documentRef, name) {
    var matches = [];
    for (var index = 0; index < documentRef.textFrames.length; index++) {
      if (String(documentRef.textFrames[index].name || "") === name) {
        matches.push(documentRef.textFrames[index]);
      }
    }
    if (matches.length !== 1) {
      throw new Error("Expected one frame " + name + ", found " + matches.length);
    }
    return matches[0];
  }
  function writeJson(file, payload) {
    if (!file.parent.exists && !file.parent.create()) {
      throw new Error("Cannot create output folder");
    }
    file.encoding = "UTF-8";
    if (!file.open("w")) throw new Error("Cannot open output");
    file.write(stringify(payload));
    file.close();
  }
  if (!invocationArguments || invocationArguments.length < 2) {
    throw new Error("input AI and output JSON are required");
  }
  var inputFile = new File(String(invocationArguments[0]));
  var outputFile = new File(String(invocationArguments[1]));
  var documentRef = null;
  try {
    documentRef = app.open(inputFile);
    var names = ["walking_time", "station_name", "route_display"];
    var frames = {};
    for (var frameIndex = 0; frameIndex < names.length; frameIndex++) {
      var frame = findUniqueFrame(documentRef, names[frameIndex]);
      var ancestors = [];
      var current = frame;
      while (current && current.typename !== "Document") {
        ancestors.push(itemRecord(current));
        current = current.parent;
      }
      var parentChildren = [];
      for (var childIndex = 0; childIndex < frame.parent.pageItems.length; childIndex++) {
        parentChildren.push(itemRecord(frame.parent.pageItems[childIndex]));
      }
      frames[names[frameIndex]] = {
        ancestors: ancestors,
        immediateParentChildren: parentChildren
      };
    }
    var layers = [];
    for (var layerIndex = 0; layerIndex < documentRef.layers.length; layerIndex++) {
      var layer = documentRef.layers[layerIndex];
      layers.push({
        index: layerIndex,
        name: String(layer.name || ""),
        visible: Boolean(layer.visible),
        printable: Boolean(layer.printable),
        locked: Boolean(layer.locked),
        zOrderPosition: Number(layer.zOrderPosition),
        pageItemCount: Number(layer.pageItems.length)
      });
    }
    writeJson(outputFile, {
      status: "pass",
      inputAi: inputFile.fsName,
      frames: frames,
      topLayers: layers
    });
    return outputFile.fsName;
  } finally {
    if (documentRef) {
      try { documentRef.close(SaveOptions.DONOTSAVECHANGES); } catch (_) {}
    }
  }
}(arguments));
