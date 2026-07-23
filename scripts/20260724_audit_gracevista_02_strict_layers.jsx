/* Audit strict hidden/non-printing layer requirements without saving the input AI. */
(function (invocationArguments) {
  if (!invocationArguments || invocationArguments.length < 3) {
    throw new Error("Usage: input.ai output.json input-sha256");
  }
  if (typeof DialogModes === "undefined") { var DialogModes = { NO: 3 }; }

  function escapeJson(text) {
    return String(text).replace(/\\/g, "\\\\").replace(/"/g, '\\"')
      .replace(/\r/g, "\\r").replace(/\n/g, "\\n").replace(/\t/g, "\\t");
  }

  function stringify(value) {
    if (value === null || value === undefined) return "null";
    if (typeof value === "string") return '"' + escapeJson(value) + '"';
    if (typeof value === "number") return isFinite(value) ? String(value) : "null";
    if (typeof value === "boolean") return value ? "true" : "false";
    if (value instanceof Array) {
      var values = [];
      for (var arrayIndex = 0; arrayIndex < value.length; arrayIndex++) {
        values.push(stringify(value[arrayIndex]));
      }
      return "[" + values.join(",") + "]";
    }
    var entries = [];
    for (var key in value) {
      if (value.hasOwnProperty(key)) entries.push(stringify(key) + ":" + stringify(value[key]));
    }
    return "{" + entries.join(",") + "}";
  }

  function writeJson(file, value) {
    if (!file.parent.exists && !file.parent.create()) throw new Error("Cannot create output folder");
    file.encoding = "UTF-8";
    if (!file.open("w")) throw new Error("Cannot write audit JSON: " + file.fsName);
    file.write(stringify(value));
    file.close();
  }

  function exactTopLayers(documentRef, name) {
    var matches = [];
    for (var index = 0; index < documentRef.layers.length; index++) {
      if (String(documentRef.layers[index].name || "") === String(name)) {
        matches.push(documentRef.layers[index]);
      }
    }
    return matches;
  }

  function layerState(layer) {
    return {
      visible: layer.visible === true,
      printable: layer.printable === true,
      locked: layer.locked === true,
      pageItemCount: layer.pageItems.length
    };
  }

  function recordExactLayer(documentRef, name, issues, output) {
    var matches = exactTopLayers(documentRef, name);
    if (matches.length !== 1) {
      issues.push("top-level layer " + name + " count=" + matches.length);
      output[name] = {count: matches.length};
      return null;
    }
    output[name] = layerState(matches[0]);
    output[name].count = 1;
    return matches[0];
  }

  function requireHiddenNonPrinting(name, layer, issues) {
    if (!layer) return;
    if (layer.visible) issues.push(name + " must be hidden");
    if (layer.printable) issues.push(name + " must be non-printing");
  }

  var inputFile = new File(String(invocationArguments[0]));
  var outputFile = new File(String(invocationArguments[1]));
  var inputSha256 = String(invocationArguments[2]);
  if (!inputFile.exists) throw new Error("Input AI not found: " + inputFile.fsName);

  var previousLevel = app.userInteractionLevel;
  var previousDialogs = app.displayDialogs;
  var documentRef = null;
  var issues = [];
  var layers = {};
  try {
    app.userInteractionLevel = UserInteractionLevel.DONTDISPLAYALERTS;
    app.displayDialogs = DialogModes.NO;
    documentRef = app.open(inputFile);

    if (documentRef.artboards.length !== 1) {
      issues.push("artboard count must be 1");
    }
    var artboard = documentRef.artboards[0].artboardRect;
    var width = artboard[2] - artboard[0];
    var height = artboard[1] - artboard[3];
    if (Math.abs(width - 841.89) > 0.05 || Math.abs(height - 595.276) > 0.05) {
      issues.push("artboard must be A4 landscape");
    }

    var textBounds = recordExactLayer(documentRef, "__text_bounds_debug__", issues, layers);
    var planBounds = recordExactLayer(documentRef, "__plan_bounds_debug__", issues, layers);
    var equipmentLibrary = recordExactLayer(documentRef, "__equipment_library__", issues, layers);
    var equipmentSlots = recordExactLayer(documentRef, "__equipment_slots__", issues, layers);
    var equipmentOutput = recordExactLayer(documentRef, "__equipment_output__", issues, layers);

    requireHiddenNonPrinting("__text_bounds_debug__", textBounds, issues);
    requireHiddenNonPrinting("__plan_bounds_debug__", planBounds, issues);
    requireHiddenNonPrinting("__equipment_library__", equipmentLibrary, issues);
    requireHiddenNonPrinting("__equipment_slots__", equipmentSlots, issues);
    if (equipmentOutput) {
      if (!equipmentOutput.visible) issues.push("__equipment_output__ must be visible");
      if (!equipmentOutput.printable) issues.push("__equipment_output__ must be printable");
      if (equipmentOutput.pageItems.length !== 0) issues.push("__equipment_output__ must be empty");
    }

    writeJson(outputFile, {
      schemaVersion: 1,
      status: issues.length === 0 ? "pass" : "fail",
      inputAi: inputFile.fsName,
      inputSha256: inputSha256,
      document: {
        artboardCount: documentRef.artboards.length,
        widthPt: Math.round(width * 1000) / 1000,
        heightPt: Math.round(height * 1000) / 1000
      },
      layers: layers,
      issues: issues
    });
    return "strict layer audit status=" + (issues.length === 0 ? "pass" : "fail") +
      " issues=" + issues.length;
  } finally {
    try { if (documentRef) documentRef.close(SaveOptions.DONOTSAVECHANGES); } catch (_) {}
    try { app.userInteractionLevel = previousLevel; } catch (_) {}
    try { app.displayDialogs = previousDialogs; } catch (_) {}
  }
})(typeof arguments !== "undefined" ? arguments : []);
