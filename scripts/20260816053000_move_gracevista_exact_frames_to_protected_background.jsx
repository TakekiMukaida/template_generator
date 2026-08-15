/*
 * GraceVista source-parity repair.
 * Move exact-named source TextFrames into a printable layer whose name contains
 * 「背景」. The strict runtime then preserves adjacent fixed labels instead of
 * treating them as stale overlapping text.
 */
(function (invocationArguments) {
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
    if (typeof JSON !== "undefined" && JSON.stringify) {
      return JSON.stringify(value, null, 2);
    }
    if (value === null) return "null";
    if (value instanceof Array) {
      var values = [];
      for (var index = 0; index < value.length; index++) {
        values.push(stringify(value[index]));
      }
      return "[" + values.join(",") + "]";
    }
    if (typeof value === "object") {
      var fields = [];
      for (var key in value) {
        if (!value.hasOwnProperty(key)) continue;
        fields.push('"' + escapeJson(key) + '":' + stringify(value[key]));
      }
      return "{" + fields.join(",") + "}";
    }
    if (typeof value === "string") return '"' + escapeJson(value) + '"';
    if (typeof value === "number") return isFinite(value) ? String(value) : "null";
    if (typeof value === "boolean") return value ? "true" : "false";
    return "null";
  }

  function readJson(file) {
    file.encoding = "UTF-8";
    if (!file.open("r")) throw new Error("cannot open config: " + file.fsName);
    var value = parseJson(file.read());
    file.close();
    return value;
  }

  function writeJson(file, value) {
    file.encoding = "UTF-8";
    if (!file.open("w")) throw new Error("cannot open report: " + file.fsName);
    file.write(stringify(value));
    file.close();
  }

  function exactFrames(documentRef, name) {
    var matches = [];
    for (var index = 0; index < documentRef.textFrames.length; index++) {
      var frame = null;
      try { frame = documentRef.textFrames[index]; } catch (_) { continue; }
      try {
        if (String(frame.name || "") === name) matches.push(frame);
      } catch (_) {}
    }
    if (matches.length === 0) {
      try {
        var exact = documentRef.textFrames.getByName(name);
        if (exact && String(exact.name || "") === name) matches.push(exact);
      } catch (_) {}
    }
    return matches;
  }

  function findOrCreateLayer(documentRef, name) {
    for (var index = 0; index < documentRef.layers.length; index++) {
      if (String(documentRef.layers[index].name || "") === name) {
        return documentRef.layers[index];
      }
    }
    var layer = documentRef.layers.add();
    layer.name = name;
    return layer;
  }

  function processJob(job) {
    var inputFile = new File(String(job.inputAi));
    var outputFile = new File(String(job.outputAi));
    if (!inputFile.exists) throw new Error("input AI not found: " + inputFile.fsName);
    if (outputFile.exists) throw new Error("refusing to overwrite: " + outputFile.fsName);

    var documentRef = app.open(inputFile);
    var moved = [];
    var stage = "opened";
    try {
      var layerName = String(job.backgroundLayer || "差込保護背景");
      if (layerName.indexOf("背景") < 0) {
        throw new Error("background layer name must contain 背景: " + layerName);
      }
      stage = "create background layer";
      var targetLayer = findOrCreateLayer(documentRef, layerName);
      targetLayer.visible = true;
      targetLayer.printable = true;
      targetLayer.locked = false;
      targetLayer.zOrder(ZOrderMethod.BRINGTOFRONT);

      for (var targetIndex = 0; targetIndex < job.targets.length; targetIndex++) {
        var targetName = String(job.targets[targetIndex]);
        stage = "find exact frame " + targetName;
        var matches = exactFrames(documentRef, targetName);
        if (matches.length !== 1) {
          throw new Error(
            "exact TextFrame count mismatch for " + targetName + ": " + matches.length
          );
        }
        var frame = matches[0];
        stage = "read position " + targetName;
        var before = [frame.position[0], frame.position[1]];
        stage = "move frame " + targetName;
        var movedFrame = frame.move(targetLayer, ElementPlacement.PLACEATBEGINNING);
        var after = before;
        try {
          if (movedFrame) after = [movedFrame.position[0], movedFrame.position[1]];
        } catch (_) {}
        moved.push({
          name: targetName,
          positionBefore: before,
          positionAfter: after,
          targetLayer: layerName
        });
      }

      stage = "save output";
      var saveOptions = new IllustratorSaveOptions();
      saveOptions.pdfCompatible = true;
      saveOptions.compressed = true;
      documentRef.saveAs(outputFile, saveOptions);
      documentRef.close(SaveOptions.DONOTSAVECHANGES);
      documentRef = null;
      return {
        inputAi: inputFile.fsName,
        outputAi: outputFile.fsName,
        backgroundLayer: layerName,
        moved: moved
      };
    } catch (error) {
      throw new Error(stage + ": " + String(error && error.message ? error.message : error));
    } finally {
      if (documentRef) {
        try { documentRef.close(SaveOptions.DONOTSAVECHANGES); } catch (_) {}
      }
    }
  }

  if (!invocationArguments || !invocationArguments.length) {
    throw new Error("config path argument is required");
  }
  if (app.documents.length !== 0) {
    throw new Error("Illustrator documents must be closed before repair");
  }
  var configFile = new File(String(invocationArguments[0]));
  var config = readJson(configFile);
  var report = {schemaVersion: 1, status: "pass", jobs: []};
  try {
    for (var jobIndex = 0; jobIndex < config.jobs.length; jobIndex++) {
      report.jobs.push(processJob(config.jobs[jobIndex]));
    }
    writeJson(new File(String(config.reportJson)), report);
  } catch (error) {
    report.status = "fail";
    report.error = String(error && error.message ? error.message : error);
    writeJson(new File(String(config.reportJson)), report);
    throw error;
  }
}(arguments));
