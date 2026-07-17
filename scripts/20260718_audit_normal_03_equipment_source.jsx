/* Read-only hierarchy audit for the normal-03 fixed equipment source. */
(function (invocationArguments) {
  function parseJson(text) {
    var source = String(text || "").replace(/^\uFEFF/, "");
    if (typeof JSON !== "undefined" && JSON.parse) return JSON.parse(source);
    return eval("(" + source + ")");
  }
  function stringifyJson(value) {
    if (typeof JSON !== "undefined" && JSON.stringify) return JSON.stringify(value, null, 2);
    if (value === null) return "null";
    if (typeof value === "string") return '"' + value.replace(/\\/g, "\\\\").replace(/"/g, '\\"') + '"';
    if (typeof value === "number" || typeof value === "boolean") return String(value);
    if (value instanceof Array) {
      var values = [];
      for (var arrayIndex = 0; arrayIndex < value.length; arrayIndex++) values.push(stringifyJson(value[arrayIndex]));
      return "[" + values.join(",") + "]";
    }
    var pairs = [];
    for (var key in value) if (value.hasOwnProperty(key)) pairs.push(stringifyJson(key) + ":" + stringifyJson(value[key]));
    return "{" + pairs.join(",") + "}";
  }
  function readJson(file) {
    file.encoding = "UTF-8";
    if (!file.open("r")) throw new Error("Cannot open config: " + file.fsName);
    var value = parseJson(file.read());
    file.close();
    return value;
  }
  function writeJson(file, value) {
    if (!file.parent.exists && !file.parent.create()) throw new Error("Cannot create folder: " + file.parent.fsName);
    file.encoding = "UTF-8";
    if (!file.open("w")) throw new Error("Cannot write report: " + file.fsName);
    file.write(stringifyJson(value) + "\n");
    file.close();
  }
  function resolvePath(value, baseFolder) {
    var raw = String(value || "");
    if (/^(\/|[A-Za-z]:[\\\/])/.test(raw)) return raw;
    return baseFolder.fsName + "/" + raw.replace(/^\.\//, "");
  }
  function number(value) { return Number(value || 0); }
  function itemBounds(item, artboard) {
    var raw = item.visibleBounds;
    var left = number(raw[0]) - number(artboard[0]);
    var top = number(artboard[1]) - number(raw[1]);
    var right = number(raw[2]) - number(artboard[0]);
    var bottom = number(artboard[1]) - number(raw[3]);
    return {left: left, top: top, right: right, bottom: bottom, width: right - left, height: bottom - top};
  }
  function intersects(left, right) {
    return Math.min(left.right, right.right) > Math.max(left.left, right.left) &&
      Math.min(left.bottom, right.bottom) > Math.max(left.top, right.top);
  }
  function contains(bounds, point) {
    return bounds.left <= point.x && bounds.right >= point.x && bounds.top <= point.y && bounds.bottom >= point.y;
  }
  function area(bounds) { return Math.abs(bounds.width * bounds.height); }
  function pathOf(item) {
    var names = [];
    var current = item;
    for (var depth = 0; current && depth < 30; depth++) {
      var type = String(current.typename || "");
      if (type === "Layer") names.unshift(String(current.name || ""));
      try { current = current.parent; } catch (_) { break; }
    }
    return names.join("/");
  }
  function directChildren(group, artboard) {
    var result = [];
    for (var index = 0; index < group.pageItems.length && index < 60; index++) {
      var item = group.pageItems[index];
      try {
        result.push({typename: String(item.typename || ""), name: String(item.name || ""), bounds: itemBounds(item, artboard)});
      } catch (_) {}
    }
    return result;
  }

  if (!invocationArguments || !invocationArguments.length) throw new Error("Config path is required");
  var configFile = new File(String(invocationArguments[0]));
  var config = readJson(configFile);
  var input = new File(resolvePath(config.inputAi, configFile.parent));
  var output = new File(resolvePath(config.outputJson, configFile.parent));
  if (!input.exists) throw new Error("Input AI not found: " + input.fsName);
  var documentRef = null;
  var report = {schemaVersion: 1, mode: "read_only", inputAi: input.fsName, status: "fail"};
  try {
    documentRef = app.open(input);
    var artboard = documentRef.artboards[documentRef.artboards.getActiveArtboardIndex()].artboardRect;
    var region = config.regionArtboardTopLeftPt;
    var required = config.requiredCentersArtboardTopLeftPt || [];
    report.artboard = {left: number(artboard[0]), top: number(artboard[1]), right: number(artboard[2]), bottom: number(artboard[3])};
    report.region = region;
    report.groups = [];
    for (var groupIndex = 0; groupIndex < documentRef.groupItems.length; groupIndex++) {
      var group = documentRef.groupItems[groupIndex];
      var bounds;
      try { bounds = itemBounds(group, artboard); } catch (_) { continue; }
      if (!intersects(bounds, region)) continue;
      var matches = [];
      for (var centerIndex = 0; centerIndex < required.length; centerIndex++) {
        if (contains(bounds, required[centerIndex])) matches.push(required[centerIndex].label || String(centerIndex));
      }
      report.groups.push({
        index: groupIndex,
        name: String(group.name || ""),
        note: String(group.note || ""),
        layerPath: pathOf(group),
        bounds: bounds,
        areaPt2: area(bounds),
        requiredCenterMatches: matches,
        directChildren: directChildren(group, artboard)
      });
    }
    report.groups.sort(function (left, right) { return right.requiredCenterMatches.length - left.requiredCenterMatches.length || left.areaPt2 - right.areaPt2; });
    report.status = "pass";
    writeJson(output, report);
    return "audited groups=" + report.groups.length;
  } catch (error) {
    report.error = String(error);
    try { writeJson(output, report); } catch (_) {}
    throw error;
  } finally {
    try { if (documentRef) documentRef.close(SaveOptions.DONOTSAVECHANGES); } catch (_) {}
  }
}(arguments));
