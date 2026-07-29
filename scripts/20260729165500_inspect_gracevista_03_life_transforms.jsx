/*
 * life-information TextFrameのread-only transform evidenceを返す。
 */
(function (invocationArguments) {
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
    for (var index = 0; index < documentRef.textFrames.length; index++) {
      var frame = documentRef.textFrames[index];
      if (String(frame.name || "") === name && layerPath(frame) === "テキスト") {
        return frame;
      }
    }
    throw new Error("missing frame " + name);
  }
  function record(frame) {
    var matrix = frame.matrix;
    return [
      String(frame.name || ""),
      Number(frame.position[0]),
      Number(frame.position[1]),
      Number(frame.width),
      Number(frame.height),
      Number(frame.textRange.characterAttributes.size),
      Number(frame.textRange.characterAttributes.leading),
      Number(matrix.mValueA),
      Number(matrix.mValueB),
      Number(matrix.mValueC),
      Number(matrix.mValueD),
      Number(matrix.mValueTX),
      Number(matrix.mValueTY)
    ].join("|");
  }
  var values = [];
  var previousInteractionLevel = app.userInteractionLevel;
  app.userInteractionLevel = UserInteractionLevel.DONTDISPLAYALERTS;
  for (var fileIndex = 0; fileIndex < invocationArguments.length; fileIndex++) {
    var documentRef = null;
    try {
      documentRef = app.open(new File(String(invocationArguments[fileIndex])));
      values.push("file=" + String(invocationArguments[fileIndex]));
      if (fileIndex === 0) {
        values.push(record(frameByName(documentRef, "life_information_full")));
      } else {
        values.push(record(frameByName(documentRef, "life_information_bullets_fixed")));
        values.push(record(frameByName(documentRef, "life_information_name")));
        values.push(record(frameByName(documentRef, "life_information_distance")));
      }
      documentRef.close(SaveOptions.DONOTSAVECHANGES);
      documentRef = null;
    } finally {
      if (documentRef) {
        try { documentRef.close(SaveOptions.DONOTSAVECHANGES); } catch (_) {}
      }
    }
  }
  try { app.userInteractionLevel = previousInteractionLevel; } catch (_) {}
  return values.join(String.fromCharCode(10));
}(arguments));
