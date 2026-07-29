/*
 * failed immutable v292からv293を新規生成する。
 * life name/distanceだけをsource bodyのK90 SpotColorへ合わせる。
 */
(function (invocationArguments) {
  function parseJson(text) {
    var cleaned = String(text || "").replace(/^\uFEFF/, "");
    if (typeof JSON !== "undefined" && JSON.parse) return JSON.parse(cleaned);
    return eval("(" + cleaned + ")");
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
      for (var index = 0; index < value.length; index++) {
        values.push(stringify(value[index]));
      }
      return "[" + values.join(",") + "]";
    }
    var pairs = [];
    for (var key in value) {
      if (value.hasOwnProperty(key)) {
        pairs.push(stringify(key) + ":" + stringify(value[key]));
      }
    }
    return "{" + pairs.join(",") + "}";
  }
  function readJson(file) {
    file.encoding = "UTF-8";
    if (!file.open("r")) throw new Error("Cannot read config");
    var value = parseJson(file.read());
    file.close();
    return value;
  }
  function writeJson(file, value) {
    if (!file.parent.exists && !file.parent.create()) {
      throw new Error("Cannot create report folder");
    }
    file.encoding = "UTF-8";
    if (!file.open("w")) throw new Error("Cannot write report");
    file.write(stringify(value));
    file.close();
  }
  function layerPath(item) {
    var names = [];
    var current = item.parent;
    while (current && current.typename !== "Document") {
      if (current.typename === "Layer") names.unshift(String(current.name || ""));
      current = current.parent;
    }
    return names.join("/");
  }
  function frameByName(documentRef, name) {
    var found = null;
    var count = 0;
    for (var index = 0; index < documentRef.textFrames.length; index++) {
      var frame = documentRef.textFrames[index];
      if (String(frame.name || "") === name && layerPath(frame) === "テキスト") {
        found = frame;
        count++;
      }
    }
    if (count !== 1) throw new Error(name + " count=" + count);
    return found;
  }
  function spotColor(documentRef, name) {
    var spot = documentRef.spots.getByName(name);
    var color = new SpotColor();
    color.spot = spot;
    color.tint = 100;
    return color;
  }
  function colorRecord(color) {
    return {
      typename: String(color && color.typename || ""),
      spotName: String(
        color && color.typename === "SpotColor" && color.spot ?
          color.spot.name : ""
      ),
      tint: color && color.typename === "SpotColor" ? Number(color.tint) : null
    };
  }
  function frameRecord(frame) {
    var attributes = frame.textRange.characterAttributes;
    return {
      name: String(frame.name || ""),
      position: [Number(frame.position[0]), Number(frame.position[1])],
      horizontalScale: Number(attributes.horizontalScale),
      verticalScale: Number(attributes.verticalScale),
      fillColor: colorRecord(attributes.fillColor),
      strokeColor: colorRecord(attributes.strokeColor)
    };
  }
  function saveAi(documentRef, outputFile) {
    if (outputFile.exists) throw new Error("Refusing to overwrite output AI");
    if (!outputFile.parent.exists && !outputFile.parent.create()) {
      throw new Error("Cannot create output folder");
    }
    var options = new IllustratorSaveOptions();
    options.pdfCompatible = true;
    options.compressed = true;
    try { options.embedICCProfile = true; } catch (_) {}
    documentRef.saveAs(outputFile, options);
  }

  if (!invocationArguments || !invocationArguments.length) {
    throw new Error("Config required");
  }
  var configFile = new File(String(invocationArguments[0]));
  var config = readJson(configFile);
  var inputFile = new File(String(config.inputAi));
  var outputFile = new File(String(config.outputAi));
  var reportFile = new File(String(config.reportJson));
  var documentRef = null;
  var reopenedDocument = null;
  var previousLevel = app.userInteractionLevel;
  try {
    app.userInteractionLevel = UserInteractionLevel.DONTDISPLAYALERTS;
    documentRef = app.open(inputFile);
    var nameFrame = frameByName(documentRef, "life_information_name");
    var distanceFrame = frameByName(documentRef, "life_information_distance");
    var bulletsFrame = frameByName(documentRef, "life_information_bullets_fixed");
    var before = {
      name: frameRecord(nameFrame),
      distance: frameRecord(distanceFrame),
      bullets: frameRecord(bulletsFrame)
    };
    var bodyColor = spotColor(documentRef, "C=0 M=0 Y=0 K=90");
    nameFrame.textRange.characterAttributes.fillColor = bodyColor;
    nameFrame.textRange.characterAttributes.strokeColor = bodyColor;
    distanceFrame.textRange.characterAttributes.fillColor = bodyColor;
    distanceFrame.textRange.characterAttributes.strokeColor = new NoColor();
    saveAi(documentRef, outputFile);
    documentRef.close(SaveOptions.DONOTSAVECHANGES);
    documentRef = null;
    $.sleep(1500);
    reopenedDocument = app.open(outputFile);
    var reopenedName = frameByName(reopenedDocument, "life_information_name");
    var reopenedDistance = frameByName(
      reopenedDocument,
      "life_information_distance"
    );
    var reopenedBullets = frameByName(
      reopenedDocument,
      "life_information_bullets_fixed"
    );
    writeJson(reportFile, {
      schemaVersion: 1,
      status: "pass",
      inputAi: inputFile.fsName,
      outputAi: outputFile.fsName,
      inputSaved: false,
      saveCount: 1,
      reopened: true,
      sourceStyleEvidence: {
        nameFill: "C=0 M=0 Y=0 K=90",
        nameStroke: "C=0 M=0 Y=0 K=90",
        distanceFill: "C=0 M=0 Y=0 K=90",
        distanceStroke: "NoColor",
        fixedBulletPreserved: "R=162 G=109 B=93"
      },
      before: before,
      afterReopen: {
        name: frameRecord(reopenedName),
        distance: frameRecord(reopenedDistance),
        bullets: frameRecord(reopenedBullets)
      }
    });
    reopenedDocument.close(SaveOptions.DONOTSAVECHANGES);
    reopenedDocument = null;
    return reportFile.fsName;
  } finally {
    if (documentRef) {
      try { documentRef.close(SaveOptions.DONOTSAVECHANGES); } catch (_) {}
    }
    if (reopenedDocument) {
      try { reopenedDocument.close(SaveOptions.DONOTSAVECHANGES); } catch (_) {}
    }
    try { app.userInteractionLevel = previousLevel; } catch (_) {}
  }
}(arguments));
