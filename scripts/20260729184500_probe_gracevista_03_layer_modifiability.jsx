#target illustrator

(function (invocationArguments) {
  if (invocationArguments.length < 2) {
    throw new Error("usage: probe.jsx INPUT_AI OUTPUT_JSON");
  }

  var inputFile = new File(invocationArguments[0]);
  var outputFile = new File(invocationArguments[1]);
  var doc = null;

  function attempt(label, fn) {
    try {
      var value = fn();
      return {label: label, ok: true, value: value === undefined ? null : String(value)};
    } catch (error) {
      return {
        label: label,
        ok: false,
        message: String(error),
        line: error.line || null,
        number: error.number || null
      };
    }
  }

  function readProperty(object, name) {
    try {
      return {ok: true, value: object[name]};
    } catch (error) {
      return {ok: false, message: String(error), number: error.number || null};
    }
  }

  function layerSummary(layer) {
    var names = [
      "name",
      "locked",
      "visible",
      "printable",
      "template",
      "dimPlacedImages",
      "isIsolated",
      "zOrderPosition",
      "typename"
    ];
    var summary = {};
    for (var i = 0; i < names.length; i++) {
      summary[names[i]] = readProperty(layer, names[i]);
    }
    summary.pathItemsLength = layer.pathItems.length;
    summary.textFramesLength = layer.textFrames.length;
    summary.groupItemsLength = layer.groupItems.length;
    summary.layersLength = layer.layers.length;
    return summary;
  }

  function findLayerByName(container, name) {
    for (var i = 0; i < container.layers.length; i++) {
      var layer = container.layers[i];
      if (layer.name === name) return layer;
      var nested = findLayerByName(layer, name);
      if (nested) return nested;
    }
    return null;
  }

  function ancestorSummaries(layer) {
    var values = [];
    var current = layer;
    while (current && current.typename === "Layer") {
      values.push(layerSummary(current));
      current = current.parent;
    }
    return values;
  }

  try {
    doc = app.open(inputFile);
    var target = findLayerByName(doc, "テキスト");
    if (!target) throw new Error("テキスト layer not found");
    var detail = null;
    for (var i = 0; i < doc.textFrames.length; i++) {
      if (doc.textFrames[i].name === "detail") {
        detail = doc.textFrames[i];
        break;
      }
    }
    if (!detail) throw new Error("detail frame not found");

    var results = [];
    results.push(attempt("target.pathItems.rectangle", function () {
      var item = target.pathItems.rectangle(-448, 115, 425, 52);
      item.remove();
      return "created-and-removed";
    }));
    results.push(attempt("target.groupItems.add", function () {
      var item = target.groupItems.add();
      item.remove();
      return "created-and-removed";
    }));
    results.push(attempt("target.textFrames.pointText", function () {
      var item = target.textFrames.pointText([115, -448]);
      item.remove();
      return "created-and-removed";
    }));
    results.push(attempt("detail.duplicate", function () {
      var item = detail.duplicate();
      item.remove();
      return "duplicated-and-removed";
    }));
    results.push(attempt("new-layer.pathItems.rectangle", function () {
      var layer = doc.layers.add();
      layer.name = "__modifiability_probe__";
      var item = layer.pathItems.rectangle(-448, 115, 425, 52);
      item.remove();
      layer.remove();
      return "created-and-removed";
    }));

    var payload = {
      inputAi: inputFile.fsName,
      documentSavedAtOpen: doc.saved,
      activeLayer: layerSummary(doc.activeLayer),
      targetAncestors: ancestorSummaries(target),
      detail: {
        typename: detail.typename,
        kind: String(detail.kind),
        locked: detail.locked,
        hidden: detail.hidden,
        editable: detail.editable,
        parentTypename: detail.parent.typename,
        parentName: detail.parent.name
      },
      attempts: results
    };

    outputFile.encoding = "UTF-8";
    outputFile.open("w");
    outputFile.write(JSON.stringify(payload, null, 2));
    outputFile.close();
  } finally {
    if (doc) doc.close(SaveOptions.DONOTSAVECHANGES);
  }
}(arguments));
