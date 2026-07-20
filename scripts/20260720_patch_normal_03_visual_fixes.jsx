/* normal-03の価格書体とLife Information距離枠をテンプレート固有で調整する。 */
(function (invocationArguments) {
  function unwrapScriptArguments(value) {
    var current = value;
    while (current && current.length === 1 && typeof current[0] === "object" && current[0] !== current) {
      current = current[0];
    }
    return current;
  }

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

  function frameRecord(frame) {
    var attributes = frame.textRange.characterAttributes;
    return {
      name: String(frame.name || ""),
      contents: String(frame.contents || ""),
      postScriptName: String(attributes.textFont.name || ""),
      horizontalScale: round(attributes.horizontalScale),
      position: {
        x: round(frame.position[0]),
        y: round(frame.position[1])
      },
      visibleBounds: boundsObject(frame.visibleBounds)
    };
  }

  function findTextFrame(documentRef, name) {
    var matches = [];
    for (var index = 0; index < documentRef.textFrames.length; index++) {
      if (String(documentRef.textFrames[index].name || "") === String(name)) {
        matches.push(documentRef.textFrames[index]);
      }
    }
    if (matches.length !== 1) {
      throw new Error("TextFrame " + name + " expected=1 actual=" + matches.length);
    }
    return matches[0];
  }

  function findTopLayer(documentRef, name) {
    for (var index = 0; index < documentRef.layers.length; index++) {
      if (String(documentRef.layers[index].name || "") === String(name)) {
        return documentRef.layers[index];
      }
    }
    throw new Error("Layer not found: " + name);
  }

  function findPathItem(layer, name) {
    var matches = [];
    for (var index = 0; index < layer.pathItems.length; index++) {
      if (String(layer.pathItems[index].name || "") === String(name)) {
        matches.push(layer.pathItems[index]);
      }
    }
    if (matches.length !== 1) {
      throw new Error("PathItem " + name + " expected=1 actual=" + matches.length);
    }
    return matches[0];
  }

  function setFrameFont(frame, font) {
    frame.textRange.characterAttributes.textFont = font;
    for (var index = 0; index < frame.characters.length; index++) {
      frame.characters[index].characterAttributes.textFont = font;
    }
  }

  function setFrameHorizontalScale(frame, horizontalScale) {
    var scale = Number(horizontalScale);
    if (!(scale > 0 && scale <= 100)) {
      throw new Error("Price horizontal scale must be greater than 0 and at most 100");
    }
    frame.textRange.characterAttributes.horizontalScale = scale;
    for (var index = 0; index < frame.characters.length; index++) {
      frame.characters[index].characterAttributes.horizontalScale = scale;
    }
  }

  function movePointX(pathPoint, delta) {
    var anchor = pathPoint.anchor;
    var leftDirection = pathPoint.leftDirection;
    var rightDirection = pathPoint.rightDirection;
    pathPoint.anchor = [anchor[0] + delta, anchor[1]];
    pathPoint.leftDirection = [leftDirection[0] + delta, leftDirection[1]];
    pathPoint.rightDirection = [rightDirection[0] + delta, rightDirection[1]];
  }

  function movePointY(pathPoint, delta) {
    var anchor = pathPoint.anchor;
    var leftDirection = pathPoint.leftDirection;
    var rightDirection = pathPoint.rightDirection;
    pathPoint.anchor = [anchor[0], anchor[1] + delta];
    pathPoint.leftDirection = [leftDirection[0], leftDirection[1] + delta];
    pathPoint.rightDirection = [rightDirection[0], rightDirection[1] + delta];
  }

  function expandHorizontalEdges(path, leftAmount, rightAmount) {
    var before = boundsObject(path.geometricBounds);
    var left = Number(path.geometricBounds[0]);
    var right = Number(path.geometricBounds[2]);
    var leftDelta = Number(leftAmount || 0);
    var rightDelta = Number(rightAmount || 0);
    if (!(leftDelta > 0)) throw new Error("Left expansion must be positive");
    if (!(rightDelta > 0)) throw new Error("Right expansion must be positive");
    for (var index = 0; index < path.pathPoints.length; index++) {
      if (Math.abs(Number(path.pathPoints[index].anchor[0]) - left) < 0.01) {
        movePointX(path.pathPoints[index], -leftDelta);
      }
      if (Math.abs(Number(path.pathPoints[index].anchor[0]) - right) < 0.01) {
        movePointX(path.pathPoints[index], rightDelta);
      }
    }
    return {
      before: before,
      appliedLeftEdgeDelta: round(leftDelta),
      appliedRightEdgeDelta: round(rightDelta),
      after: boundsObject(path.geometricBounds)
    };
  }

  function moveBoundsDown(path, amount) {
    var before = boundsObject(path.geometricBounds);
    var downwardAmount = Number(amount || 0);
    if (!(downwardAmount > 0)) throw new Error("Downward offset must be positive");
    for (var index = 0; index < path.pathPoints.length; index++) {
      movePointY(path.pathPoints[index], -downwardAmount);
    }
    return {
      before: before,
      appliedDownwardOffset: round(downwardAmount),
      after: boundsObject(path.geometricBounds)
    };
  }

  invocationArguments = unwrapScriptArguments(invocationArguments);
  var configPath = invocationArguments && invocationArguments.length
    ? String(invocationArguments[0])
    : new File($.fileName).parent.fsName + "/visual-fix.config.json";
  var configFile = new File(configPath);
  var config = readJson(configFile);
  var inputFile = new File(resolvePath(config.inputAi, configFile.parent));
  var outputFile = new File(resolvePath(config.outputAi, configFile.parent));
  var reportFile = new File(resolvePath(config.reportJson, configFile.parent));
  if (!inputFile.exists) throw new Error("Input AI not found: " + inputFile.fsName);
  ensureFolder(outputFile.parent);
  ensureFolder(reportFile.parent);

  var documentRef = null;
  var report = {
    status: "fail",
    inputAi: inputFile.fsName,
    outputAi: outputFile.fsName,
    price: null,
    lifeInformationDistanceLogicalBounds: null,
    walkingTimeLogicalBounds: null
  };
  try {
    if (inputFile.fsName !== outputFile.fsName) {
      if (outputFile.exists && !outputFile.remove()) {
        throw new Error("Cannot replace output AI: " + outputFile.fsName);
      }
      if (!inputFile.copy(outputFile)) {
        throw new Error("Cannot copy input AI: " + inputFile.fsName);
      }
    }
    documentRef = app.open(outputFile);

    var priceFrame = findTextFrame(documentRef, "price");
    var priceBefore = frameRecord(priceFrame);
    if (priceBefore.postScriptName !== "KozGoPro-Regular") {
      throw new Error("Unexpected source price font: " + priceBefore.postScriptName);
    }
    var priceFont = app.textFonts.getByName(String(config.pricePostScriptName));
    setFrameFont(priceFrame, priceFont);
    setFrameHorizontalScale(priceFrame, config.priceHorizontalScalePercent);
    report.price = {
      before: priceBefore,
      after: frameRecord(priceFrame)
    };

    var boundsLayer = findTopLayer(documentRef, "__text_bounds_debug__");
    var distanceBounds = findPathItem(boundsLayer, "life_information_distance");
    report.lifeInformationDistanceLogicalBounds = expandHorizontalEdges(
      distanceBounds,
      config.lifeInformationDistanceLeftExpansionPt,
      config.lifeInformationDistanceRightExpansionPt
    );
    var walkingTimeBounds = findPathItem(boundsLayer, "walking_time");
    report.walkingTimeLogicalBounds = moveBoundsDown(
      walkingTimeBounds,
      config.walkingTimeDownwardOffsetPt
    );

    documentRef.save();
    report.status = "pass";
    reportFile.encoding = "UTF-8";
    if (!reportFile.open("w")) throw new Error("Cannot write report: " + reportFile.fsName);
    reportFile.write(stringify(report));
    reportFile.close();
    return "normal-03 visual fixes=pass output=" + outputFile.fsName;
  } finally {
    try { if (documentRef) documentRef.close(SaveOptions.DONOTSAVECHANGES); } catch (_) {}
  }
}(arguments));
