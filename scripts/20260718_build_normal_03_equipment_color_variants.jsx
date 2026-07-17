/*
 * Build normal-03-specific variants of the generic equipment icon assets.
 *
 * The generic residential runtime retains its generic cleanup/injection logic.
 * This script changes only copied component assets: remove each item card,
 * turn its white pictogram into the normal-03 green, and turn its white
 * caption into black.  Label assets retain their card/background in the
 * normal-03 green and use black lettering.
 */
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
    if (value instanceof Array) { var values = []; for (var index = 0; index < value.length; index++) values.push(stringifyJson(value[index])); return "[" + values.join(",") + "]"; }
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
    if (type === "SpotColor") return {model: "spot", spotName: String((color.spot && color.spot.name) || ""), tint: number(color.tint), base: colorObject(color.spot && color.spot.color)};
    if (type === "CMYKColor") return {model: "cmyk", cyan: number(color.cyan), magenta: number(color.magenta), yellow: number(color.yellow), black: number(color.black)};
    if (type === "RGBColor") return {model: "rgb", red: number(color.red), green: number(color.green), blue: number(color.blue)};
    if (type === "GrayColor") return {model: "gray", gray: number(color.gray)};
    if (type === "NoColor") return {model: "none"};
    return {model: type || "unknown"};
  }
  function colorKey(color) { return stringifyJson(colorObject(color)); }
  function isNoColor(color) { return String((color && color.typename) || "") === "NoColor"; }
  function baseColor(color) { return String((color && color.typename) || "") === "SpotColor" ? color.spot.color : color; }
  function isWhite(color) {
    var value = colorObject(baseColor(color));
    if (value.model === "rgb") return value.red >= 245 && value.green >= 245 && value.blue >= 245;
    if (value.model === "cmyk") return value.cyan <= 3 && value.magenta <= 3 && value.yellow <= 3 && value.black <= 3;
    if (value.model === "gray") return value.gray <= 3;
    return false;
  }
  function isNearBlack(color) {
    var value = colorObject(baseColor(color));
    if (value.model === "rgb") return value.red <= 35 && value.green <= 35 && value.blue <= 35;
    if (value.model === "cmyk") return value.black >= 85;
    if (value.model === "gray") return value.gray >= 85;
    return false;
  }
  function colorIsCandidateGreen(color) { return !isNoColor(color) && !isWhite(color) && !isNearBlack(color); }
  function areaOf(item) { try { var b = item.visibleBounds; return Math.abs((b[2] - b[0]) * (b[1] - b[3])); } catch (_) { return 0; } }
  function boundsOf(item) { var b = item.visibleBounds; return {left: b[0], top: b[1], right: b[2], bottom: b[3], width: b[2] - b[0], height: b[1] - b[3]}; }
  function largestArtworkBounds(paths) {
    var result = null;
    for (var index = 0; index < paths.length; index++) {
      var path = paths[index];
      if (path.hidden) continue;
      var bounds;
      try { bounds = boundsOf(path); } catch (_) { continue; }
      if (!result) result = {left: bounds.left, top: bounds.top, right: bounds.right, bottom: bounds.bottom};
      else { result.left = Math.min(result.left, bounds.left); result.top = Math.max(result.top, bounds.top); result.right = Math.max(result.right, bounds.right); result.bottom = Math.min(result.bottom, bounds.bottom); }
    }
    if (!result) return null;
    result.width = result.right - result.left; result.height = result.top - result.bottom;
    return result;
  }
  function makeRgb(red, green, blue) { var color = new RGBColor(); color.red = red; color.green = green; color.blue = blue; return color; }
  function copyColor(color) {
    if (String((color && color.typename) || "") === "SpotColor") { var spot = new SpotColor(); spot.spot = color.spot; spot.tint = color.tint; return spot; }
    var source = colorObject(color);
    if (source.model === "rgb") return makeRgb(source.red, source.green, source.blue);
    if (source.model === "cmyk") { var copy = new CMYKColor(); copy.cyan = source.cyan; copy.magenta = source.magenta; copy.yellow = source.yellow; copy.black = source.black; return copy; }
    if (source.model === "gray") { var gray = new GrayColor(); gray.gray = source.gray; return gray; }
    return new NoColor();
  }
  function setFill(path, color) { try { path.filled = true; path.fillColor = copyColor(color); } catch (_) {} }
  function setStroke(path, color) { try { path.stroked = true; path.strokeColor = copyColor(color); } catch (_) {} }
  function clearPath(path) { try { path.filled = false; path.fillColor = new NoColor(); } catch (_) {} try { path.stroked = false; path.strokeColor = new NoColor(); } catch (_) {} }
  function findGroup(doc, name) { for (var index = 0; index < doc.groupItems.length; index++) if (String(doc.groupItems[index].name || "") === String(name)) return doc.groupItems[index]; return null; }
  function deriveTemplateGreen(templateAi, legacyGroupName) {
    var templateDoc = app.open(templateAi);
    try {
      var group = findGroup(templateDoc, legacyGroupName);
      if (!group) throw new Error("Template legacy equipment group not found: " + legacyGroupName);
      var counts = {};
      var paths = group.pathItems;
      for (var index = 0; index < paths.length; index++) {
        var path = paths[index];
        if (!path.filled || !colorIsCandidateGreen(path.fillColor)) continue;
        var key = colorKey(path.fillColor);
        if (!counts[key]) counts[key] = {color: copyColor(path.fillColor), count: 0};
        counts[key].count++;
      }
      var selected = null;
      for (var countKey in counts) if (counts.hasOwnProperty(countKey) && (!selected || counts[countKey].count > selected.count)) selected = counts[countKey];
      if (!selected) throw new Error("No non-white/non-black equipment color found in template group");
      // A SpotColor belongs to the document's swatch collection and becomes
      // invalid as soon as this read-only template document is closed.  Copy
      // its underlying CMYK/RGB value instead, so the variant remains a
      // self-contained AI with the same visible normal-03 green.
      return copyColor(baseColor(selected.color));
    } finally { templateDoc.close(SaveOptions.DONOTSAVECHANGES); }
  }
  function chooseCardBackground(paths, overallBounds) {
    var selected = null;
    var totalArea = Math.max(1, Math.abs(overallBounds.width * overallBounds.height));
    for (var index = 0; index < paths.length; index++) {
      var path = paths[index];
      if (!path.filled || !colorIsCandidateGreen(path.fillColor)) continue;
      var candidateArea = areaOf(path);
      if (candidateArea < totalArea * 0.45) continue;
      if (!selected || candidateArea > selected.area) selected = {path: path, area: candidateArea};
    }
    return selected ? selected.path : null;
  }
  function positionFromTop(path, cardBounds) {
    var bounds = boundsOf(path);
    var center = (bounds.top + bounds.bottom) / 2;
    return (cardBounds.top - center) / Math.max(1, cardBounds.height);
  }
  function transformComponent(component, templateGreen, darkColor, outputFolder) {
    var source = new File(component.source);
    if (!source.exists) throw new Error("Component source AI not found: " + source.fsName);
    var destination = new File(outputFolder.fsName + "/" + component.key + ".ai");
    var doc = app.open(source);
    try {
      var paths = doc.pathItems;
      var overall = largestArtworkBounds(paths);
      if (!overall) throw new Error("No paths in component: " + component.key);
      var background = chooseCardBackground(paths, overall);
      if (!background && component.role !== "label") throw new Error("No colored card background found: " + component.key);
      var cardBounds = background ? boundsOf(background) : overall;
      var result = {key: component.key, role: component.role, source: source.fsName, output: destination.fsName, status: "fail", backgroundAction: background ? (component.role === "label" ? "recolor_green" : "remove") : "none", whiteToGreen: 0, whiteToBlack: 0, genericColorToGreen: 0, nonWhiteCaptionPaths: 0};
      for (var index = 0; index < paths.length; index++) {
        var path = paths[index];
        if (background && path === background) {
          if (component.role === "label") setFill(path, templateGreen);
          else clearPath(path);
          continue;
        }
        var caption = component.role === "label" || positionFromTop(path, cardBounds) >= 0.56;
        if (path.filled) {
          if (isWhite(path.fillColor)) { setFill(path, caption ? darkColor : templateGreen); if (caption) result.whiteToBlack++; else result.whiteToGreen++; }
          else if (colorIsCandidateGreen(path.fillColor)) {
            // Only the white label lettering is made black.  A pre-existing
            // colored mark in a background-less label is an icon detail, not
            // a white caption, so preserve it instead of turning it black.
            if (caption && component.role === "item") { setFill(path, darkColor); result.nonWhiteCaptionPaths++; }
            else if (!caption) { setFill(path, templateGreen); result.genericColorToGreen++; }
          }
        }
        if (path.stroked) {
          if (isWhite(path.strokeColor) || colorIsCandidateGreen(path.strokeColor)) setStroke(path, caption ? darkColor : templateGreen);
        }
      }
      var options = new IllustratorSaveOptions(); options.pdfCompatible = true; options.compressed = true;
      doc.saveAs(destination, options);
      result.status = "pass";
      return result;
    } finally { doc.close(SaveOptions.DONOTSAVECHANGES); }
  }
  if (!invocationArguments || !invocationArguments.length) throw new Error("Config path is required");
  var configFile = new File(String(invocationArguments[0]));
  var config = readJson(configFile);
  var output = new File(resolvePath(config.outputJson, configFile.parent));
  var templateAi = new File(resolvePath(config.templateAi, configFile.parent));
  var outputFolder = new Folder(resolvePath(config.outputDirectory, configFile.parent));
  if (!templateAi.exists) throw new Error("Template AI not found: " + templateAi.fsName);
  if (!outputFolder.exists && !outputFolder.create()) throw new Error("Cannot create output directory: " + outputFolder.fsName);
  var report = {schemaVersion: 1, operation: "normal_03_equipment_color_variant_build", status: "fail", sourceTemplateAi: templateAi.fsName, outputDirectory: outputFolder.fsName, contract: {itemCard: "transparent", itemPictogram: "template_green", itemCaption: "black", labelBackground: "template_green_if_present", labelText: "black"}, components: []};
  var previousUserInteractionLevel = app.userInteractionLevel;
  try {
    app.userInteractionLevel = UserInteractionLevel.DONTDISPLAYALERTS;
    report.stage = "derive_template_green";
    var templateGreen = deriveTemplateGreen(templateAi, String(config.legacyGroupName || ""));
    var darkColor = makeRgb(0, 0, 0);
    report.templateGreen = colorObject(templateGreen); report.captionBlack = colorObject(darkColor);
    var components = config.components || [];
    for (var componentIndex = 0; componentIndex < components.length; componentIndex++) { report.stage = "transform_" + components[componentIndex].key; report.components.push(transformComponent(components[componentIndex], templateGreen, darkColor, outputFolder)); }
    report.status = report.components.length === components.length ? "pass" : "fail";
    report.stage = "write_report";
    writeJson(output, report);
    report.stage = "complete";
    return "generated components=" + report.components.length;
  } catch (error) {
    report.error = String(error); try { writeJson(output, report); } catch (_) {} throw error;
  } finally {
    try { app.userInteractionLevel = previousUserInteractionLevel; } catch (_) {}
  }
}(arguments));
