/*
 * gracevista-4 candidateのruntime対象frame親階層とlock/visible状態を保存なしで記録する。
 */
(function (invocationArguments) {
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
    var entries = [];
    for (var key in value) {
      if (value.hasOwnProperty(key)) {
        entries.push(stringify(key) + ":" + stringify(value[key]));
      }
    }
    return "{" + entries.join(",") + "}";
  }
  function parentRecord(item) {
    var result = [];
    var current = item;
    while (current && current.typename !== "Document") {
      result.push({
        typename: String(current.typename || ""),
        name: String(current.name || ""),
        locked: Boolean(current.locked),
        hidden: Boolean(current.hidden),
        visible: current.typename === "Layer" ? Boolean(current.visible) : null
      });
      current = current.parent;
    }
    return result;
  }
  if (!invocationArguments || !invocationArguments.length) {
    throw new Error("AI path required");
  }
  var inputFile = new File(String(invocationArguments[0]));
  var documentRef = null;
  var previousLevel = app.userInteractionLevel;
  try {
    app.userInteractionLevel = UserInteractionLevel.DONTDISPLAYALERTS;
    documentRef = app.open(inputFile);
    var names = [
      "detail",
      "price",
      "life_information_name",
      "bus_ride_time_display"
    ];
    var frames = {};
    for (var nameIndex = 0; nameIndex < names.length; nameIndex++) {
      var name = names[nameIndex];
      var found = null;
      var count = 0;
      for (var index = 0; index < documentRef.textFrames.length; index++) {
        var frame = documentRef.textFrames[index];
        if (String(frame.name || "") === name) {
          found = frame;
          count++;
        }
      }
      frames[name] = {
        count: count,
        hierarchy: found ? parentRecord(found) : []
      };
    }
    var layers = [];
    for (var layerIndex = 0; layerIndex < documentRef.layers.length; layerIndex++) {
      var layer = documentRef.layers[layerIndex];
      layers.push({
        name: String(layer.name || ""),
        locked: Boolean(layer.locked),
        visible: Boolean(layer.visible),
        printable: Boolean(layer.printable),
        isTemplate: Boolean(layer.isTemplate)
      });
    }
    var areaPathProbe = {status: "not_run"};
    var pointTextProbe = {status: "not_run"};
    var groupProbe = {status: "not_run"};
    var groupedAreaPathProbe = {status: "not_run"};
    var detailFrame = null;
    var priceFrame = null;
    for (var detailIndex = 0; detailIndex < documentRef.textFrames.length; detailIndex++) {
      if (String(documentRef.textFrames[detailIndex].name || "") === "detail") {
        detailFrame = documentRef.textFrames[detailIndex];
      }
      if (String(documentRef.textFrames[detailIndex].name || "") === "price") {
        priceFrame = documentRef.textFrames[detailIndex];
      }
    }
    if (detailFrame) {
      var probePath = null;
      try {
        probePath = detailFrame.parent.pathItems.rectangle(-448, 310, 508, 50);
        areaPathProbe = {
          status: "pass",
          parentTypename: String(detailFrame.parent.typename || "")
        };
      } catch (probeError) {
        areaPathProbe = {
          status: "fail",
          message: String(probeError),
          line: probeError && probeError.line ? Number(probeError.line) : null
        };
      } finally {
        if (probePath) {
          try { probePath.remove(); } catch (_) {}
        }
      }
    }
    if (detailFrame) {
      var pointProbe = null;
      try {
        pointProbe = detailFrame.parent.textFrames.pointText([310, -448]);
        pointTextProbe = {status: "pass"};
      } catch (pointError) {
        pointTextProbe = {status: "fail", message: String(pointError)};
      } finally {
        if (pointProbe) {
          try { pointProbe.remove(); } catch (_) {}
        }
      }
      var createdGroup = null;
      try {
        createdGroup = detailFrame.parent.groupItems.add();
        groupProbe = {status: "pass"};
      } catch (groupError) {
        groupProbe = {status: "fail", message: String(groupError)};
      } finally {
        if (createdGroup) {
          try { createdGroup.remove(); } catch (_) {}
        }
      }
    }
    if (priceFrame && priceFrame.parent.typename === "GroupItem") {
      var groupedProbe = null;
      try {
        groupedProbe = priceFrame.parent.pathItems.rectangle(-448, 310, 508, 50);
        groupedAreaPathProbe = {status: "pass"};
      } catch (groupedError) {
        groupedAreaPathProbe = {status: "fail", message: String(groupedError)};
      } finally {
        if (groupedProbe) {
          try { groupedProbe.remove(); } catch (_) {}
        }
      }
    }
    var report = {
      inputAi: inputFile.fsName,
      frames: frames,
      topLayers: layers,
      areaPathProbe: areaPathProbe,
      pointTextProbe: pointTextProbe,
      groupProbe: groupProbe,
      groupedAreaPathProbe: groupedAreaPathProbe
    };
    documentRef.close(SaveOptions.DONOTSAVECHANGES);
    documentRef = null;
    return stringify(report);
  } finally {
    if (documentRef) {
      try { documentRef.close(SaveOptions.DONOTSAVECHANGES); } catch (_) {}
    }
    try { app.userInteractionLevel = previousLevel; } catch (_) {}
  }
}(arguments));
