/*
 * gracevista-07 Gate3 runtime output AIのread-only post-audit。
 */
(function (invocationArguments) {
  function parseJson(text) {
    var cleaned = String(text || "").replace(/^\uFEFF/, "");
    if (typeof JSON !== "undefined" && JSON.parse) return JSON.parse(cleaned);
    return eval("(" + cleaned + ")");
  }
  function stringify(value) {
    if (value === null || value === undefined) return "null";
    if (typeof value === "string") {
      return '"' + value.replace(/\\/g, "\\\\").replace(/"/g, '\\"')
        .replace(/\r/g, "\\r").replace(/\n/g, "\\n") + '"';
    }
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
  function readJson(file) {
    file.encoding = "UTF-8";
    if (!file.open("r")) throw new Error("Cannot open config");
    var value = parseJson(file.read());
    file.close();
    return value;
  }
  function writeJson(file, value) {
    if (!file.parent.exists && !file.parent.create()) {
      throw new Error("Cannot create output folder");
    }
    file.encoding = "UTF-8";
    if (!file.open("w")) throw new Error("Cannot open output");
    file.write(stringify(value));
    file.close();
  }
  function findLayer(documentRef, name) {
    var matches = [];
    for (var index = 0; index < documentRef.layers.length; index++) {
      if (String(documentRef.layers[index].name || "") === name) {
        matches.push(documentRef.layers[index]);
      }
    }
    if (matches.length !== 1) {
      throw new Error("Expected one layer " + name + ", found " + matches.length);
    }
    return matches[0];
  }
  function findOptionalLayer(documentRef, name) {
    var matches = [];
    for (var index = 0; index < documentRef.layers.length; index++) {
      if (String(documentRef.layers[index].name || "") === name) {
        matches.push(documentRef.layers[index]);
      }
    }
    if (matches.length > 1) {
      throw new Error("Expected at most one layer " + name);
    }
    return matches.length === 1 ? matches[0] : null;
  }
  function hiddenNonprintingOrAbsent(layer) {
    return layer === null || (!layer.visible && !layer.printable);
  }
  function countNamed(collection, name) {
    var count = 0;
    for (var index = 0; index < collection.length; index++) {
      if (String(collection[index].name || "") === name) count++;
    }
    return count;
  }
  function namedContents(collection, name) {
    var values = [];
    for (var index = 0; index < collection.length; index++) {
      if (String(collection[index].name || "") === name) {
        values.push(String(collection[index].contents || ""));
      }
    }
    return values;
  }
  function contains(values, value) {
    for (var index = 0; index < values.length; index++) {
      if (String(values[index]) === String(value)) return true;
    }
    return false;
  }
  function allTrimmedEmpty(values) {
    for (var index = 0; index < values.length; index++) {
      if (String(values[index]).replace(/^\s+|\s+$/g, "") !== "") return false;
    }
    return true;
  }
  function countLayerTreePageItems(layer) {
    var count = Number(layer.pageItems.length);
    for (var index = 0; index < layer.layers.length; index++) {
      count += countLayerTreePageItems(layer.layers[index]);
    }
    return count;
  }
  function sortedCopy(values) {
    var copied = [];
    for (var index = 0; index < values.length; index++) {
      copied.push(String(values[index]));
    }
    return copied.sort();
  }
  function arraysEqual(left, right) {
    if (left.length !== right.length) return false;
    for (var index = 0; index < left.length; index++) {
      if (left[index] !== right[index]) return false;
    }
    return true;
  }
  if (!invocationArguments || !invocationArguments.length) {
    throw new Error("Config path is required");
  }
  var configFile = new File(String(invocationArguments[0]));
  var config = readJson(configFile);
  var inputFile = new File(String(config.inputAi));
  var outputFile = new File(String(config.outputJson));
  var documentRef = null;
  try {
    documentRef = app.open(inputFile);
    var textTargets = config.textTargets || [];
    var textTargetExpectedCounts = config.textTargetExpectedCounts || {};
    var emptyTextTargetNames = config.emptyTextTargetNames || [];
    var textIssues = [];
    var retainedEmptyTextFrames = [];
    for (var targetIndex = 0; targetIndex < textTargets.length; targetIndex++) {
      var textTarget = textTargets[targetIndex];
      var expectedTextTargetCount =
        textTargetExpectedCounts.hasOwnProperty(textTarget) ?
          Number(textTargetExpectedCounts[textTarget]) :
          1;
      var observedTextTargetCount = countNamed(documentRef.textFrames, textTarget);
      var contents = namedContents(documentRef.textFrames, textTarget);
      var emptyExpected = contains(emptyTextTargetNames, textTarget);
      var emptyShellPass =
        emptyExpected &&
        observedTextTargetCount <= 1 &&
        allTrimmedEmpty(contents);
      if (
        observedTextTargetCount !== expectedTextTargetCount &&
        !emptyShellPass
      ) {
        textIssues.push({
          name: textTarget,
          expectedCount: expectedTextTargetCount,
          observedCount: observedTextTargetCount,
          emptyExpected: emptyExpected,
          contents: contents
        });
      } else if (emptyExpected && observedTextTargetCount === 1) {
        retainedEmptyTextFrames.push({
          name: textTarget,
          contents: contents
        });
      }
    }
    var textBounds = findOptionalLayer(documentRef, "__text_bounds_debug__");
    var planBounds = findOptionalLayer(documentRef, "__plan_bounds_debug__");
    var library = findOptionalLayer(documentRef, "__equipment_library__");
    var slots = findOptionalLayer(documentRef, "__equipment_slots__");
    var output = findOptionalLayer(documentRef, "__equipment_output__");
    var planLayer = findLayer(documentRef, "図面");
    var photoGroupCount = countNamed(documentRef.groupItems, "img_living");
    var selectedCount = Number(config.selectedEquipmentCount || 0);
    var expectedEquipmentComponentIds =
      sortedCopy(config.expectedEquipmentComponentIds || []);
    var observedEquipmentComponentIds = [];
    var emptyEquipmentComponentIds = [];
    if (output !== null) {
      for (
        var outputGroupIndex = 0;
        outputGroupIndex < output.layers.length;
        outputGroupIndex++
      ) {
        var outputGroup = output.layers[outputGroupIndex];
        for (
          var outputComponentIndex = 0;
          outputComponentIndex < outputGroup.layers.length;
          outputComponentIndex++
        ) {
          var outputComponent = outputGroup.layers[outputComponentIndex];
          var outputComponentId = String(outputComponent.name || "");
          observedEquipmentComponentIds.push(outputComponentId);
          if (countLayerTreePageItems(outputComponent) < 1) {
            emptyEquipmentComponentIds.push(outputComponentId);
          }
        }
      }
    }
    observedEquipmentComponentIds = sortedCopy(observedEquipmentComponentIds);
    var equipmentPass =
      output !== null &&
      arraysEqual(
        observedEquipmentComponentIds,
        expectedEquipmentComponentIds
      ) &&
      emptyEquipmentComponentIds.length === 0;
    var planPass =
      Boolean(config.planExpected) ? planLayer.pageItems.length > 0 : true;
    var photoPass =
      Boolean(config.photoExpected) ? photoGroupCount === 1 : true;
    var hiddenPass =
      hiddenNonprintingOrAbsent(textBounds) &&
      hiddenNonprintingOrAbsent(planBounds) &&
      hiddenNonprintingOrAbsent(library) &&
      hiddenNonprintingOrAbsent(slots);
    var pass =
      textIssues.length === 0 &&
      equipmentPass &&
      planPass &&
      photoPass &&
      hiddenPass;
    writeJson(outputFile, {
      status: pass ? "pass" : "fail",
      inputAi: inputFile.fsName,
      textTargetIssues: textIssues,
      retainedEmptyTextFrames: retainedEmptyTextFrames,
      equipmentOutputPageItemCount:
        output === null ? 0 : countLayerTreePageItems(output),
      equipmentOutputLayerExists: output !== null,
      selectedEquipmentCount: selectedCount,
      expectedEquipmentComponentIds: expectedEquipmentComponentIds,
      observedEquipmentComponentIds: observedEquipmentComponentIds,
      emptyEquipmentComponentIds: emptyEquipmentComponentIds,
      equipmentComponentExactPass: equipmentPass,
      planLayerPageItemCount: Number(planLayer.pageItems.length),
      planExpected: Boolean(config.planExpected),
      photoGroupCount: photoGroupCount,
      photoExpected: Boolean(config.photoExpected),
      hiddenNonprintingLayersPass: hiddenPass,
      debugAndLibraryLayersMayBeAbsentAfterRuntimeCleanup: true,
      cleanupResidualCount: planPass ? 0 : 1,
      releaseReady: false
    });
    return outputFile.fsName;
  } finally {
    if (documentRef) {
      try { documentRef.close(SaveOptions.DONOTSAVECHANGES); } catch (_) {}
    }
  }
}(arguments));
