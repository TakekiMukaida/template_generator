/*
 * sourceを保存せず、交通共通ancestor group移動のvisual prototype PDFを出す。
 */
(function (invocationArguments) {
  function findUniqueLayer(documentRef, name) {
    var matches = [];
    for (var index = 0; index < documentRef.layers.length; index++) {
      if (String(documentRef.layers[index].name || "") === name) {
        matches.push(documentRef.layers[index]);
      }
    }
    if (matches.length !== 1) {
      throw new Error("Expected one top layer " + name + ", found " + matches.length);
    }
    return matches[0];
  }
  function findUniqueFrame(documentRef, name) {
    var matches = [];
    for (var index = 0; index < documentRef.textFrames.length; index++) {
      if (String(documentRef.textFrames[index].name || "") === name) {
        matches.push(documentRef.textFrames[index]);
      }
    }
    if (matches.length !== 1) {
      throw new Error("Expected one frame " + name + ", found " + matches.length);
    }
    return matches[0];
  }
  function topGroup(frame) {
    var current = frame.parent;
    while (current.parent && current.parent.typename !== "Layer") {
      current = current.parent;
    }
    if (current.typename !== "GroupItem") {
      throw new Error("Expected top GroupItem for " + frame.name);
    }
    return current;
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
  if (!invocationArguments || invocationArguments.length < 3) {
    throw new Error("input AI, output PDF, and reorder flag are required");
  }
  var inputFile = new File(String(invocationArguments[0]));
  var outputFile = new File(String(invocationArguments[1]));
  var reorder = String(invocationArguments[2]) === "true";
  var documentRef = null;
  var previousLevel = app.userInteractionLevel;
  try {
    app.userInteractionLevel = UserInteractionLevel.DONTDISPLAYALERTS;
    documentRef = app.open(inputFile);
    var walking = findUniqueFrame(documentRef, "walking_time");
    var station = findUniqueFrame(documentRef, "station_name");
    var route = findUniqueFrame(documentRef, "route_display");
    var group = topGroup(walking);
    if (
      String(group.uuid || "") !== String(topGroup(station).uuid || "") ||
      String(group.uuid || "") !== String(topGroup(route).uuid || "")
    ) {
      throw new Error("Traffic frames do not share one top ancestor group");
    }
    var textLayer = findUniqueLayer(documentRef, "テキスト");
    var planSourceLayer = findUniqueLayer(documentRef, "間取り");
    group.move(textLayer, ElementPlacement.PLACEATEND);
    if (reorder) {
      textLayer.move(planSourceLayer, ElementPlacement.PLACEBEFORE);
    }
    if (
      layerPath(walking) !== "テキスト" ||
      layerPath(station) !== "テキスト" ||
      layerPath(route) !== "テキスト"
    ) {
      throw new Error("Traffic group did not move to exact text layer");
    }
    findUniqueFrame(documentRef, "extra_point").name =
      "additional_selling_point_4";
    var hiddenLayers = [
      "__text_bounds_debug__",
      "__plan_bounds_debug__",
      "__equipment_library__",
      "__equipment_slots__"
    ];
    for (var hiddenIndex = 0; hiddenIndex < hiddenLayers.length; hiddenIndex++) {
      var hiddenLayer = findUniqueLayer(documentRef, hiddenLayers[hiddenIndex]);
      hiddenLayer.visible = false;
      hiddenLayer.printable = false;
    }
    if (!outputFile.parent.exists && !outputFile.parent.create()) {
      throw new Error("Cannot create prototype output folder");
    }
    var options = new PDFSaveOptions();
    options.compatibility = PDFCompatibility.ACROBAT8;
    options.generateThumbnails = true;
    options.embedICCProfile = true;
    options.preserveEditability = true;
    options.viewAfterSaving = false;
    options.saveMultipleArtboards = false;
    documentRef.saveAs(outputFile, options);
    return outputFile.fsName;
  } finally {
    if (documentRef) {
      try { documentRef.close(SaveOptions.DONOTSAVECHANGES); } catch (_) {}
    }
    try { app.userInteractionLevel = previousLevel; } catch (_) {}
  }
}(arguments));
