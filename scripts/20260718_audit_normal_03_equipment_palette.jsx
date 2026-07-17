/* Read-only color audit for a normal-03 legacy equipment group and component AI files. */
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
    if (value instanceof Array) { var values = []; for (var i = 0; i < value.length; i++) values.push(stringifyJson(value[i])); return "[" + values.join(",") + "]"; }
    var pairs = []; for (var key in value) if (value.hasOwnProperty(key)) pairs.push(stringifyJson(key) + ":" + stringifyJson(value[key]));
    return "{" + pairs.join(",") + "}";
  }
  function readJson(file) { file.encoding = "UTF-8"; if (!file.open("r")) throw new Error("Cannot open config: " + file.fsName); var value = parseJson(file.read()); file.close(); return value; }
  function writeJson(file, value) { if (!file.parent.exists && !file.parent.create()) throw new Error("Cannot create folder: " + file.parent.fsName); file.encoding = "UTF-8"; if (!file.open("w")) throw new Error("Cannot write report: " + file.fsName); file.write(stringifyJson(value) + "\n"); file.close(); }
  function resolvePath(value, baseFolder) { var raw = String(value || ""); if (/^(\/|[A-Za-z]:[\\\/])/.test(raw)) return raw; return baseFolder.fsName + "/" + raw.replace(/^\.\//, ""); }
  function number(value) { return Math.round(Number(value || 0) * 1000) / 1000; }
  function colorObject(color) {
    if (!color) return {model: "none"};
    var type = String(color.typename || "");
    if (type === "CMYKColor") return {model: "cmyk", cyan: number(color.cyan), magenta: number(color.magenta), yellow: number(color.yellow), black: number(color.black)};
    if (type === "RGBColor") return {model: "rgb", red: number(color.red), green: number(color.green), blue: number(color.blue)};
    if (type === "GrayColor") return {model: "gray", gray: number(color.gray)};
    if (type === "NoColor") return {model: "none"};
    return {model: type || "unknown"};
  }
  function addColor(counts, color) { var value = colorObject(color); var key = stringifyJson(value); if (!counts[key]) counts[key] = {color: value, count: 0}; counts[key].count++; }
  function sortedCounts(counts) { var values = []; for (var key in counts) if (counts.hasOwnProperty(key)) values.push(counts[key]); values.sort(function (a, b) { return b.count - a.count; }); return values; }
  function findGroup(doc, name) { for (var index = 0; index < doc.groupItems.length; index++) if (String(doc.groupItems[index].name || "") === String(name)) return doc.groupItems[index]; return null; }
  function auditContainer(container) {
    var result = {pathFillColors: {}, pathStrokeColors: {}, textFillColors: {}, textStrokeColors: {}, pathItemCount: 0, textFrameCount: 0};
    var paths = container.pathItems;
    for (var pathIndex = 0; pathIndex < paths.length; pathIndex++) { result.pathItemCount++; addColor(result.pathFillColors, paths[pathIndex].fillColor); addColor(result.pathStrokeColors, paths[pathIndex].strokeColor); }
    var texts = container.textFrames;
    for (var textIndex = 0; textIndex < texts.length; textIndex++) { result.textFrameCount++; try { addColor(result.textFillColors, texts[textIndex].textRange.characterAttributes.fillColor); } catch (_) {} try { addColor(result.textStrokeColors, texts[textIndex].textRange.characterAttributes.strokeColor); } catch (_) {} }
    result.pathFillColors = sortedCounts(result.pathFillColors); result.pathStrokeColors = sortedCounts(result.pathStrokeColors); result.textFillColors = sortedCounts(result.textFillColors); result.textStrokeColors = sortedCounts(result.textStrokeColors);
    return result;
  }
  if (!invocationArguments || !invocationArguments.length) throw new Error("Config path is required");
  var configFile = new File(String(invocationArguments[0]));
  var config = readJson(configFile);
  var output = new File(resolvePath(config.outputJson, configFile.parent));
  var template = new File(resolvePath(config.templateAi, configFile.parent));
  if (!template.exists) throw new Error("Template AI not found: " + template.fsName);
  var report = {schemaVersion: 1, mode: "read_only", templateAi: template.fsName, status: "fail", componentAssets: []};
  var opened = [];
  try {
    var templateDoc = app.open(template); opened.push(templateDoc);
    var legacy = findGroup(templateDoc, String(config.legacyGroupName || ""));
    if (!legacy) throw new Error("Legacy group not found: " + config.legacyGroupName);
    report.templateLegacyGroup = auditContainer(legacy);
    var assets = config.componentAssets || [];
    for (var assetIndex = 0; assetIndex < assets.length; assetIndex++) {
      var asset = assets[assetIndex];
      var assetFile = new File(resolvePath(asset.path, configFile.parent));
      if (!assetFile.exists) throw new Error("Component AI not found: " + assetFile.fsName);
      var assetDoc = app.open(assetFile); opened.push(assetDoc);
      report.componentAssets.push({key: asset.key, path: assetFile.fsName, audit: auditContainer(assetDoc)});
      assetDoc.close(SaveOptions.DONOTSAVECHANGES); opened.pop();
    }
    templateDoc.close(SaveOptions.DONOTSAVECHANGES); opened.pop();
    report.status = "pass";
    writeJson(output, report);
    return "audited components=" + report.componentAssets.length;
  } catch (error) {
    report.error = String(error);
    try { writeJson(output, report); } catch (_) {}
    throw error;
  } finally {
    for (var closeIndex = opened.length - 1; closeIndex >= 0; closeIndex--) try { opened[closeIndex].close(SaveOptions.DONOTSAVECHANGES); } catch (_) {}
  }
}(arguments));
