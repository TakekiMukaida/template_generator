/*
 * Gate3専用のportrait/landscape vector plan AIをwork evidenceへ新規生成する。
 */
(function (invocationArguments) {
  function makePlan(outputFile, width, height, orientation) {
    if (outputFile.exists) throw new Error("Refusing to overwrite " + outputFile.fsName);
    var documentRef = app.documents.add(
      DocumentColorSpace.CMYK,
      width,
      height
    );
    try {
      var layer = documentRef.layers[0];
      layer.name = "PLAN_TEST_" + orientation;
      var margin = Math.min(width, height) * 0.1;
      var outer = layer.pathItems.rectangle(
        height - margin,
        margin,
        width - margin * 2,
        height - margin * 2
      );
      outer.filled = false;
      outer.stroked = true;
      outer.strokeWidth = 1;
      var centerX = width / 2;
      var centerY = height / 2;
      var vertical = layer.pathItems.add();
      vertical.setEntirePath([
        [centerX, margin],
        [centerX, height - margin]
      ]);
      vertical.filled = false;
      vertical.stroked = true;
      vertical.strokeWidth = 0.5;
      var horizontal = layer.pathItems.add();
      horizontal.setEntirePath([
        [margin, centerY],
        [width - margin, centerY]
      ]);
      horizontal.filled = false;
      horizontal.stroked = true;
      horizontal.strokeWidth = 0.5;
      var options = new IllustratorSaveOptions();
      options.pdfCompatible = true;
      options.compressed = true;
      documentRef.saveAs(outputFile, options);
    } finally {
      documentRef.close(SaveOptions.DONOTSAVECHANGES);
    }
  }
  if (!invocationArguments || invocationArguments.length < 2) {
    throw new Error("portrait and landscape output paths are required");
  }
  var previousLevel = app.userInteractionLevel;
  try {
    app.userInteractionLevel = UserInteractionLevel.DONTDISPLAYALERTS;
    if (String(invocationArguments[0])) {
      makePlan(new File(String(invocationArguments[0])), 595, 842, "portrait");
    }
    if (String(invocationArguments[1])) {
      makePlan(new File(String(invocationArguments[1])), 842, 595, "landscape");
    }
    return "gate3 plan assets created";
  } finally {
    app.userInteractionLevel = previousLevel;
  }
}(arguments));
