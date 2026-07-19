/* normal-03-v1のcanonical TextFrame名と論理枠を1対1へ正規化する。 */
(function (invocationArguments) {
  if (typeof DialogModes === "undefined") { var DialogModes = { NO: 3 }; }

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
      var values = [];
      for (var index = 0; index < value.length; index++) values.push(stringify(value[index]));
      return "[" + values.join(",") + "]";
    }
    var entries = [];
    for (var key in value) {
      if (value.hasOwnProperty(key)) entries.push(stringify(key) + ":" + stringify(value[key]));
    }
    return "{" + entries.join(",") + "}";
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

  function ensureFolder(folder) {
    if (folder.exists) return;
    ensureFolder(folder.parent);
    if (!folder.create()) throw new Error("Cannot create folder: " + folder.fsName);
  }

  function round(value) {
    return Math.round(Number(value) * 1000) / 1000;
  }

  function boundsObject(item) {
    var bounds = item.visibleBounds;
    return {
      left: round(bounds[0]),
      top: round(bounds[1]),
      right: round(bounds[2]),
      bottom: round(bounds[3]),
      width: round(bounds[2] - bounds[0]),
      height: round(bounds[1] - bounds[3])
    };
  }

  function findTopLayer(documentRef, name) {
    for (var index = 0; index < documentRef.layers.length; index++) {
      if (String(documentRef.layers[index].name || "") === String(name)) return documentRef.layers[index];
    }
    return null;
  }

  function findTextFrames(documentRef, name) {
    var matches = [];
    for (var index = 0; index < documentRef.textFrames.length; index++) {
      if (String(documentRef.textFrames[index].name || "") === String(name)) {
        matches.push(documentRef.textFrames[index]);
      }
    }
    return matches;
  }

  function findBounds(layer, name) {
    var matches = [];
    for (var index = 0; index < layer.pathItems.length; index++) {
      if (String(layer.pathItems[index].name || "") === String(name)) matches.push(layer.pathItems[index]);
    }
    return matches;
  }

  function requireCount(items, expected, label) {
    if (items.length !== expected) {
      throw new Error(label + " expected=" + expected + " actual=" + items.length);
    }
    return items;
  }

  function renameFrame(documentRef, fromName, toName, report) {
    var existing = findTextFrames(documentRef, toName);
    var sources = findTextFrames(documentRef, fromName);
    if (existing.length === 1 && sources.length === 0) return existing[0];
    requireCount(existing, 0, "TextFrame target already exists: " + toName);
    var source = requireCount(sources, 1, "TextFrame source: " + fromName)[0];
    source.name = toName;
    source.note = "auto-flyer source text frame";
    report.renamedFrames.push({ from: fromName, to: toName, contents: String(source.contents || "") });
    return source;
  }

  function renameBound(layer, fromName, toName, report) {
    var existing = findBounds(layer, toName);
    var sources = findBounds(layer, fromName);
    if (existing.length === 1 && sources.length === 0) return existing[0];
    requireCount(existing, 0, "Logical bound target already exists: " + toName);
    var source = requireCount(sources, 1, "Logical bound source: " + fromName)[0];
    source.name = toName;
    source.note = "auto-flyer logical bounds";
    report.renamedBounds.push({ from: fromName, to: toName, bounds: boundsObject(source) });
    return source;
  }

  function copyPathAppearance(source, target) {
    target.closed = true;
    target.guides = false;
    target.clipping = false;
    target.filled = source.filled;
    target.stroked = source.stroked;
    target.opacity = source.opacity;
    if (source.filled) target.fillColor = source.fillColor;
    if (source.stroked) {
      target.strokeColor = source.strokeColor;
      target.strokeWidth = source.strokeWidth;
    }
  }

  function mergeBounds(layer, fromName, toName, report) {
    var existing = findBounds(layer, toName);
    var sources = findBounds(layer, fromName);
    if (existing.length === 1 && sources.length === 0) return existing[0];
    requireCount(existing, 0, "Merged logical bound target already exists: " + toName);
    if (sources.length < 1) throw new Error("Merged logical bound source not found: " + fromName);

    var left = null;
    var top = null;
    var right = null;
    var bottom = null;
    var sourceBounds = [];
    for (var index = 0; index < sources.length; index++) {
      var bounds = sources[index].geometricBounds;
      sourceBounds.push(boundsObject(sources[index]));
      left = left === null ? Number(bounds[0]) : Math.min(left, Number(bounds[0]));
      top = top === null ? Number(bounds[1]) : Math.max(top, Number(bounds[1]));
      right = right === null ? Number(bounds[2]) : Math.max(right, Number(bounds[2]));
      bottom = bottom === null ? Number(bounds[3]) : Math.min(bottom, Number(bounds[3]));
    }

    var replacement = layer.pathItems.rectangle(top, left, right - left, top - bottom);
    replacement.name = toName;
    replacement.note = "auto-flyer logical bounds";
    copyPathAppearance(sources[0], replacement);
    for (var removeIndex = sources.length - 1; removeIndex >= 0; removeIndex--) sources[removeIndex].remove();
    report.mergedBounds.push({
      from: fromName,
      to: toName,
      sourceBounds: sourceBounds,
      resultBounds: boundsObject(replacement)
    });
    return replacement;
  }

  function splitCompletionBounds(layer, spec, report) {
    var dateBounds = findBounds(layer, spec.dateName);
    var statusBounds = findBounds(layer, spec.statusName);
    var sources = findBounds(layer, spec.from);
    if (dateBounds.length === 1 && statusBounds.length === 1 && sources.length === 0) return;
    requireCount(dateBounds, 0, "Completion date logical bound target already exists");
    requireCount(statusBounds, 0, "Completion status logical bound target already exists");
    requireCount(sources, 2, "Completion source logical bounds");
    sources.sort(function (left, right) {
      return Number(left.geometricBounds[0]) - Number(right.geometricBounds[0]);
    });
    sources[0].name = spec.dateName;
    sources[0].note = "auto-flyer logical bounds";
    sources[1].name = spec.statusName;
    sources[1].note = "auto-flyer logical bounds";
    report.renamedBounds.push({ from: spec.from, to: spec.dateName, bounds: boundsObject(sources[0]) });
    report.renamedBounds.push({ from: spec.from, to: spec.statusName, bounds: boundsObject(sources[1]) });
  }

  function removeCharactersAfter(frame, keepCount) {
    while (frame.characters.length > keepCount) frame.characters[frame.characters.length - 1].remove();
  }

  function removeLeadingCharacters(frame, count) {
    var remaining = count;
    while (remaining > 0 && frame.characters.length > 0) {
      frame.characters[0].remove();
      remaining--;
    }
  }

  function splitCompletionFrame(documentRef, spec, report) {
    var dateFrames = findTextFrames(documentRef, spec.dateName);
    var statusFrames = findTextFrames(documentRef, spec.statusName);
    var sources = findTextFrames(documentRef, spec.from);
    if (dateFrames.length === 1 && statusFrames.length === 1 && sources.length === 0) return;
    requireCount(dateFrames, 0, "Completion date TextFrame target already exists");
    requireCount(statusFrames, 0, "Completion status TextFrame target already exists");
    var source = requireCount(sources, 1, "Completion source TextFrame")[0];
    var sourceContents = String(source.contents || "");
    var splitAt = Number(spec.splitAt);
    if (!(splitAt > 0) || splitAt >= source.characters.length) {
      throw new Error("Invalid completion splitAt=" + splitAt + " contents=" + sourceContents);
    }

    var sourceBounds = boundsObject(source);
    var dateFrame = source.duplicate();
    var statusFrame = source.duplicate();
    removeCharactersAfter(dateFrame, splitAt);
    removeLeadingCharacters(statusFrame, splitAt);
    var statusFrameBounds = boundsObject(statusFrame);
    statusFrame.translate(
      sourceBounds.right - statusFrameBounds.right,
      sourceBounds.bottom - statusFrameBounds.bottom
    );
    dateFrame.name = spec.dateName;
    dateFrame.note = "auto-flyer source text frame";
    statusFrame.name = spec.statusName;
    statusFrame.note = "auto-flyer source text frame";
    source.remove();

    report.splitFrames.push({
      from: spec.from,
      sourceContents: sourceContents,
      completionDate: {
        name: spec.dateName,
        contents: String(dateFrame.contents || ""),
        bounds: boundsObject(dateFrame)
      },
      completionStatus: {
        name: spec.statusName,
        contents: String(statusFrame.contents || ""),
        bounds: boundsObject(statusFrame)
      }
    });
  }

  function splitWalkRoute(documentRef, spec, report) {
    var railwayFrames = findTextFrames(documentRef, spec.railwayName);
    var lineFrames = findTextFrames(documentRef, spec.lineName);
    var sources = findTextFrames(documentRef, spec.from);
    if (railwayFrames.length === 1 && lineFrames.length === 1 && sources.length === 0) return;
    requireCount(railwayFrames, 0, "Railway TextFrame target already exists");
    requireCount(lineFrames, 0, "Line TextFrame target already exists");
    var source = requireCount(sources, 1, "Walk route TextFrame source")[0];
    var sourceContents = String(source.contents || "");
    var splitAt = Number(spec.splitAt);
    if (!(splitAt > 0) || splitAt >= source.characters.length) {
      throw new Error("Invalid walk route splitAt=" + splitAt + " contents=" + sourceContents);
    }

    var sourceBounds = boundsObject(source);
    var railwayFrame = source.duplicate();
    var lineFrame = source.duplicate();
    removeCharactersAfter(railwayFrame, splitAt);
    removeLeadingCharacters(lineFrame, splitAt);

    var lineBounds = boundsObject(lineFrame);
    lineFrame.translate(sourceBounds.right - lineBounds.right, sourceBounds.bottom - lineBounds.bottom);
    railwayFrame.name = spec.railwayName;
    railwayFrame.note = "auto-flyer source text frame";
    lineFrame.name = spec.lineName;
    lineFrame.note = "auto-flyer source text frame";
    source.remove();

    report.splitFrames.push({
      from: spec.from,
      sourceContents: sourceContents,
      railway: {
        name: spec.railwayName,
        contents: String(railwayFrame.contents || ""),
        bounds: boundsObject(railwayFrame)
      },
      line: {
        name: spec.lineName,
        contents: String(lineFrame.contents || ""),
        bounds: boundsObject(lineFrame)
      }
    });
  }

  function renameLifeInformationFrames(documentRef, spec, report) {
    var nameFrames = findTextFrames(documentRef, spec.nameTarget);
    var distanceFrames = findTextFrames(documentRef, spec.distanceTarget);
    var sources = findTextFrames(documentRef, spec.from);
    if (nameFrames.length === 1 && distanceFrames.length === 1 && sources.length === 0) return;
    requireCount(nameFrames, 0, "Life information name target already exists");
    requireCount(distanceFrames, 0, "Life information distance target already exists");
    requireCount(sources, 2, "Life information source TextFrames");

    var nameFrame = null;
    var distanceFrame = null;
    for (var index = 0; index < sources.length; index++) {
      var contents = String(sources[index].contents || "");
      if (contents.indexOf("徒歩") >= 0 || contents.indexOf("約") >= 0) distanceFrame = sources[index];
      else nameFrame = sources[index];
    }
    if (!nameFrame || !distanceFrame || nameFrame === distanceFrame) {
      throw new Error("Cannot classify life information TextFrames");
    }
    nameFrame.name = spec.nameTarget;
    nameFrame.note = "auto-flyer source text frame";
    distanceFrame.name = spec.distanceTarget;
    distanceFrame.note = "auto-flyer source text frame";
    report.renamedFrames.push({ from: spec.from, to: spec.nameTarget, contents: String(nameFrame.contents || "") });
    report.renamedFrames.push({ from: spec.from, to: spec.distanceTarget, contents: String(distanceFrame.contents || "") });
  }

  function assertCanonicalContract(documentRef, boundsLayer, config, report) {
    var canonicalKeys = config.canonicalTextKeys || [];
    for (var index = 0; index < canonicalKeys.length; index++) {
      var key = String(canonicalKeys[index]);
      requireCount(findTextFrames(documentRef, key), 1, "Canonical TextFrame: " + key);
      requireCount(findBounds(boundsLayer, key), 1, "Canonical logical bound: " + key);
    }

    var forbiddenKeys = config.forbiddenTextKeys || [];
    for (var forbiddenIndex = 0; forbiddenIndex < forbiddenKeys.length; forbiddenIndex++) {
      var forbiddenKey = String(forbiddenKeys[forbiddenIndex]);
      requireCount(findTextFrames(documentRef, forbiddenKey), 0, "Forbidden TextFrame: " + forbiddenKey);
      requireCount(findBounds(boundsLayer, forbiddenKey), 0, "Forbidden logical bound: " + forbiddenKey);
    }
    report.canonicalTextFrameCount = canonicalKeys.length;
    report.propertyVersionContract = "embedded_vector_library_named_slot_v1";
    report.totalCanonicalContractCount = canonicalKeys.length + 1;
  }

  if (!invocationArguments || !invocationArguments.length) throw new Error("Config path is required");
  var configFile = new File(String(invocationArguments[0]));
  var config = readJson(configFile);
  var inputFile = new File(resolvePath(config.inputAi, configFile.parent));
  var outputFile = new File(resolvePath(config.outputAi, configFile.parent));
  var reportFile = new File(resolvePath(config.reportJson, configFile.parent));
  if (!inputFile.exists) throw new Error("Input AI not found: " + inputFile.fsName);
  ensureFolder(outputFile.parent);
  ensureFolder(reportFile.parent);

  var previousLevel = app.userInteractionLevel;
  var previousDialogs = app.displayDialogs;
  var documentRef = null;
  var report = {
    status: "fail",
    renamedFrames: [],
    renamedBounds: [],
    mergedBounds: [],
    splitFrames: []
  };
  try {
    app.userInteractionLevel = UserInteractionLevel.DONTDISPLAYALERTS;
    app.displayDialogs = DialogModes.NO;
    documentRef = app.open(inputFile);
    var boundsLayer = findTopLayer(documentRef, config.textBoundsLayer);
    if (!boundsLayer) throw new Error("Text bounds layer not found: " + config.textBoundsLayer);

    splitCompletionFrame(documentRef, config.completion, report);
    splitCompletionBounds(boundsLayer, config.completion, report);
    renameFrame(documentRef, config.station.from, config.station.to, report);
    renameBound(boundsLayer, config.lineBound.from, config.lineBound.to, report);
    splitWalkRoute(documentRef, config.walkRoute, report);
    renameLifeInformationFrames(documentRef, config.lifeInformation, report);
    assertCanonicalContract(documentRef, boundsLayer, config, report);

    if (outputFile.exists && !outputFile.remove()) throw new Error("Cannot replace output AI: " + outputFile.fsName);
    var saveOptions = new IllustratorSaveOptions();
    saveOptions.pdfCompatible = true;
    saveOptions.compressed = true;
    documentRef.saveAs(outputFile, saveOptions);

    report.status = "pass";
    report.inputAi = inputFile.fsName;
    report.outputAi = outputFile.fsName;
    reportFile.encoding = "UTF-8";
    if (!reportFile.open("w")) throw new Error("Cannot write report: " + reportFile.fsName);
    reportFile.write(stringify(report));
    reportFile.close();
    return "normal-03 canonical text contract patched: " + outputFile.fsName;
  } finally {
    try { if (documentRef) documentRef.close(SaveOptions.DONOTSAVECHANGES); } catch (_) {}
    try { app.userInteractionLevel = previousLevel; } catch (_) {}
    try { app.displayDialogs = previousDialogs; } catch (_) {}
  }
}(arguments));
