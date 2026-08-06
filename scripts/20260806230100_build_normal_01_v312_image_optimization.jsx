// normal-01 v311を変更せず、置換用見本画像と固定ラスターを適正解像度へ最適化する。
(function (scriptArguments) {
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
      for (var arrayIndex = 0; arrayIndex < value.length; arrayIndex += 1) {
        values.push(stringify(value[arrayIndex]));
      }
      return "[" + values.join(",") + "]";
    }
    var pairs = [];
    for (var key in value) {
      if (value.hasOwnProperty(key)) pairs.push(stringify(key) + ":" + stringify(value[key]));
    }
    return "{" + pairs.join(",") + "}";
  }

  function readJson(file) {
    file.encoding = "UTF-8";
    if (!file.open("r")) throw new Error("Cannot open config: " + file.fsName);
    var payload = parseJson(file.read());
    file.close();
    return payload;
  }

  function ensureFolder(folder) {
    if (folder.exists) return;
    if (!folder.parent.exists) ensureFolder(folder.parent);
    if (!folder.create()) throw new Error("Cannot create folder: " + folder.fsName);
  }

  function writeJson(file, payload) {
    ensureFolder(file.parent);
    file.encoding = "UTF-8";
    if (!file.open("w")) throw new Error("Cannot write report: " + file.fsName);
    file.write(stringify(payload));
    file.close();
  }

  function resolvePath(value, baseFolder) {
    var raw = String(value || "");
    if (/^(\/|[A-Za-z]:[\\\/])/.test(raw)) return raw;
    return baseFolder.fsName + "/" + raw.replace(/^\.\//, "");
  }

  function round(value) {
    return Math.round(Number(value) * 1000) / 1000;
  }

  function safeRead(reader, fallback) {
    try {
      var value = reader();
      return value === null || value === undefined ? fallback : value;
    } catch (_) {
      return fallback;
    }
  }

  function boundsArray(bounds) {
    return [round(bounds[0]), round(bounds[1]), round(bounds[2]), round(bounds[3])];
  }

  function boundsObject(item) {
    var visibleBounds = item.visibleBounds;
    var geometricBounds = item.geometricBounds;
    return {
      visible: boundsArray(visibleBounds),
      geometric: boundsArray(geometricBounds),
      width: round(visibleBounds[2] - visibleBounds[0]),
      height: round(visibleBounds[1] - visibleBounds[3])
    };
  }

  function sameBounds(left, right, tolerance) {
    if (!left || !right || left.length !== right.length) return false;
    for (var index = 0; index < left.length; index += 1) {
      if (Math.abs(Number(left[index]) - Number(right[index])) > Number(tolerance)) return false;
    }
    return true;
  }

  function layerPath(item) {
    var parts = [];
    var current = item;
    while (current) {
      var typename = safeRead(function () { return String(current.typename || ""); }, "");
      if (typename === "Document") break;
      var name = safeRead(function () { return String(current.name || ""); }, "");
      if (name) parts.unshift(name);
      current = safeRead(function () { return current.parent; }, null);
    }
    return parts.join("/");
  }

  function openDocumentRecords() {
    var records = [];
    for (var index = 0; index < app.documents.length; index += 1) {
      var documentRef = app.documents[index];
      records.push({
        name: String(documentRef.name || ""),
        path: safeRead(function () { return documentRef.fullName.fsName; }, ""),
        saved: !!safeRead(function () { return documentRef.saved; }, false)
      });
    }
    return records;
  }

  function rasterRecord(raster) {
    var bounds = boundsObject(raster);
    return {
      name: String(raster.name || ""),
      note: String(safeRead(function () { return raster.note; }, "")),
      layerPath: layerPath(raster),
      parentTypename: String(safeRead(function () { return raster.parent.typename; }, "")),
      parentName: String(safeRead(function () { return raster.parent.name; }, "")),
      opacity: round(safeRead(function () { return raster.opacity; }, 100)),
      blendingMode: String(safeRead(function () { return raster.blendingMode; }, "")),
      resolution: round(safeRead(function () { return raster.resolution; }, 0)),
      visibleBounds: bounds.visible,
      geometricBounds: bounds.geometric,
      width: bounds.width,
      height: bounds.height
    };
  }

  function findExactGroup(documentRef, name) {
    var matches = [];
    for (var index = 0; index < documentRef.groupItems.length; index += 1) {
      if (String(documentRef.groupItems[index].name || "") === String(name)) {
        matches.push(documentRef.groupItems[index]);
      }
    }
    if (matches.length !== 1) throw new Error("Group must be exact-one: " + name + "=" + matches.length);
    return matches[0];
  }

  function directNamedRaster(group, name) {
    var matches = [];
    for (var index = 0; index < group.rasterItems.length; index += 1) {
      var raster = group.rasterItems[index];
      if (raster.parent === group && String(raster.name || "") === String(name)) matches.push(raster);
    }
    if (matches.length !== 1) throw new Error("Raster must be exact-one: " + name + "=" + matches.length);
    return matches[0];
  }

  function distanceToExpectedBounds(raster, expectedBounds) {
    var bounds = raster.visibleBounds;
    var keys = ["left", "top", "right", "bottom"];
    var total = 0;
    for (var index = 0; index < keys.length; index += 1) {
      total += Math.abs(Number(bounds[index]) - Number(expectedBounds[keys[index]]));
    }
    return total;
  }

  function findFixedRaster(documentRef, target) {
    var candidates = [];
    for (var index = 0; index < documentRef.rasterItems.length; index += 1) {
      var raster = documentRef.rasterItems[index];
      if (String(raster.name || "") !== String(target.name || "")) continue;
      if (layerPath(raster).split("/")[0] !== String(target.topLayer)) continue;
      candidates.push({ raster: raster, distance: distanceToExpectedBounds(raster, target.expectedBounds) });
    }
    candidates.sort(function (left, right) { return left.distance - right.distance; });
    if (candidates.length < 1 || candidates[0].distance > Number(target.maximumBoundsDistance)) {
      throw new Error("Fixed raster not found: " + String(target.id));
    }
    if (candidates.length > 1 && Math.abs(candidates[0].distance - candidates[1].distance) < 0.01) {
      throw new Error("Fixed raster is ambiguous: " + String(target.id));
    }
    return candidates[0].raster;
  }

  function createInsertionMarker(documentRef, source) {
    var bounds = source.geometricBounds;
    var marker = documentRef.pathItems.rectangle(bounds[1], bounds[0], 0.1, 0.1);
    marker.name = "__normal_01_image_optimization_marker__";
    marker.filled = false;
    marker.stroked = false;
    marker.opacity = 0;
    marker.move(source, ElementPlacement.PLACEAFTER);
    return marker;
  }

  function restoreVisibleBounds(item, originalBounds) {
    var originalWidth = Number(originalBounds[2]) - Number(originalBounds[0]);
    var originalHeight = Number(originalBounds[1]) - Number(originalBounds[3]);
    item.width = originalWidth;
    item.height = originalHeight;
    item.left = Number(originalBounds[0]);
    item.top = Number(originalBounds[1]);
  }

  function optimizeRaster(documentRef, source, targetResolution, id) {
    var before = rasterRecord(source);
    var originalBounds = source.visibleBounds;
    var originalName = String(source.name || "");
    var originalNote = String(safeRead(function () { return source.note; }, ""));
    var originalOpacity = Number(safeRead(function () { return source.opacity; }, 100));
    var originalBlendingMode = safeRead(function () { return source.blendingMode; }, null);
    var marker = createInsertionMarker(documentRef, source);
    var options = new RasterizeOptions();
    options.resolution = Number(targetResolution);
    options.transparency = true;
    options.antiAliasingMethod = AntiAliasingMethod.ARTOPTIMIZED;
    options.padding = 0;
    options.convertSpotColors = false;
    options.convertTextToOutlines = false;
    var optimized = documentRef.rasterize(source, originalBounds, options);
    optimized.move(marker, ElementPlacement.PLACEBEFORE);
    marker.remove();
    restoreVisibleBounds(optimized, originalBounds);
    optimized.name = originalName;
    optimized.note = originalNote;
    optimized.opacity = originalOpacity;
    if (originalBlendingMode !== null) optimized.blendingMode = originalBlendingMode;
    var after = rasterRecord(optimized);
    if (!sameBounds(before.visibleBounds, after.visibleBounds, 0.05)) {
      throw new Error("Raster bounds changed: " + id);
    }
    if (before.parentTypename !== after.parentTypename || before.parentName !== after.parentName) {
      throw new Error("Raster parent changed: " + id);
    }
    if (before.name !== after.name || before.note !== after.note) {
      throw new Error("Raster identity changed: " + id);
    }
    return {
      id: String(id),
      targetResolution: Number(targetResolution),
      before: before,
      after: after
    };
  }

  function validatePhotoGroup(documentRef, target, expectedBounds) {
    var group = findExactGroup(documentRef, target.groupName);
    var raster = directNamedRaster(group, target.rasterName);
    var clippingMaskCount = 0;
    for (var index = 0; index < group.pathItems.length; index += 1) {
      if (safeRead(function () { return !!group.pathItems[index].clipping; }, false)) clippingMaskCount += 1;
    }
    return {
      groupName: String(target.groupName),
      rasterName: String(target.rasterName),
      clipped: !!group.clipped,
      clippingMaskCount: clippingMaskCount,
      raster: rasterRecord(raster),
      boundsMatch: sameBounds(expectedBounds, raster.visibleBounds, 0.05)
    };
  }

  function saveAi(documentRef, file) {
    ensureFolder(file.parent);
    if (file.exists && !file.remove()) throw new Error("Cannot replace AI: " + file.fsName);
    var options = new IllustratorSaveOptions();
    options.pdfCompatible = true;
    options.compressed = true;
    try { options.embedICCProfile = true; } catch (_) {}
    documentRef.saveAs(file, options);
  }

  function exportPng(documentRef, file, scalePercent) {
    ensureFolder(file.parent);
    if (file.exists && !file.remove()) throw new Error("Cannot replace PNG: " + file.fsName);
    var options = new ExportOptionsPNG24();
    options.antiAliasing = true;
    options.transparency = false;
    options.artBoardClipping = true;
    options.horizontalScale = Number(scalePercent);
    options.verticalScale = Number(scalePercent);
    documentRef.exportFile(file, ExportType.PNG24, options);
  }

  function auditReopenedAi(file, config, expectedPhotoBounds, expectedFixedBounds) {
    var documentRef = app.open(file);
    try {
      var photoReports = [];
      var issues = [];
      for (var photoIndex = 0; photoIndex < config.dynamicTargets.length; photoIndex += 1) {
        var photoTarget = config.dynamicTargets[photoIndex];
        var photoReport = validatePhotoGroup(
          documentRef,
          photoTarget,
          expectedPhotoBounds[String(photoTarget.groupName)]
        );
        photoReports.push(photoReport);
        if (!photoReport.clipped) issues.push("photo group is not clipped: " + photoTarget.groupName);
        if (photoReport.clippingMaskCount !== 1) issues.push("photo clipping mask count: " + photoTarget.groupName);
        if (!photoReport.boundsMatch) issues.push("photo raster bounds changed: " + photoTarget.groupName);
      }
      var fixedReports = [];
      for (var fixedIndex = 0; fixedIndex < config.fixedTargets.length; fixedIndex += 1) {
        var fixedTarget = config.fixedTargets[fixedIndex];
        var fixedRaster = findFixedRaster(documentRef, fixedTarget);
        var fixedRecord = rasterRecord(fixedRaster);
        fixedReports.push({ id: String(fixedTarget.id), raster: fixedRecord });
        if (!sameBounds(expectedFixedBounds[String(fixedTarget.id)], fixedRecord.visibleBounds, 0.1)) {
          issues.push("fixed raster bounds changed: " + fixedTarget.id);
        }
      }
      return {
        status: issues.length === 0 ? "pass" : "fail",
        issues: issues,
        photoTargets: photoReports,
        fixedTargets: fixedReports,
        rasterItemCount: Number(documentRef.rasterItems.length),
        artboardCount: Number(documentRef.artboards.length)
      };
    } finally {
      documentRef.close(SaveOptions.DONOTSAVECHANGES);
    }
  }

  var configPath = scriptArguments && scriptArguments.length ? String(scriptArguments[0]) : "build.config.json";
  var configFile = new File(configPath);
  if (!configFile.exists) configFile = new File(File($.fileName).parent.fsName + "/build.config.json");
  var config = readJson(configFile);
  var inputFile = new File(resolvePath(config.inputAi, configFile.parent));
  var outputAiFile = new File(resolvePath(config.outputs.baseAi, configFile.parent));
  var sourcePngFile = new File(resolvePath(config.outputs.sourcePng, configFile.parent));
  var candidatePngFile = new File(resolvePath(config.outputs.candidatePng, configFile.parent));
  var reportFile = new File(resolvePath(config.outputs.reportJson, configFile.parent));
  if (!inputFile.exists) throw new Error("Input AI is missing: " + inputFile.fsName);

  var previousLevel = app.userInteractionLevel;
  var previousDialogs = app.displayDialogs;
  var beforeDocuments = openDocumentRecords();
  var documentRef = null;
  var phase = "initialize";
  try {
    if (beforeDocuments.length !== 0) throw new Error("Illustrator has inherited open documents");
    app.userInteractionLevel = UserInteractionLevel.DONTDISPLAYALERTS;
    try { app.displayDialogs = DialogModes.NO; } catch (_) {}
    phase = "open_input";
    documentRef = app.open(inputFile);
    exportPng(documentRef, sourcePngFile, config.pngScalePercent);
    var expectedPhotoBounds = {};
    var expectedFixedBounds = {};
    var optimizationReports = [];
    phase = "optimize_dynamic_targets";
    for (var photoIndex = 0; photoIndex < config.dynamicTargets.length; photoIndex += 1) {
      var photoTarget = config.dynamicTargets[photoIndex];
      var photoGroup = findExactGroup(documentRef, photoTarget.groupName);
      var photoRaster = directNamedRaster(photoGroup, photoTarget.rasterName);
      expectedPhotoBounds[String(photoTarget.groupName)] = boundsArray(photoRaster.visibleBounds);
      optimizationReports.push(optimizeRaster(
        documentRef,
        photoRaster,
        photoTarget.targetResolution,
        photoTarget.groupName
      ));
    }
    phase = "optimize_fixed_targets";
    for (var fixedIndex = 0; fixedIndex < config.fixedTargets.length; fixedIndex += 1) {
      var fixedTarget = config.fixedTargets[fixedIndex];
      var fixedRaster = findFixedRaster(documentRef, fixedTarget);
      expectedFixedBounds[String(fixedTarget.id)] = boundsArray(fixedRaster.visibleBounds);
      optimizationReports.push(optimizeRaster(
        documentRef,
        fixedRaster,
        fixedTarget.targetResolution,
        fixedTarget.id
      ));
    }
    phase = "save_candidate";
    saveAi(documentRef, outputAiFile);
    phase = "export_candidate_png";
    exportPng(documentRef, candidatePngFile, config.pngScalePercent);
    documentRef.close(SaveOptions.DONOTSAVECHANGES);
    documentRef = null;
    phase = "reopen_audit";
    var reopenedAudit = auditReopenedAi(
      outputAiFile,
      config,
      expectedPhotoBounds,
      expectedFixedBounds
    );
    var afterDocuments = openDocumentRecords();
    var report = {
      status: reopenedAudit.status === "pass" && afterDocuments.length === 0 ? "pass" : "fail",
      phase: "complete",
      version: String(config.version),
      inputAi: inputFile.fsName,
      outputs: {
        baseAi: outputAiFile.fsName,
        sourcePng: sourcePngFile.fsName,
        candidatePng: candidatePngFile.fsName
      },
      sourceAiBytes: Number(inputFile.length),
      candidateAiBytes: Number(outputAiFile.length),
      optimizationReports: optimizationReports,
      reopenedAudit: reopenedAudit,
      beforeDocuments: beforeDocuments,
      afterDocuments: afterDocuments
    };
    writeJson(reportFile, report);
    return "normal-01 image optimization pass";
  } catch (error) {
    if (documentRef) {
      try { documentRef.close(SaveOptions.DONOTSAVECHANGES); } catch (_) {}
    }
    var failureReport = {
      status: "fail",
      phase: phase,
      error: String(error),
      beforeDocuments: beforeDocuments,
      afterDocuments: openDocumentRecords()
    };
    try { writeJson(reportFile, failureReport); } catch (_) {}
    throw error;
  } finally {
    app.userInteractionLevel = previousLevel;
    try { app.displayDialogs = previousDialogs; } catch (_) {}
  }
}(arguments));
