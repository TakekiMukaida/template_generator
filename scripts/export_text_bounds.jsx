/*
 * Export text-bounds guide rectangles from an Illustrator document to JSON.
 *
 * Target:
 *   - rectangles under a specific layer, e.g. "__text_bounds_debug__"
 *   - treated as text-box definitions
 *
 * Usage:
 *   1) Edit data/templates/<template>/export_text_bounds.config.json
 *   2) Run via:
 *      bash run_export_text_bounds.sh
 *      or Illustrator > File > Scripts > Other Script...
 */

(function (invocationArguments) {
  if (typeof DialogModes === "undefined") { var DialogModes = { NO: 3, ALL: 1 }; }
  while (invocationArguments && invocationArguments.length === 1 && typeof invocationArguments[0] === "object" && invocationArguments[0] !== invocationArguments) {
    invocationArguments = invocationArguments[0];
  }
  var SCRIPT_ARGUMENTS = [];
  try {
    if (invocationArguments && invocationArguments.length) {
      for (var argIndex = 0; argIndex < invocationArguments.length; argIndex++) {
        SCRIPT_ARGUMENTS.push(String(invocationArguments[argIndex]));
      }
    }
  } catch (_) {}

  function toText(v, fallback) {
    if (v === null || v === undefined || v === "") return fallback;
    return String(v);
  }

  function toBool(v, fallback) {
    if (v === true || v === false) return v;
    if (v === "true") return true;
    if (v === "false") return false;
    return fallback;
  }

  function toNumber(v, fallback) {
    if (typeof v === "number" && isFinite(v)) return v;
    var n = parseFloat(v);
    return isFinite(n) ? n : fallback;
  }

  function parseJson(text) {
    var cleaned = String(text || "").replace(/^\uFEFF/, "");
    if (typeof JSON !== "undefined" && JSON.parse) return JSON.parse(cleaned);
    return eval("(" + cleaned + ")");
  }

  function stringifyJson(value) {
    if (typeof JSON !== "undefined" && JSON.stringify) return JSON.stringify(value, null, 2);
    return legacyStringify(value, 0);
  }

  function legacyStringify(value, depth) {
    if (value === null) return "null";

    var t = typeof value;
    if (t === "string") return '"' + escapeJsonString(value) + '"';
    if (t === "number") return isFinite(value) ? String(value) : "null";
    if (t === "boolean") return value ? "true" : "false";

    if (value instanceof Array) {
      var arr = [];
      for (var i = 0; i < value.length; i++) arr.push(legacyStringify(value[i], depth + 1));
      return "[\n" + indentJoin(arr, depth + 1) + "\n" + repeatText("  ", depth) + "]";
    }

    var parts = [];
    for (var key in value) {
      if (!value.hasOwnProperty(key)) continue;
      parts.push('"' + escapeJsonString(key) + '": ' + legacyStringify(value[key], depth + 1));
    }
    return "{\n" + indentJoin(parts, depth + 1) + "\n" + repeatText("  ", depth) + "}";
  }

  function indentJoin(parts, depth) {
    var out = [];
    for (var i = 0; i < parts.length; i++) out.push(repeatText("  ", depth) + parts[i]);
    return out.join(",\n");
  }

  function repeatText(text, count) {
    var out = "";
    for (var i = 0; i < count; i++) out += text;
    return out;
  }

  function escapeJsonString(text) {
    return String(text)
      .replace(/\\/g, "\\\\")
      .replace(/"/g, '\\"')
      .replace(/\r/g, "\\r")
      .replace(/\n/g, "\\n")
      .replace(/\t/g, "\\t");
  }

  function getScriptFile() {
    try {
      if ($.fileName) return new File($.fileName);
    } catch (_) {}
    return null;
  }

  function readJsonFileIfExists(pathText) {
    var file = new File(pathText);
    if (!file.exists) return null;
    file.encoding = "UTF-8";
    if (!file.open("r")) return null;
    var text = file.read();
    file.close();
    try { return parseJson(text); } catch (_) {}
    return null;
  }

  function findTemplateFolder(baseFolder) {
    var workspaceConfig = readJsonFileIfExists(baseFolder.fsName + "/data/workspaces/current/workspace.config.json");
    var templateName = toText(workspaceConfig && workspaceConfig.templateName, "");
    if (templateName) {
      var configuredFolder = new Folder(baseFolder.fsName + "/data/templates/" + templateName);
      if (configuredFolder.exists) return configuredFolder;
    }

    var templatesFolder = new Folder(baseFolder.fsName + "/data/templates");
    if (!templatesFolder.exists) return null;
    var entries = templatesFolder.getFiles();
    for (var i = 0; i < entries.length; i++) {
      var entry = new Folder(entries[i].fsName);
      if (!entry.exists) continue;
      if (new File(entry.fsName + "/base_templete.ai").exists) return entry;
    }
    return null;
  }

  function getDefaultConfigPath() {
    if (SCRIPT_ARGUMENTS.length > 0 && SCRIPT_ARGUMENTS[0]) {
      return SCRIPT_ARGUMENTS[0];
    }

    var envConfigPath = "";
    try { envConfigPath = $.getenv("EXPORT_TEXT_BOUNDS_CONFIG") || ""; } catch (_) {}
    if (envConfigPath) return envConfigPath;

    var scriptFile = getScriptFile();
    var baseFolder = scriptFile ? scriptFile.parent : Folder.current;
    var templateFolder = findTemplateFolder(baseFolder);
    if (!templateFolder) {
      throw new Error(
        "Template folder not found. Run setup_current_workspace.py or place export_text_bounds.config.json under data/templates/<template>/."
      );
    }
    return templateFolder.fsName + "/export_text_bounds.config.json";
  }

  function resolvePath(pathText, baseFolder) {
    var raw = toText(pathText, "");
    if (!raw) return "";
    if (raw === "~") return Folder("~").fsName;
    if (/^~\//.test(raw)) return Folder("~").fsName + raw.substring(1);
    if (/^(\/|[A-Za-z]:[\/\\])/.test(raw)) return raw;
    return baseFolder.fsName + "/" + raw.replace(/^\.\//, "");
  }

  function readConfig() {
    var configPath = getDefaultConfigPath();
    var file = new File(configPath);
    if (!file.exists) throw new Error("Config JSON not found: " + configPath);

    file.encoding = "UTF-8";
    if (!file.open("r")) throw new Error("Failed to open config JSON: " + configPath);
    var text = file.read();
    file.close();

    var config = parseJson(text);
    config.__configFile = file;
    return config;
  }

  function readJsonFile(filePath) {
    if (!filePath) return null;
    var file = new File(filePath);
    if (!file.exists) throw new Error("JSON not found: " + filePath);

    file.encoding = "UTF-8";
    if (!file.open("r")) throw new Error("Failed to open JSON: " + filePath);
    var text = file.read();
    file.close();
    return parseJson(text);
  }

  function ensureParentFolder(fileObj) {
    var folder = fileObj.parent;
    if (!folder.exists) {
      var ok = folder.create();
      if (!ok) throw new Error("Failed to create output folder: " + folder.fsName);
    }
  }

  function appendLine(fileObj, line) {
    try {
      if (!fileObj) return;
      ensureParentFolder(fileObj);
      fileObj.encoding = "UTF-8";
      if (fileObj.open("a")) {
        fileObj.writeln(String(line));
        fileObj.close();
      }
    } catch (_) {}
  }

  function waitUntilReady(doc, tries, interval) {
    for (var i = 0; i < tries; i++) {
      try {
        var _ = doc.pageItems.length;
        app.activeDocument = doc;
        return;
      } catch (e) {
        $.sleep(interval);
      }
    }
    throw new Error("Document not ready (timeout).");
  }

  function toArray(collection) {
    var arr = [];
    try {
      var n = collection.length;
      for (var i = 0; i < n; i++) arr.push(collection[i]);
    } catch (_) {}
    return arr;
  }

  function roundNumber(value, digits) {
    if (typeof value !== "number" || isNaN(value)) return null;
    var p = Math.pow(10, digits || 3);
    return Math.round(value * p) / p;
  }

  function boundsToObject(bounds) {
    if (!bounds || bounds.length !== 4) return null;
    return {
      left: roundNumber(bounds[0], 3),
      top: roundNumber(bounds[1], 3),
      right: roundNumber(bounds[2], 3),
      bottom: roundNumber(bounds[3], 3),
      width: roundNumber(Math.abs(bounds[2] - bounds[0]), 3),
      height: roundNumber(Math.abs(bounds[1] - bounds[3]), 3)
    };
  }

  function rectFromBounds(bounds) {
    var obj = boundsToObject(bounds);
    if (!obj) return null;
    return {
      left: obj.left,
      top: obj.top,
      right: obj.right,
      bottom: obj.bottom,
      width: obj.width,
      height: obj.height,
      centerX: roundNumber((obj.left + obj.right) / 2, 3),
      centerY: roundNumber((obj.top + obj.bottom) / 2, 3)
    };
  }

  function pointToObject(point) {
    if (!point || point.length < 2) return null;
    return { x: roundNumber(point[0], 3), y: roundNumber(point[1], 3) };
  }

  function safeRead(fn, fallback) {
    try { return fn(); } catch (_) { return fallback; }
  }

  function trimText(text) {
    return String(text || "").replace(/^\s+|\s+$/g, "");
  }

  function normalizeLineBreaks(text) {
    return String(text || "").replace(/\r\n/g, "\n").replace(/\r/g, "\n");
  }

  function countTextLines(text) {
    var normalized = normalizeLineBreaks(text);
    if (!trimText(normalized)) return 1;
    return normalized.split("\n").length;
  }

  function formatTimestamp(date) {
    function pad(n) { return (n < 10 ? "0" : "") + n; }
    return date.getFullYear() + "-" + pad(date.getMonth() + 1) + "-" + pad(date.getDate()) + " " +
      pad(date.getHours()) + ":" + pad(date.getMinutes()) + ":" + pad(date.getSeconds());
  }

  function getLayerPath(item) {
    try {
      var names = [];
      var p = item;
      while (p) {
        if (p.name) names.unshift(String(p.name));
        if (p.typename === "Layer") break;
        p = p.parent;
        if (!p || !p.typename) break;
      }
      return names.join("/");
    } catch (_) {
      return "";
    }
  }

  function pathStartsWith(path, prefix) {
    if (!path || !prefix) return false;
    if (path === prefix) return true;
    return path.indexOf(prefix + "/") === 0;
  }

  function areaOfRect(rect) {
    if (!rect) return 0;
    return Math.max(0, rect.width) * Math.max(0, rect.height);
  }

  function normalizeTextType(value, fallback) {
    var raw = toText(value, "");
    if (!raw) return toText(fallback, "");
    var upper = raw.toUpperCase();
    if (upper.indexOf("AREATEXT") >= 0 || upper === "AREA") return "TextType.AREATEXT";
    if (upper.indexOf("POINTTEXT") >= 0 || upper === "POINT") return "TextType.POINTTEXT";
    return toText(fallback, "");
  }

  function normalizeHorizontalAlign(value, fallback) {
    var raw = toText(value, "");
    if (!raw) return toText(fallback, "LEFT");
    var upper = raw.toUpperCase();
    if (upper === "CENTER" || upper === "MIDDLE") return "CENTER";
    if (upper === "RIGHT") return "RIGHT";
    return "LEFT";
  }

  function normalizeVerticalAlign(value, fallback) {
    var raw = toText(value, "");
    if (!raw) return toText(fallback, "MIDDLE");
    var upper = raw.toUpperCase();
    if (upper === "CENTER" || upper === "MIDDLE") return "MIDDLE";
    if (upper === "BOTTOM") return "BOTTOM";
    if (upper === "TOP") return "TOP";
    return toText(fallback, "MIDDLE");
  }

  function deriveHorizontalAlign(justification) {
    var raw = toText(justification, "").toUpperCase();
    if (raw.indexOf("RIGHT") >= 0) return "RIGHT";
    if (raw.indexOf("CENTER") >= 0) return "CENTER";
    return "LEFT";
  }

  function mergeLayoutPolicy(rawPolicy, fallbackPolicy) {
    var source = rawPolicy || {};
    var fallback = fallbackPolicy || {};
    var textType = normalizeTextType(
      source.hasOwnProperty("textType") ? source.textType : source.textKind,
      fallback.textType
    );
    var policy = {
      textType: textType || "TextType.POINTTEXT",
      horizontalAlign: normalizeHorizontalAlign(source.horizontalAlign, fallback.horizontalAlign),
      verticalAlign: normalizeVerticalAlign(source.verticalAlign, fallback.verticalAlign),
      maxLines: Math.max(1, Math.floor(toNumber(source.maxLines, fallback.maxLines || 1))),
      allowWrap: source.hasOwnProperty("allowWrap")
        ? toBool(source.allowWrap, fallback.allowWrap)
        : toBool(fallback.allowWrap, false)
    };

    var minSize = source.hasOwnProperty("minSize") ? toNumber(source.minSize, fallback.minSize) : fallback.minSize;
    if (typeof minSize === "number" && isFinite(minSize) && minSize > 0) {
      policy.minSize = roundNumber(minSize, 3);
    }

    var sizeStep = source.hasOwnProperty("sizeStep") ? toNumber(source.sizeStep, fallback.sizeStep) : fallback.sizeStep;
    if (typeof sizeStep === "number" && isFinite(sizeStep) && sizeStep > 0) {
      policy.sizeStep = roundNumber(sizeStep, 3);
    }

    var knownKeys = {
      textType: true,
      textKind: true,
      horizontalAlign: true,
      verticalAlign: true,
      maxLines: true,
      allowWrap: true,
      minSize: true,
      sizeStep: true
    };
    var sources = [fallback, source];
    for (var s = 0; s < sources.length; s++) {
      var extraSource = sources[s] || {};
      for (var key in extraSource) {
        if (!extraSource.hasOwnProperty(key) || knownKeys.hasOwnProperty(key)) continue;
        var value = extraSource[key];
        if (value === undefined || value === null) continue;
        policy[key] = value;
      }
    }

    return policy;
  }

  function buildLayoutPolicy(name, sourceMatch, style, layoutPolicyConfig) {
    var sourceContents = sourceMatch && sourceMatch.candidate ? sourceMatch.candidate.contents : "";
    var derived = {
      textType: normalizeTextType(style ? style.textKind : "", "TextType.POINTTEXT"),
      horizontalAlign: deriveHorizontalAlign(style ? style.justification : ""),
      verticalAlign: "MIDDLE",
      maxLines: countTextLines(sourceContents),
      allowWrap: countTextLines(sourceContents) > 1 || normalizeTextType(style ? style.textKind : "", "") === "TextType.AREATEXT"
    };

    var defaults = mergeLayoutPolicy(layoutPolicyConfig && layoutPolicyConfig.defaults, derived);
    var itemPolicy = null;
    if (layoutPolicyConfig && layoutPolicyConfig.items && layoutPolicyConfig.items.hasOwnProperty(name)) {
      itemPolicy = layoutPolicyConfig.items[name];
    } else if (
      layoutPolicyConfig && layoutPolicyConfig.derivedItems &&
      layoutPolicyConfig.derivedItems.hasOwnProperty(name)
    ) {
      itemPolicy = layoutPolicyConfig.derivedItems[name];
    }
    return mergeLayoutPolicy(itemPolicy, defaults);
  }

  function copyFitBoundsOverride(value) {
    if (!value || typeof value !== "object") return null;
    var result = {};
    var width = toNumber(value.width, null);
    var height = toNumber(value.height, null);
    if (typeof width === "number" && isFinite(width) && width > 0) {
      result.width = roundNumber(width, 3);
    }
    if (typeof height === "number" && isFinite(height) && height > 0) {
      result.height = roundNumber(height, 3);
    }
    if (value.widthSource !== undefined && value.widthSource !== null) {
      result.widthSource = toText(value.widthSource, "");
    }
    if (value.heightSource !== undefined && value.heightSource !== null) {
      result.heightSource = toText(value.heightSource, "");
    }
    for (var key in result) {
      if (result.hasOwnProperty(key)) return result;
    }
    return null;
  }

  function intersectionArea(a, b) {
    if (!a || !b) return 0;
    var width = Math.max(0, Math.min(a.right, b.right) - Math.max(a.left, b.left));
    var height = Math.max(0, Math.min(a.top, b.top) - Math.max(a.bottom, b.bottom));
    return width * height;
  }

  function centerDistance(a, b) {
    if (!a || !b) return null;
    var dx = a.centerX - b.centerX;
    var dy = a.centerY - b.centerY;
    return Math.sqrt(dx * dx + dy * dy);
  }

  function isRectangleLikePath(item) {
    if (!item) return false;
    if (toText(safeRead(function () { return item.typename; }, ""), "") !== "PathItem") return false;
    if (!safeRead(function () { return !!item.closed; }, false)) return false;
    if (safeRead(function () { return !!item.guides; }, false)) return false;
    if (safeRead(function () { return !!item.clipping; }, false)) return false;
    var pointCount = safeRead(function () { return item.pathPoints.length; }, 0);
    return pointCount === 4;
  }

  function colorToObject(color) {
    if (!color) return null;

    var typename = toText(safeRead(function () { return color.typename; }, ""), "");
    if (!typename) return null;

    if (typename === "NoColor") return { typename: typename, model: "none" };
    if (typename === "RGBColor") {
      return {
        typename: typename,
        model: "rgb",
        red: roundNumber(color.red, 3),
        green: roundNumber(color.green, 3),
        blue: roundNumber(color.blue, 3)
      };
    }
    if (typename === "CMYKColor") {
      return {
        typename: typename,
        model: "cmyk",
        cyan: roundNumber(color.cyan, 3),
        magenta: roundNumber(color.magenta, 3),
        yellow: roundNumber(color.yellow, 3),
        black: roundNumber(color.black, 3)
      };
    }
    if (typename === "GrayColor") {
      return {
        typename: typename,
        model: "gray",
        gray: roundNumber(color.gray, 3)
      };
    }
    if (typename === "LabColor") {
      return {
        typename: typename,
        model: "lab",
        l: roundNumber(color.l, 3),
        a: roundNumber(color.a, 3),
        b: roundNumber(color.b, 3)
      };
    }
    if (typename === "SpotColor") {
      return {
        typename: typename,
        model: "spot",
        tint: roundNumber(color.tint, 3),
        spotName: toText(safeRead(function () { return color.spot.name; }, ""), ""),
        baseColor: colorToObject(safeRead(function () { return color.spot.color; }, null))
      };
    }
    return {
      typename: typename,
      raw: toText(color, "")
    };
  }

  function getDominantFillColor(tf) {
    var counts = {};
    var dominantKey = null;
    var dominantCount = -1;
    var values = {};
    try {
      var chars = tf.textRange.characters;
      for (var i = 0; i < chars.length; i++) {
        var fill = colorToObject(safeRead(function () { return chars[i].characterAttributes.fillColor; }, null));
        if (!fill) continue;
        var key = stringifyJson(fill);
        counts[key] = (counts[key] || 0) + 1;
        values[key] = fill;
        if (counts[key] > dominantCount) {
          dominantCount = counts[key];
          dominantKey = key;
        }
      }
    } catch (_) {}
    if (dominantKey !== null) return values[dominantKey];
    return colorToObject(safeRead(function () { return tf.textRange.characterAttributes.fillColor; }, null));
  }

  function getTextFontInfo(tf) {
    var font = safeRead(function () { return tf.textRange.characterAttributes.textFont; }, null);
    if (!font) {
      font = safeRead(function () { return tf.textRange.characters[0].characterAttributes.textFont; }, null);
    }
    if (!font) return null;
    return {
      family: toText(safeRead(function () { return font.family; }, ""), ""),
      style: toText(safeRead(function () { return font.style; }, ""), ""),
      postScriptName: toText(safeRead(function () { return font.name; }, ""), "")
    };
  }

  function getTextFrameStyle(tf) {
    var fontInfo = getTextFontInfo(tf) || {};
    var charAttrs = safeRead(function () { return tf.textRange.characterAttributes; }, null);
    var paraAttrs = safeRead(function () { return tf.paragraphs[0].paragraphAttributes; }, null);
    var baseFontSize = safeRead(function () { return tf.textRange.characterAttributes.size; }, null);
    if (!(typeof baseFontSize === "number" && baseFontSize > 0)) {
      baseFontSize = safeRead(function () { return tf.textRange.characters[0].characterAttributes.size; }, null);
    }
    return {
      fontFamily: toText(fontInfo.family, ""),
      fontStyle: toText(fontInfo.style, ""),
      postScriptName: toText(fontInfo.postScriptName, ""),
      baseFontSize: roundNumber(baseFontSize, 3),
      fillColor: getDominantFillColor(tf),
      strokeColor: colorToObject(safeRead(function () { return tf.textRange.characterAttributes.strokeColor; }, null)),
      tracking: roundNumber(safeRead(function () { return tf.textRange.characterAttributes.tracking; }, null), 3),
      kerning: roundNumber(safeRead(function () { return charAttrs.kerning; }, null), 3),
      kerningMethod: toText(safeRead(function () { return charAttrs.kerningMethod; }, ""), ""),
      leading: roundNumber(safeRead(function () { return tf.textRange.characterAttributes.leading; }, null), 3),
      autoLeading: toBool(safeRead(function () { return charAttrs.autoLeading; }, null), null),
      autoLeadingAmount: roundNumber(safeRead(function () { return paraAttrs.autoLeadingAmount; }, null), 3),
      leadingType: toText(safeRead(function () { return paraAttrs.leadingType; }, ""), ""),
      akiLeft: roundNumber(safeRead(function () { return charAttrs.akiLeft; }, null), 3),
      akiRight: roundNumber(safeRead(function () { return charAttrs.akiRight; }, null), 3),
      Tsume: roundNumber(safeRead(function () { return charAttrs.Tsume; }, null), 3),
      proportionalMetrics: toBool(safeRead(function () { return charAttrs.proportionalMetrics; }, null), null),
      justification: toText(safeRead(function () { return tf.paragraphs[0].paragraphAttributes.justification; }, ""), ""),
      textKind: toText(safeRead(function () { return tf.kind; }, ""), "")
    };
  }

  function buildSourceTextFrameCandidate(item, index, targetLayer) {
    if (!item) return null;
    if (toText(safeRead(function () { return item.typename; }, ""), "") !== "TextFrame") return null;

    var layerPath = getLayerPath(item);
    if (pathStartsWith(layerPath, targetLayer)) return null;

    var contents = normalizeLineBreaks(toText(safeRead(function () { return item.contents; }, ""), ""));
    if (!trimText(contents)) return null;

    var rect = rectFromBounds(safeRead(function () { return item.visibleBounds || item.geometricBounds; }, null));
    if (!rect) return null;

    return {
      index: index,
      item: item,
      name: toText(safeRead(function () { return item.name; }, ""), ""),
      note: toText(safeRead(function () { return item.note; }, ""), ""),
      layerPath: layerPath,
      contents: contents,
      position: safeRead(function () { return pointToObject(item.position); }, null),
      geometricBounds: safeRead(function () { return boundsToObject(item.geometricBounds); }, null),
      visibleBounds: safeRead(function () { return boundsToObject(item.visibleBounds); }, null),
      rect: rect
    };
  }

  function buildSourceTextFrameCandidates(pageItems, targetLayer) {
    var out = [];
    var itemCount = safeRead(function () { return pageItems.length; }, 0);
    for (var i = 0; i < itemCount; i++) {
      var item = null;
      try {
        item = pageItems[i];
      } catch (_) {
        continue;
      }
      var candidate = buildSourceTextFrameCandidate(item, i, targetLayer);
      if (candidate) out.push(candidate);
    }
    return out;
  }

  function findExactNamedTextFrameInLayers(layers, targetName) {
    var layerCount = safeRead(function () { return layers.length; }, 0);
    for (var layerIndex = 0; layerIndex < layerCount; layerIndex++) {
      var layer = safeRead(function () { return layers[layerIndex]; }, null);
      if (!layer) continue;
      var layerMatch = safeRead(function () {
        return layer.textFrames.getByName(targetName);
      }, null);
      if (
        layerMatch &&
        toText(safeRead(function () { return layerMatch.name; }, ""), "") === targetName
      ) {
        return layerMatch;
      }
      var nestedMatch = findExactNamedTextFrameInLayers(
        safeRead(function () { return layer.layers; }, []),
        targetName
      );
      if (nestedMatch) return nestedMatch;
    }
    return null;
  }

  function findExactNamedTextFrame(documentRef, targetName) {
    var documentMatch = safeRead(function () {
      return documentRef.textFrames.getByName(targetName);
    }, null);
    if (
      documentMatch &&
      toText(safeRead(function () { return documentMatch.name; }, ""), "") === targetName
    ) {
      return documentMatch;
    }
    return findExactNamedTextFrameInLayers(documentRef.layers, targetName);
  }

  function appendExactNamedSourceTextFrameCandidates(out, documentRef, targetItems, targetLayer) {
    var requestedNames = {};

    for (var targetIndex = 0; targetIndex < targetItems.length; targetIndex++) {
      var targetItem = targetItems[targetIndex];
      if (!targetItem) continue;
      var targetLayerPath = getLayerPath(targetItem);
      if (!pathStartsWith(targetLayerPath, targetLayer)) continue;
      var targetName = toText(safeRead(function () { return targetItem.name; }, ""), "");
      if (!targetName || requestedNames[targetName]) continue;
      requestedNames[targetName] = true;

      var exactItem = findExactNamedTextFrame(documentRef, targetName);
      var exactCandidate = buildSourceTextFrameCandidate(exactItem, -1, targetLayer);
      if (!exactCandidate || exactCandidate.name !== targetName) continue;
      out.push(exactCandidate);
    }
    return out;
  }

  function isBetterTextFrameMatch(current, best) {
    if (!best) return true;
    if (current.overlapArea > best.overlapArea + 0.001) return true;
    if (current.overlapArea + 0.001 < best.overlapArea) return false;
    if (current.distance + 0.001 < best.distance) return true;
    if (current.distance > best.distance + 0.001) return false;
    if (current.contentsLength > best.contentsLength) return true;
    return false;
  }

  function findBestSourceTextFrame(boundsItem, candidates) {
    var boundsRect = rectFromBounds(safeRead(function () { return boundsItem.visibleBounds || boundsItem.geometricBounds; }, null));
    if (!boundsRect) return null;

    var targetName = toText(safeRead(function () { return boundsItem.name; }, ""), "");
    var best = null;
    var bestNamed = null;
    for (var i = 0; i < candidates.length; i++) {
      var cand = candidates[i];
      if (!cand || !cand.rect) continue;

      var overlapArea = intersectionArea(boundsRect, cand.rect);
      var distance = centerDistance(boundsRect, cand.rect);
      var current = {
        candidate: cand,
        overlapArea: roundNumber(overlapArea, 3),
        distance: roundNumber(distance, 3),
        contentsLength: cand.contents.length
      };

      if (isBetterTextFrameMatch(current, best)) best = current;
      if (targetName && cand.name === targetName && isBetterTextFrameMatch(current, bestNamed)) {
        bestNamed = current;
      }
    }

    if (bestNamed) {
      bestNamed.method = "exact_name_then_overlap";
      return bestNamed;
    }
    if (!best) return null;
    best.method = best.overlapArea > 0 ? "overlap_then_distance" : "nearest_center";
    return best;
  }

  function buildSourceTextFrameSummary(match) {
    if (!match || !match.candidate) return null;
    var cand = match.candidate;
    return {
      index: cand.index,
      name: cand.name,
      note: cand.note,
      layerPath: cand.layerPath,
      contents: cand.contents,
      position: cand.position,
      geometricBounds: cand.geometricBounds,
      visibleBounds: cand.visibleBounds,
      match: {
        method: match.method,
        overlapArea: match.overlapArea,
        centerDistance: match.distance
      }
    };
  }

  function buildTextBoundsMetadata(item, index, sourceCandidates, layoutPolicyConfig) {
    var sourceMatch = findBestSourceTextFrame(item, sourceCandidates);
    var style = sourceMatch ? getTextFrameStyle(sourceMatch.candidate.item) : null;
    var name = toText(safeRead(function () { return item.name; }, ""), "");
    var layoutPolicy = buildLayoutPolicy(name, sourceMatch, style, layoutPolicyConfig);

    var meta = {
      index: index,
      name: name,
      note: toText(safeRead(function () { return item.note; }, ""), ""),
      layerPath: getLayerPath(item),
      hidden: !!safeRead(function () { return item.hidden; }, false),
      locked: !!safeRead(function () { return item.locked; }, false),
      position: safeRead(function () { return pointToObject(item.position); }, null),
      left: safeRead(function () { return roundNumber(item.left, 3); }, null),
      top: safeRead(function () { return roundNumber(item.top, 3); }, null),
      width: safeRead(function () { return roundNumber(item.width, 3); }, null),
      height: safeRead(function () { return roundNumber(item.height, 3); }, null),
      bounds: safeRead(function () { return boundsToObject(item.geometricBounds); }, null),
      geometricBounds: safeRead(function () { return boundsToObject(item.geometricBounds); }, null),
      visibleBounds: safeRead(function () { return boundsToObject(item.visibleBounds); }, null),
      path: {
        closed: !!safeRead(function () { return item.closed; }, false),
        clipping: !!safeRead(function () { return item.clipping; }, false),
        guides: !!safeRead(function () { return item.guides; }, false),
        pathPointCount: safeRead(function () { return item.pathPoints.length; }, 0)
      },
      appearance: {
        filled: safeRead(function () { return !!item.filled; }, null),
        stroked: safeRead(function () { return !!item.stroked; }, null),
        strokeWidth: safeRead(function () { return roundNumber(item.strokeWidth, 3); }, null)
      },
      sourceTextFrame: buildSourceTextFrameSummary(sourceMatch),
      fontFamily: style ? style.fontFamily : "",
      fontStyle: style ? style.fontStyle : "",
      postScriptName: style ? style.postScriptName : "",
      baseFontSize: style ? style.baseFontSize : null,
      fillColor: style ? style.fillColor : null,
      strokeColor: style ? style.strokeColor : null,
      tracking: style ? style.tracking : null,
      kerning: style ? style.kerning : null,
      kerningMethod: style ? style.kerningMethod : "",
      leading: style ? style.leading : null,
      autoLeading: style ? style.autoLeading : null,
      autoLeadingAmount: style ? style.autoLeadingAmount : null,
      leadingType: style ? style.leadingType : "",
      akiLeft: style ? style.akiLeft : null,
      akiRight: style ? style.akiRight : null,
      Tsume: style ? style.Tsume : null,
      proportionalMetrics: style ? style.proportionalMetrics : null,
      justification: style ? style.justification : "",
      textKind: style ? style.textKind : "",
      textStyle: style,
      layoutPolicy: layoutPolicy
    };
    if (layoutPolicy && layoutPolicy.fitBoundsOverride) {
      meta.fitBoundsOverride = copyFitBoundsOverride(layoutPolicy.fitBoundsOverride);
    }
    return meta;
  }

  var config = readConfig();
  var configFile = config.__configFile;
  var configFolder = configFile.parent;
  var inputAi = resolvePath(toText(config.inputAi, ""), configFolder);
  var outputJson = resolvePath(toText(config.outputJson, "./output/base_text_bounds.json"), configFolder);
  var layoutPolicyJson = resolvePath(toText(config.layoutPolicyJson, ""), configFolder);
  var targetLayer = toText(config.targetLayer, "__text_bounds_debug__");
  var requireName = toBool(config.requireName, true);
  var closeDocumentAfterExport = toBool(config.closeDocumentAfterExport, true);
  var quitAppAtEnd = toBool(config.quitAppAtEnd, false);
  var logFilePath = resolvePath(toText(config.logFile, "./output/export_text_bounds.log"), configFolder);

  if (!inputAi) throw new Error("inputAi is required.");
  var inputFile = new File(inputAi);
  if (!inputFile.exists) throw new Error("Input AI not found: " + inputAi);

  var outFile = new File(outputJson);
  var logFile = new File(logFilePath);
  ensureParentFolder(outFile);
  appendLine(logFile, "start " + formatTimestamp(new Date()));

  var prevUI = app.userInteractionLevel;
  var prevDlg = app.displayDialogs;
  var hasUserInteractionLevel = (typeof UserInteractionLevel !== "undefined");

  try {
    if (hasUserInteractionLevel) {
      try { app.userInteractionLevel = UserInteractionLevel.DONTDISPLAYALERTS; } catch (_) {}
    }
    try { app.displayDialogs = DialogModes.NO; } catch (_) {}

    var doc = app.open(inputFile);
    waitUntilReady(doc, 2500, 200);
    appendLine(logFile, "opened " + inputFile.fsName);

    var rawPageItems = toArray(doc.pageItems);
    var sourceTextCandidates = buildSourceTextFrameCandidates(
      doc.textFrames,
      targetLayer
    );
    appendExactNamedSourceTextFrameCandidates(
      sourceTextCandidates,
      doc,
      rawPageItems,
      targetLayer
    );
    var layoutPolicyConfig = layoutPolicyJson ? readJsonFile(layoutPolicyJson) : null;
    var textBounds = [];
    var skipped = [];
    var matchedStyleCount = 0;
    var unmatchedStyleNames = [];

    for (var i = 0; i < rawPageItems.length; i++) {
      var item = rawPageItems[i];
      var layerPath = getLayerPath(item);
      if (!pathStartsWith(layerPath, targetLayer)) continue;

      if (!isRectangleLikePath(item)) {
        skipped.push({
          index: i,
          reason: "not_rectangle_like_path",
          typename: toText(safeRead(function () { return item.typename; }, ""), ""),
          name: toText(safeRead(function () { return item.name; }, ""), ""),
          layerPath: layerPath
        });
        continue;
      }

      var name = toText(safeRead(function () { return item.name; }, ""), "");
      if (requireName && !name) {
        skipped.push({
          index: i,
          reason: "missing_name",
          typename: "PathItem",
          name: "",
          layerPath: layerPath
        });
        continue;
      }

      var meta = buildTextBoundsMetadata(item, i, sourceTextCandidates, layoutPolicyConfig);
      if (meta.sourceTextFrame) matchedStyleCount++;
      else unmatchedStyleNames.push(meta.name);
      textBounds.push(meta);
    }

    var payload = {
      generatedAt: formatTimestamp(new Date()),
      sourceAi: inputFile.fsName,
      coordinateUnit: "pt",
      coordinateNote: "bounds are {left, top, right, bottom}. position is top-left [x, y].",
      layoutPolicyJson: layoutPolicyJson || "",
      targetLayer: targetLayer,
      selectionRule: {
        layerPathPrefix: targetLayer,
        typename: "PathItem",
        closed: true,
        pathPointCount: 4,
        requireName: requireName
      },
      styleSourceRule: {
        excludedLayerPrefix: targetLayer,
        candidateType: "TextFrame",
        requireNonEmptyContents: true,
        matchingOrder: ["exactName", "overlapArea", "centerDistance", "contentsLength"]
      },
      summary: {
        documentPageItemCount: rawPageItems.length,
        sourceTextFrameCandidateCount: sourceTextCandidates.length,
        textBoundsCount: textBounds.length,
        styleMatchedCount: matchedStyleCount,
        styleUnmatchedCount: unmatchedStyleNames.length,
        skippedCount: skipped.length
      },
      textBounds: textBounds,
      unmatchedStyleNames: unmatchedStyleNames,
      skippedItems: skipped
    };
    if (
      layoutPolicyConfig && layoutPolicyConfig.templateDisplayRules &&
      layoutPolicyConfig.templateDisplayRules instanceof Array
    ) {
      payload.templateDisplayRules = layoutPolicyConfig.templateDisplayRules;
    }

    outFile.encoding = "UTF-8";
    if (!outFile.open("w")) throw new Error("Failed to open output JSON: " + outFile.fsName);
    outFile.write(stringifyJson(payload));
    outFile.close();
    appendLine(logFile, "wrote " + outFile.fsName);

    if (closeDocumentAfterExport) {
      try { doc.close(SaveOptions.DONOTSAVECHANGES); } catch (_) {}
    }
  } catch (e) {
    var message = [
      "[ERROR] " + (e && e.message ? e.message : e),
      "line: " + (e && e.line ? e.line : "?"),
      "number: " + (e && e.number ? e.number : "?")
    ].join("\n");
    appendLine(logFile, message);
    try { alert(message); } catch (_) {}
    throw e;
  } finally {
    try { if (hasUserInteractionLevel) app.userInteractionLevel = prevUI; } catch (_) {}
    try { app.displayDialogs = prevDlg; } catch (_) {}
    if (quitAppAtEnd) {
      try { app.quit(); } catch (_) {}
    }
  }
})(
  typeof EXPORT_TEXT_BOUNDS_ARGUMENTS !== "undefined" ?
    EXPORT_TEXT_BOUNDS_ARGUMENTS :
    (typeof arguments !== "undefined" ? arguments : [])
);
