/*
 * normal-03 2026.07.24.3
 *
 * point1 / point2_point3_display の2行表示領域に合わせて、既存の白い装飾枠を
 * 下方向へ拡張する。point2_point3_display はArea TextのMIDDLE再配置による
 * Illustrator文字送り崩れを避けるため、TOP基準の論理枠と行送りも確定する。
 * 他の固定要素、レイヤー順、共通runtimeは変更しない。
 */

(function (invocationArguments) {
  if (typeof DialogModes === "undefined") { var DialogModes = { NO: 3 }; }
  while (
    invocationArguments &&
    invocationArguments.length === 1 &&
    typeof invocationArguments[0] === "object" &&
    invocationArguments[0] !== invocationArguments
  ) {
    invocationArguments = invocationArguments[0];
  }

  function readJson(path) {
    var file = new File(String(path));
    if (!file.exists) throw new Error("Config not found: " + file.fsName);
    file.encoding = "UTF-8";
    if (!file.open("r")) throw new Error("Cannot open config: " + file.fsName);
    var text = file.read();
    file.close();
    var cleaned = String(text).replace(/^\uFEFF/, "");
    if (typeof JSON !== "undefined" && JSON.parse) return JSON.parse(cleaned);
    return eval("(" + cleaned + ")");
  }

  function quoteString(value) {
    return '"' + String(value)
      .replace(/\\/g, "\\\\")
      .replace(/"/g, '\\"')
      .replace(/\r/g, "\\r")
      .replace(/\n/g, "\\n")
      .replace(/\t/g, "\\t") + '"';
  }

  function stringifyJson(value, depth) {
    var indent = "";
    var childIndent = "";
    var i;
    depth = depth || 0;
    for (i = 0; i < depth; i++) indent += "  ";
    childIndent = indent + "  ";
    if (value === null) return "null";
    if (typeof value === "string") return quoteString(value);
    if (typeof value === "number" || typeof value === "boolean") return String(value);
    if (value instanceof Array) {
      if (!value.length) return "[]";
      var arrayItems = [];
      for (i = 0; i < value.length; i++) {
        arrayItems.push(childIndent + stringifyJson(value[i], depth + 1));
      }
      return "[\n" + arrayItems.join(",\n") + "\n" + indent + "]";
    }
    if (typeof value === "object") {
      var objectItems = [];
      for (var key in value) {
        if (!value.hasOwnProperty(key)) continue;
        objectItems.push(
          childIndent + quoteString(key) + ": " +
            stringifyJson(value[key], depth + 1)
        );
      }
      if (!objectItems.length) return "{}";
      return "{\n" + objectItems.join(",\n") + "\n" + indent + "}";
    }
    return "null";
  }

  function writeText(path, text) {
    var file = new File(String(path));
    if (!file.parent.exists && !file.parent.create()) {
      throw new Error("Cannot create output folder: " + file.parent.fsName);
    }
    file.encoding = "UTF-8";
    if (!file.open("w")) throw new Error("Cannot write: " + file.fsName);
    file.write(String(text));
    file.close();
  }

  function round(value) {
    return Math.round(Number(value) * 1000) / 1000;
  }

  function boundsObject(bounds) {
    return {
      left: round(bounds[0]),
      top: round(bounds[1]),
      right: round(bounds[2]),
      bottom: round(bounds[3]),
      width: round(bounds[2] - bounds[0]),
      height: round(bounds[1] - bounds[3])
    };
  }

  function approximately(actual, expected, tolerance) {
    return Math.abs(Number(actual) - Number(expected)) <= Number(tolerance);
  }

  function findUniqueBackground(doc, expected) {
    var matches = [];
    for (var i = 0; i < doc.pathItems.length; i++) {
      var item = doc.pathItems[i];
      var bounds;
      try {
        bounds = item.visibleBounds;
        if (!item.filled || !item.stroked) continue;
        if (String(item.layer.name) !== "テキスト") continue;
      } catch (_) {
        continue;
      }
      if (
        approximately(bounds[0], expected.left, expected.tolerance) &&
        approximately(bounds[1], expected.top, expected.tolerance) &&
        approximately(bounds[2], expected.right, expected.tolerance) &&
        approximately(bounds[3], expected.bottom, expected.tolerance)
      ) {
        matches.push(item);
      }
    }
    if (matches.length !== 1) {
      throw new Error(
        expected.id + " background candidate count=" + matches.length
      );
    }
    return matches[0];
  }

  function moveCoordinate(point, coordinateName, axis, threshold, delta) {
    var coordinate = point[coordinateName];
    var shouldMove = axis === 0 ?
      coordinate[axis] > threshold :
      coordinate[axis] < threshold;
    if (!shouldMove) return;
    var next = [coordinate[0], coordinate[1]];
    next[axis] += delta;
    point[coordinateName] = next;
  }

  function extendBackground(item, targetBottom, targetRight) {
    var before = boundsObject(item.visibleBounds);
    var deltaY = Number(targetBottom) - before.bottom;
    var deltaX = targetRight === null || targetRight === undefined ?
      0 : Number(targetRight) - before.right;
    var middleY = (before.top + before.bottom) / 2;
    var middleX = (before.left + before.right) / 2;
    for (var i = 0; i < item.pathPoints.length; i++) {
      var point = item.pathPoints[i];
      moveCoordinate(point, "anchor", 1, middleY, deltaY);
      moveCoordinate(point, "leftDirection", 1, middleY, deltaY);
      moveCoordinate(point, "rightDirection", 1, middleY, deltaY);
      if (deltaX !== 0) {
        moveCoordinate(point, "anchor", 0, middleX, deltaX);
        moveCoordinate(point, "leftDirection", 0, middleX, deltaX);
        moveCoordinate(point, "rightDirection", 0, middleX, deltaX);
      }
    }
    return {
      before: before,
      after: boundsObject(item.visibleBounds),
      deltaBottom: round(deltaY),
      deltaRight: round(deltaX)
    };
  }

  function namedTextFrameCount(doc, name) {
    var count = 0;
    for (var i = 0; i < doc.textFrames.length; i++) {
      if (String(doc.textFrames[i].name) === String(name)) count++;
    }
    return count;
  }

  function findUniqueTextFrame(doc, name) {
    var matches = [];
    for (var i = 0; i < doc.textFrames.length; i++) {
      if (String(doc.textFrames[i].name) === String(name)) {
        matches.push(doc.textFrames[i]);
      }
    }
    if (matches.length !== 1) {
      throw new Error(name + " named TextFrame count=" + matches.length);
    }
    return matches[0];
  }

  function findUniquePathItem(doc, name) {
    var matches = [];
    for (var i = 0; i < doc.pathItems.length; i++) {
      if (String(doc.pathItems[i].name) === String(name)) {
        matches.push(doc.pathItems[i]);
      }
    }
    if (matches.length !== 1) {
      throw new Error(name + " named PathItem count=" + matches.length);
    }
    return matches[0];
  }

  function setVerticalBounds(item, targetTop, targetBottom) {
    var before = boundsObject(item.visibleBounds);
    var deltaTop = Number(targetTop) - before.top;
    var deltaBottom = Number(targetBottom) - before.bottom;
    var middleY = (before.top + before.bottom) / 2;
    var itemLocked = item.locked;
    var itemHidden = item.hidden;
    var layerStates = [];
    var currentLayer = item.layer;
    while (currentLayer && String(currentLayer.typename) === "Layer") {
      layerStates.push({
        layer: currentLayer,
        locked: currentLayer.locked,
        visible: currentLayer.visible
      });
      currentLayer.locked = false;
      currentLayer.visible = true;
      currentLayer = currentLayer.parent;
    }
    item.locked = false;
    item.hidden = false;
    try {
      for (var i = 0; i < item.pathPoints.length; i++) {
        var point = item.pathPoints[i];
        var coordinateNames = ["anchor", "leftDirection", "rightDirection"];
        for (var coordinateIndex = 0;
          coordinateIndex < coordinateNames.length;
          coordinateIndex++
        ) {
          var coordinateName = coordinateNames[coordinateIndex];
          var coordinate = point[coordinateName];
          var next = [coordinate[0], coordinate[1]];
          next[1] += coordinate[1] > middleY ? deltaTop : deltaBottom;
          point[coordinateName] = next;
        }
      }
    } finally {
      item.locked = itemLocked;
      item.hidden = itemHidden;
      for (var layerIndex = layerStates.length - 1; layerIndex >= 0; layerIndex--) {
        layerStates[layerIndex].layer.locked = layerStates[layerIndex].locked;
        layerStates[layerIndex].layer.visible = layerStates[layerIndex].visible;
      }
    }
    return {
      before: before,
      after: boundsObject(item.visibleBounds),
      deltaTop: round(deltaTop),
      deltaBottom: round(deltaBottom)
    };
  }

  function setTextFrameLeading(textFrame, targetLeading) {
    var before = null;
    try {
      before = round(textFrame.textRange.characterAttributes.leading);
    } catch (_) {}
    textFrame.textRange.characterAttributes.autoLeading = false;
    textFrame.textRange.characterAttributes.leading = Number(targetLeading);
    return {
      before: before,
      after: round(textFrame.textRange.characterAttributes.leading)
    };
  }

  function centerTextFrameVertically(textFrame, background) {
    var before = boundsObject(textFrame.visibleBounds);
    var backgroundBounds = boundsObject(background.visibleBounds);
    var textCenterY = (before.top + before.bottom) / 2;
    var backgroundCenterY =
      (backgroundBounds.top + backgroundBounds.bottom) / 2;
    var deltaY = backgroundCenterY - textCenterY;
    textFrame.translate(0, deltaY);
    return {
      before: before,
      after: boundsObject(textFrame.visibleBounds),
      deltaY: round(deltaY)
    };
  }

  var args = [];
  try {
    for (var argumentIndex = 0; argumentIndex < invocationArguments.length; argumentIndex++) {
      args.push(String(invocationArguments[argumentIndex]));
    }
  } catch (_) {}
  if (!args.length) throw new Error("Config path argument is required.");

  var config = readJson(args[0]);
  var inputFile = new File(String(config.inputAi));
  var outputFile = new File(String(config.outputAi));
  var report = {
    schemaVersion: 1,
    status: "fail",
    inputAi: inputFile.fsName,
    outputAi: outputFile.fsName,
    targetVisibleBottom: Number(config.targetVisibleBottom),
    changes: [],
    issues: []
  };
  var documentRef = null;
  var stage = "before_open";
  try {
    if (!inputFile.exists) throw new Error("Input AI not found: " + inputFile.fsName);
    if (outputFile.exists) throw new Error("Refusing to overwrite: " + outputFile.fsName);
    app.userInteractionLevel = UserInteractionLevel.DONTDISPLAYALERTS;
    documentRef = app.open(inputFile);
    stage = "after_open";
    app.activeDocument = documentRef;

    var definitions = [
      {
        id: "point1",
        fixedName: "fixed_point1_background",
        expected: {
          id: "point1",
          left: 204.222,
          top: -389.744,
          right: 327.17,
          bottom: -405.637,
          tolerance: 0.35
        },
        targetRight: Number(config.point1TargetVisibleRight)
      },
      {
        id: "point2_point3_display",
        fixedName: "fixed_point2_point3_background",
        expected: {
          id: "point2_point3_display",
          left: 329.805,
          top: -389.954,
          right: 494.106,
          bottom: -405.427,
          tolerance: 0.35
        },
        targetRight: null,
        logicalTop: Number(config.point23LogicalTop),
        logicalBottom: Number(config.point23LogicalBottom),
        leading: Number(config.point23Leading)
      }
    ];

    for (var definitionIndex = 0; definitionIndex < definitions.length; definitionIndex++) {
      var definition = definitions[definitionIndex];
      stage = definition.id + ":count_text";
      if (namedTextFrameCount(documentRef, definition.id) !== 1) {
        throw new Error(definition.id + " named TextFrame is not unique");
      }
      stage = definition.id + ":find_background";
      var background = findUniqueBackground(documentRef, definition.expected);
      stage = definition.id + ":extend_background";
      var change = extendBackground(
        background,
        Number(config.targetVisibleBottom),
        definition.targetRight
      );
      stage = definition.id + ":name_background";
      background.name = definition.fixedName;
      stage = definition.id + ":find_source_text";
      var sourceTextFrame = findUniqueTextFrame(documentRef, definition.id);
      stage = definition.id + ":center_source_text";
      change.sourceTextFrame = centerTextFrameVertically(
        sourceTextFrame,
        background
      );
      if (
        definition.logicalTop !== undefined &&
        definition.logicalTop !== null &&
        !isNaN(definition.logicalTop)
      ) {
        stage = definition.id + ":set_logical_bounds";
        change.logicalBounds = setVerticalBounds(
          findUniquePathItem(documentRef, definition.id),
          definition.logicalTop,
          definition.logicalBottom
        );
        stage = definition.id + ":set_leading";
        change.sourceTextFrame.leading = setTextFrameLeading(
          sourceTextFrame,
          definition.leading
        );
      }
      change.id = definition.id;
      change.fixedName = definition.fixedName;
      report.changes.push(change);
    }

    stage = "validate_changes";
    for (var checkIndex = 0; checkIndex < report.changes.length; checkIndex++) {
      var after = report.changes[checkIndex].after;
      if (!approximately(after.bottom, config.targetVisibleBottom, 0.05)) {
        report.issues.push(
          report.changes[checkIndex].id + " bottom=" + after.bottom
        );
      }
      if (report.changes[checkIndex].logicalBounds) {
        var logicalAfter = report.changes[checkIndex].logicalBounds.after;
        if (
          !approximately(logicalAfter.top, config.point23LogicalTop, 0.05) ||
          !approximately(logicalAfter.bottom, config.point23LogicalBottom, 0.05)
        ) {
          report.issues.push(
            report.changes[checkIndex].id +
              " logical bounds=" + logicalAfter.top + "," +
              logicalAfter.bottom
          );
        }
        if (
          !approximately(
            report.changes[checkIndex].sourceTextFrame.leading.after,
            config.point23Leading,
            0.01
          )
        ) {
          report.issues.push(
            report.changes[checkIndex].id + " leading=" +
              report.changes[checkIndex].sourceTextFrame.leading.after
          );
        }
      }
    }
    if (report.issues.length) throw new Error(report.issues.join("; "));

    if (!outputFile.parent.exists && !outputFile.parent.create()) {
      throw new Error("Cannot create output directory: " + outputFile.parent.fsName);
    }
    var saveOptions = new IllustratorSaveOptions();
    saveOptions.pdfCompatible = true;
    saveOptions.embedLinkedFiles = true;
    saveOptions.compressed = true;
    stage = "save_output";
    documentRef.saveAs(outputFile, saveOptions);
    report.status = "pass";
    report.openDocumentCountBeforeClose = app.documents.length;
    documentRef.close(SaveOptions.DONOTSAVECHANGES);
    documentRef = null;
    report.openDocumentCountAfter = app.documents.length;
  } catch (error) {
    report.issues.push(
      stage + ": " + String(error) +
        (error && error.line ? " line=" + error.line : "")
    );
    try {
      if (documentRef) documentRef.close(SaveOptions.DONOTSAVECHANGES);
    } catch (_) {}
    report.openDocumentCountAfter = app.documents.length;
  }

  writeText(config.reportJson, stringifyJson(report, 0) + "\n");
  writeText(
    config.logFile,
    "[POINT-BACKGROUND] status=" + report.status +
      " issues=" + report.issues.length +
      " openDocumentsAfter=" + report.openDocumentCountAfter + "\n"
  );
  if (report.status !== "pass") {
    throw new Error("normal-03 v3 point background patch failed: " + report.issues.join("; "));
  }
})(
  typeof arguments !== "undefined" ? arguments : []
);
