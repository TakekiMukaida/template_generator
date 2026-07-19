/*
 * Export Illustrator artwork metadata to JSON.
 *
 * Usage:
 *   1) Edit data/templates/<template>/export_text_frame_metadata.config.json
 *   2) In Illustrator: File > Scripts > Other Script...
 *   3) Or run via osascript / run_export_text_frame_metadata.sh
 */

(function (invocationArguments) {
  if (typeof DialogModes === "undefined") { var DialogModes = { NO: 3, ALL: 1 }; }
  while (invocationArguments && invocationArguments.length === 1 && typeof invocationArguments[0] === "object" && invocationArguments[0] !== invocationArguments) {
    invocationArguments = invocationArguments[0];
  }
  var SCRIPT_ARGUMENTS = [];
  try {
    if (invocationArguments && invocationArguments.length) {
      for (var argumentIndex = 0; argumentIndex < invocationArguments.length; argumentIndex++) {
        SCRIPT_ARGUMENTS.push(String(invocationArguments[argumentIndex]));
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

  function parseJson(text) {
    var cleaned = String(text || "").replace(/^\uFEFF/, "");
    if (typeof JSON !== "undefined" && JSON.parse) return JSON.parse(cleaned);
    return eval("(" + cleaned + ")");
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
    if (SCRIPT_ARGUMENTS.length > 0 && SCRIPT_ARGUMENTS[0]) return SCRIPT_ARGUMENTS[0];
    var scriptFile = getScriptFile();
    var baseFolder = scriptFile ? scriptFile.parent : Folder.current;
    var templateFolder = findTemplateFolder(baseFolder);
    if (!templateFolder) {
      throw new Error(
        "Template folder not found. Run setup_current_workspace.py or place export_text_frame_metadata.config.json under data/templates/<template>/."
      );
    }
    return templateFolder.fsName + "/export_text_frame_metadata.config.json";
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
      bottom: roundNumber(bounds[3], 3)
    };
  }

  function pointToObject(point) {
    if (!point || point.length !== 2) return null;
    return {
      x: roundNumber(point[0], 3),
      y: roundNumber(point[1], 3)
    };
  }

  function safeRead(fn, fallback) {
    try {
      var value = fn();
      return value === undefined ? fallback : value;
    } catch (_) {
      return fallback;
    }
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

  function getUuid(item) {
    try {
      if (item && item.uuid) return String(item.uuid);
    } catch (_) {}
    return null;
  }

  function pad2(n) {
    return (n < 10 ? "0" : "") + n;
  }

  function formatTimestamp(date) {
    return [
      date.getFullYear(),
      "-",
      pad2(date.getMonth() + 1),
      "-",
      pad2(date.getDate()),
      "T",
      pad2(date.getHours()),
      ":",
      pad2(date.getMinutes()),
      ":",
      pad2(date.getSeconds())
    ].join("");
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

  function colorToObject(color) {
    if (!color) return null;

    var typename = toText(safeRead(function () { return color.typename; }, ""), "");
    if (!typename) return null;

    if (typename === "NoColor") {
      return { typename: typename, model: "none" };
    }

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

    if (typename === "PatternColor") {
      return {
        typename: typename,
        model: "pattern",
        patternName: toText(safeRead(function () { return color.pattern.name; }, ""), "")
      };
    }

    if (typename === "GradientColor") {
      return {
        typename: typename,
        model: "gradient",
        gradientName: toText(safeRead(function () { return color.gradient.name; }, ""), ""),
        angle: roundNumber(safeRead(function () { return color.angle; }, null), 3),
        length: roundNumber(safeRead(function () { return color.length; }, null), 3),
        origin: safeRead(function () { return pointToObject(color.origin); }, null),
        hiliteAngle: roundNumber(safeRead(function () { return color.hiliteAngle; }, null), 3),
        hiliteLength: roundNumber(safeRead(function () { return color.hiliteLength; }, null), 3)
      };
    }

    return {
      typename: typename,
      raw: toText(color, "")
    };
  }

  function colorKey(colorObj) {
    if (!colorObj) return "null";
    return stringifyJson(colorObj);
  }

  function summarizeColorList(colors, includeUniqueColors) {
    var counts = {};
    var uniqueList = [];
    var dominantKey = null;
    var dominantCount = -1;

    for (var i = 0; i < colors.length; i++) {
      var obj = colors[i];
      if (!obj) continue;
      var key = colorKey(obj);
      if (!counts[key]) {
        counts[key] = { count: 0, value: obj };
        uniqueList.push(obj);
      }
      counts[key].count++;
      if (counts[key].count > dominantCount) {
        dominantCount = counts[key].count;
        dominantKey = key;
      }
    }

    return {
      dominant: dominantKey ? counts[dominantKey].value : null,
      unique: includeUniqueColors ? uniqueList : [],
      uniqueCount: uniqueList.length
    };
  }

  function getTextColorSummary(tf, includeUniqueColors) {
    var summary = {
      frameFill: null,
      firstCharacterFill: null,
      dominantFill: null,
      uniqueFills: [],
      uniqueFillCount: 0,
      frameStroke: null,
      firstCharacterStroke: null,
      dominantStroke: null,
      uniqueStrokes: [],
      uniqueStrokeCount: 0
    };

    try { summary.frameFill = colorToObject(tf.textRange.characterAttributes.fillColor); } catch (_) {}
    try { summary.frameStroke = colorToObject(tf.textRange.characterAttributes.strokeColor); } catch (_) {}

    var fillColors = [];
    var strokeColors = [];

    try {
      var chars = tf.textRange.characters;
      var n = chars.length;
      for (var i = 0; i < n; i++) {
        var fill = null;
        var stroke = null;
        try { fill = colorToObject(chars[i].characterAttributes.fillColor); } catch (_) {}
        try { stroke = colorToObject(chars[i].characterAttributes.strokeColor); } catch (_) {}

        if (summary.firstCharacterFill === null && fill) summary.firstCharacterFill = fill;
        if (summary.firstCharacterStroke === null && stroke) summary.firstCharacterStroke = stroke;
        if (fill) fillColors.push(fill);
        if (stroke) strokeColors.push(stroke);
      }
    } catch (_) {}

    var fillSummary = summarizeColorList(fillColors, includeUniqueColors);
    var strokeSummary = summarizeColorList(strokeColors, includeUniqueColors);

    summary.dominantFill = fillSummary.dominant;
    summary.uniqueFills = fillSummary.unique;
    summary.uniqueFillCount = fillSummary.uniqueCount;
    summary.dominantStroke = strokeSummary.dominant;
    summary.uniqueStrokes = strokeSummary.unique;
    summary.uniqueStrokeCount = strokeSummary.uniqueCount;
    return summary;
  }

  function getTextSizeSummary(tf, includeCharacterSizeList) {
    var summary = {
      frame: null,
      firstCharacter: null,
      dominant: null,
      min: null,
      max: null,
      unique: []
    };

    try {
      var frameSize = tf.textRange.characterAttributes.size;
      if (typeof frameSize === "number" && frameSize > 0) summary.frame = roundNumber(frameSize, 3);
    } catch (_) {}

    var counts = {};
    var ordered = [];
    var minSize = null;
    var maxSize = null;
    var dominantKey = null;
    var dominantCount = -1;

    try {
      var chars = tf.textRange.characters;
      var n = chars.length;
      for (var i = 0; i < n; i++) {
        var size = null;
        try { size = chars[i].characterAttributes.size; } catch (_) {}
        if (typeof size !== "number" || !(size > 0)) continue;

        if (summary.firstCharacter === null) summary.firstCharacter = roundNumber(size, 3);
        if (minSize === null || size < minSize) minSize = size;
        if (maxSize === null || size > maxSize) maxSize = size;

        var key = String(roundNumber(size, 3));
        if (!counts[key]) {
          counts[key] = 0;
          ordered.push(parseFloat(key));
        }
        counts[key]++;

        if (counts[key] > dominantCount) {
          dominantCount = counts[key];
          dominantKey = key;
        }
      }
    } catch (_) {}

    if (dominantKey !== null) summary.dominant = parseFloat(dominantKey);
    if (minSize !== null) summary.min = roundNumber(minSize, 3);
    if (maxSize !== null) summary.max = roundNumber(maxSize, 3);
    ordered.sort(function (a, b) { return a - b; });
    summary.unique = includeCharacterSizeList ? ordered : [];
    return summary;
  }

  function getTextKind(tf) {
    try { return String(tf.kind); } catch (_) {}
    return "";
  }

  function getCounts(tf) {
    var out = {
      characters: 0,
      lines: 0,
      paragraphs: 0,
      words: 0
    };
    try { out.characters = tf.characters.length; } catch (_) {}
    try { out.lines = tf.lines.length; } catch (_) {}
    try { out.paragraphs = tf.paragraphs.length; } catch (_) {}
    try { out.words = tf.words.length; } catch (_) {}
    return out;
  }

  function getParentSummary(item) {
    return {
      typename: toText(safeRead(function () { return item.parent.typename; }, ""), ""),
      name: toText(safeRead(function () { return item.parent.name; }, ""), "")
    };
  }

  function getBasePageItemMetadata(item, index) {
    return {
      index: index,
      uuid: getUuid(item),
      typename: toText(safeRead(function () { return item.typename; }, ""), ""),
      name: toText(safeRead(function () { return item.name; }, ""), ""),
      note: toText(safeRead(function () { return item.note; }, ""), ""),
      layerPath: getLayerPath(item),
      parent: getParentSummary(item),
      hidden: !!safeRead(function () { return item.hidden; }, false),
      locked: !!safeRead(function () { return item.locked; }, false),
      selected: !!safeRead(function () { return item.selected; }, false),
      isIsolated: !!safeRead(function () { return item.isIsolated; }, false),
      editable: !!safeRead(function () { return item.editable; }, false),
      opacity: safeRead(function () { return roundNumber(item.opacity, 3); }, null),
      blendingMode: toText(safeRead(function () { return item.blendingMode; }, ""), ""),
      zOrderPosition: safeRead(function () {
        return (typeof item.zOrderPosition === "number") ? item.zOrderPosition : null;
      }, null),
      position: safeRead(function () { return pointToObject(item.position); }, null),
      left: safeRead(function () { return roundNumber(item.left, 3); }, null),
      top: safeRead(function () { return roundNumber(item.top, 3); }, null),
      width: safeRead(function () { return roundNumber(item.width, 3); }, null),
      height: safeRead(function () { return roundNumber(item.height, 3); }, null),
      geometricBounds: safeRead(function () { return boundsToObject(item.geometricBounds); }, null),
      visibleBounds: safeRead(function () { return boundsToObject(item.visibleBounds); }, null),
      controlBounds: safeRead(function () { return boundsToObject(item.controlBounds); }, null)
    };
  }

  function getPageItemCategory(typename) {
    if (typename === "TextFrame" || typename === "LegacyTextItem") return "text";
    if (typename === "PlacedItem" || typename === "RasterItem") return "image";
    if (typename === "PathItem" || typename === "CompoundPathItem" || typename === "MeshItem") return "vector";
    if (typename === "GroupItem") return "group";
    if (typename === "SymbolItem") return "symbol";
    return "other";
  }

  function classifyTextFrame() {
    return "text_frame";
  }

  function classifyPlacedItem(meta) {
    if (meta && meta.image && meta.image.isLinked) return "linked_image";
    return "placed_image";
  }

  function classifyRasterItem() {
    return "embedded_raster";
  }

  function classifyPathItem(meta) {
    var path = meta && meta.path ? meta.path : {};
    var appearance = meta && meta.appearance ? meta.appearance : {};
    var filled = !!appearance.filled;
    var stroked = !!appearance.stroked;
    var closed = !!path.closed;
    var clipping = !!path.clipping;
    var guides = !!path.guides;

    if (clipping) return "clipping_mask";
    if (guides) return "guide_path";
    if (!filled && !stroked) return "empty_path";
    if (!closed && stroked && !filled) return "line";
    if (closed && stroked && !filled) return "stroked_shape";
    if (filled && !stroked) return "filled_shape";
    if (filled && stroked) return "filled_and_stroked_shape";
    if (stroked) return "line";
    return "path";
  }

  function classifyCompoundPathItem() {
    return "compound_shape";
  }

  function classifyGroupItem(meta) {
    if (meta && meta.group && meta.group.clipped) return "clipped_group";
    return "group";
  }

  function classifySymbolItem() {
    return "symbol_instance";
  }

  function classifyMeshItem() {
    return "mesh";
  }

  function classifyGeneric(meta) {
    var typename = meta && meta.typename ? String(meta.typename) : "";
    return typename ? ("other_" + typename) : "other";
  }

  function buildAppearance(item) {
    return {
      filled: safeRead(function () { return !!item.filled; }, null),
      fillColor: colorToObject(safeRead(function () { return item.fillColor; }, null)),
      stroked: safeRead(function () { return !!item.stroked; }, null),
      strokeColor: colorToObject(safeRead(function () { return item.strokeColor; }, null)),
      strokeWidth: safeRead(function () { return roundNumber(item.strokeWidth, 3); }, null)
    };
  }

  function buildTextMetadata(tf, includeContents, includeCharacterSizeList, includeUniqueColors) {
    var meta = getBasePageItemMetadata(tf, null);
    meta.category = "text";
    meta.classification = classifyTextFrame();
    meta.kind = getTextKind(tf);
    meta.contents = includeContents ? toText(safeRead(function () { return tf.contents; }, ""), "") : null;
    meta.counts = getCounts(tf);
    meta.fontSizes = getTextSizeSummary(tf, includeCharacterSizeList);
    meta.textColors = getTextColorSummary(tf, includeUniqueColors);
    meta.textPath = {
      typename: toText(safeRead(function () { return tf.textPath.typename; }, ""), ""),
      closed: !!safeRead(function () { return tf.textPath.closed; }, false)
    };
    return meta;
  }

  function buildPlacedMetadata(item) {
    var meta = getBasePageItemMetadata(item, null);
    meta.category = "image";
    meta.image = {
      kind: "placed",
      linkedFile: {
        fsName: toText(safeRead(function () { return item.file.fsName; }, ""), ""),
        fullName: toText(safeRead(function () { return item.file.fullName; }, ""), ""),
        displayName: toText(safeRead(function () { return item.file.displayName; }, ""), "")
      },
      isLinked: !!toText(safeRead(function () { return item.file.fsName; }, ""), "")
    };
    meta.classification = classifyPlacedItem(meta);
    return meta;
  }

  function buildRasterMetadata(item) {
    var meta = getBasePageItemMetadata(item, null);
    meta.category = "image";
    meta.image = {
      kind: "raster",
      bitsPerChannel: toText(safeRead(function () { return item.bitsPerChannel; }, ""), ""),
      channelCount: safeRead(function () { return item.channels.length; }, 0),
      colorantCount: safeRead(function () { return item.colorants.length; }, 0),
      embedded: true
    };
    meta.classification = classifyRasterItem();
    return meta;
  }

  function buildPathMetadata(item) {
    var meta = getBasePageItemMetadata(item, null);
    meta.category = "vector";
    meta.appearance = buildAppearance(item);
    meta.path = {
      closed: !!safeRead(function () { return item.closed; }, false),
      clipping: !!safeRead(function () { return item.clipping; }, false),
      guides: !!safeRead(function () { return item.guides; }, false),
      pathPointCount: safeRead(function () { return item.pathPoints.length; }, 0)
    };
    meta.classification = classifyPathItem(meta);
    return meta;
  }

  function buildCompoundPathMetadata(item) {
    var meta = getBasePageItemMetadata(item, null);
    meta.category = "vector";
    meta.compoundPath = {
      pathItemCount: safeRead(function () { return item.pathItems.length; }, 0)
    };
    meta.classification = classifyCompoundPathItem();
    return meta;
  }

  function buildGroupMetadata(item) {
    var meta = getBasePageItemMetadata(item, null);
    meta.category = "group";
    meta.group = {
      clipped: !!safeRead(function () { return item.clipped; }, false),
      pageItemCount: safeRead(function () { return item.pageItems.length; }, 0)
    };
    meta.classification = classifyGroupItem(meta);
    return meta;
  }

  function buildSymbolMetadata(item) {
    var meta = getBasePageItemMetadata(item, null);
    meta.category = "symbol";
    meta.symbol = {
      symbolName: toText(safeRead(function () { return item.symbol.name; }, ""), "")
    };
    meta.classification = classifySymbolItem();
    return meta;
  }

  function buildMeshMetadata(item) {
    var meta = getBasePageItemMetadata(item, null);
    meta.category = "vector";
    meta.classification = classifyMeshItem();
    return meta;
  }

  function buildGenericMetadata(item) {
    var meta = getBasePageItemMetadata(item, null);
    meta.category = getPageItemCategory(meta.typename);
    meta.classification = classifyGeneric(meta);
    return meta;
  }

  function buildPageItemMetadata(item, index, includeContents, includeCharacterSizeList, includeUniqueColors) {
    var typename = toText(safeRead(function () { return item.typename; }, ""), "");
    var meta = null;

    if (typename === "TextFrame") meta = buildTextMetadata(item, includeContents, includeCharacterSizeList, includeUniqueColors);
    else if (typename === "PlacedItem") meta = buildPlacedMetadata(item);
    else if (typename === "RasterItem") meta = buildRasterMetadata(item);
    else if (typename === "PathItem") meta = buildPathMetadata(item);
    else if (typename === "CompoundPathItem") meta = buildCompoundPathMetadata(item);
    else if (typename === "GroupItem") meta = buildGroupMetadata(item);
    else if (typename === "SymbolItem") meta = buildSymbolMetadata(item);
    else if (typename === "MeshItem") meta = buildMeshMetadata(item);
    else meta = buildGenericMetadata(item);

    meta.index = index;
    meta.typename = typename;
    return meta;
  }

  function pushCount(map, key) {
    map[key] = (map[key] || 0) + 1;
  }

  function sortObjectKeys(obj) {
    var keys = [];
    var out = {};
    for (var key in obj) {
      if (obj.hasOwnProperty(key)) keys.push(key);
    }
    keys.sort();
    for (var i = 0; i < keys.length; i++) out[keys[i]] = obj[keys[i]];
    return out;
  }

  var config = readConfig();
  var configFolder = config.__configFile.parent;

  var inputAi = resolvePath(toText(config.inputAi, ""), configFolder);
  var outputJson = resolvePath(toText(config.outputJson, "./output/text_frame_metadata.json"), configFolder);
  var includeContents = toBool(config.includeContents, true);
  var includeCharacterSizeList = toBool(config.includeCharacterSizeList, true);
  var includeCharacterColorList = toBool(config.includeCharacterColorList, true);
  var closeDocumentAfterExport = toBool(config.closeDocumentAfterExport, true);
  var quitAppAtEnd = toBool(config.quitAppAtEnd, false);
  var logFilePath = resolvePath(toText(config.logFile, "./output/export_text_frame_metadata.log"), configFolder);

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
    var pageItems = [];
    var textFrames = [];
    var images = [];
    var otherElements = [];
    var countsByType = {};
    var countsByCategory = {};
    var countsByClassification = {};

    for (var i = 0; i < rawPageItems.length; i++) {
      try {
        var meta = buildPageItemMetadata(rawPageItems[i], i, includeContents, includeCharacterSizeList, includeCharacterColorList);
        pageItems.push(meta);
        pushCount(countsByType, meta.typename || "Unknown");
        pushCount(countsByCategory, meta.category || "other");
        pushCount(countsByClassification, meta.classification || "unclassified");

        if (meta.category === "text") textFrames.push(meta);
        else if (meta.category === "image") images.push(meta);
        else otherElements.push(meta);
      } catch (itemError) {
        appendLine(logFile, "item_error index=" + i + " " + itemError);
      }
    }
    appendLine(logFile, "collected pageItems=" + pageItems.length);

    var payload = {
      generatedAt: formatTimestamp(new Date()),
      sourceAi: inputFile.fsName,
      coordinateUnit: "pt",
      coordinateNote: "position is top-left [x, y]. bounds are {left, top, right, bottom}.",
      summary: {
        documentPageItemCount: rawPageItems.length,
        pageItemCount: pageItems.length,
        textFrameCount: textFrames.length,
        imageCount: images.length,
        otherElementCount: otherElements.length,
        pageItemsByType: sortObjectKeys(countsByType),
        pageItemsByCategory: sortObjectKeys(countsByCategory),
        pageItemsByClassification: sortObjectKeys(countsByClassification)
      },
      textFrames: textFrames,
      images: images,
      otherElements: otherElements,
      pageItems: pageItems
    };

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
}(arguments));
