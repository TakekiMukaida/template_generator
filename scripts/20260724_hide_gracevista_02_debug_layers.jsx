/* Hide strict debug layers in a new versioned GraceVista 02 candidate. */
(function (invocationArguments) {
  if (!invocationArguments || !invocationArguments.length) throw new Error("Config path is required");
  if (typeof DialogModes === "undefined") { var DialogModes = { NO: 3 }; }

  function parseJson(text) {
    var cleaned = String(text || "").replace(/^\uFEFF/, "");
    if (typeof JSON !== "undefined" && JSON.parse) return JSON.parse(cleaned);
    return eval("(" + cleaned + ")");
  }

  function readJson(file) {
    file.encoding = "UTF-8";
    if (!file.open("r")) throw new Error("Cannot read JSON: " + file.fsName);
    var value = parseJson(file.read());
    file.close();
    return value;
  }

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
    if (!file.open("w")) throw new Error("Cannot write report JSON: " + file.fsName);
    file.write(stringify(value));
    file.close();
  }

  function resolvePath(value, baseFolder) {
    var raw = String(value || "");
    if (/^(\/|[A-Za-z]:[\\\/])/.test(raw)) return raw;
    return baseFolder.fsName + "/" + raw.replace(/^\.\//, "");
  }

  function requireTopLayer(documentRef, name) {
    var found = null;
    var count = 0;
    for (var index = 0; index < documentRef.layers.length; index++) {
      if (String(documentRef.layers[index].name || "") === String(name)) {
        found = documentRef.layers[index];
        count++;
      }
    }
    if (count !== 1) throw new Error("Top-level layer " + name + " count=" + count);
    return found;
  }

  function state(layer) {
    return {
      visible: layer.visible === true,
      printable: layer.printable === true,
      locked: layer.locked === true,
      pageItemCount: layer.pageItems.length
    };
  }

  function saveAi(documentRef, file) {
    if (!file.parent.exists && !file.parent.create()) throw new Error("Cannot create output folder");
    if (file.exists) throw new Error("Refusing to overwrite output AI: " + file.fsName);
    var options = new IllustratorSaveOptions();
    options.pdfCompatible = true;
    options.compressed = true;
    try { options.embedICCProfile = true; } catch (_) {}
    documentRef.saveAs(file, options);
  }

  var configFile = new File(String(invocationArguments[0]));
  var config = readJson(configFile);
  var inputFile = new File(resolvePath(config.inputAi, configFile.parent));
  var outputFile = new File(resolvePath(config.outputAi, configFile.parent));
  var reportFile = new File(resolvePath(config.reportJson, configFile.parent));
  if (!inputFile.exists) throw new Error("Input AI not found: " + inputFile.fsName);

  var previousLevel = app.userInteractionLevel;
  var previousDialogs = app.displayDialogs;
  var documentRef = null;
  try {
    app.userInteractionLevel = UserInteractionLevel.DONTDISPLAYALERTS;
    app.displayDialogs = DialogModes.NO;
    documentRef = app.open(inputFile);

    var textBounds = requireTopLayer(documentRef, "__text_bounds_debug__");
    var planBounds = requireTopLayer(documentRef, "__plan_bounds_debug__");
    var before = {
      textBounds: state(textBounds),
      planBounds: state(planBounds)
    };

    textBounds.visible = false;
    textBounds.printable = false;
    planBounds.visible = false;
    planBounds.printable = false;

    saveAi(documentRef, outputFile);
    writeJson(reportFile, {
      schemaVersion: 1,
      inputAi: inputFile.fsName,
      outputAi: outputFile.fsName,
      changeScope: "debug-layer-visibility-only",
      before: before,
      after: {
        textBounds: state(textBounds),
        planBounds: state(planBounds)
      }
    });
    return "hidden strict debug layers output=" + outputFile.fsName;
  } finally {
    try { if (documentRef) documentRef.close(SaveOptions.DONOTSAVECHANGES); } catch (_) {}
    try { app.userInteractionLevel = previousLevel; } catch (_) {}
    try { app.displayDialogs = previousDialogs; } catch (_) {}
  }
})(typeof arguments !== "undefined" ? arguments : []);
