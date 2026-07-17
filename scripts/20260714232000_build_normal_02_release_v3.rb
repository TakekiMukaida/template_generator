#!/usr/bin/env ruby
# frozen_string_literal: true

require "digest"
require "fileutils"
require "json"
require "open3"
require "pathname"

ROOT = Pathname.new(__dir__).parent.freeze
V2_BUILDER = ROOT.join("scripts/20260714194000_build_normal_02_release_v2.rb").freeze
SOURCE = ROOT.join("output/normal_02_release_v2").freeze
DESTINATION = ROOT.join("output/normal_02_release_v3").freeze

def run_command(*command)
  stdout, stderr, status = Open3.capture3(*command)
  return stdout if status.success?

  warn stdout unless stdout.empty?
  warn stderr unless stderr.empty?
  raise "コマンドに失敗しました: #{command.join(' ')}"
end

def dominant_title_color(path)
  histogram = run_command(
    "magick", path.to_s,
    "-crop", "900x340+650+0", "+repage",
    "-format", "%c", "histogram:info:"
  )
  candidates = histogram.each_line.filter_map do |line|
    match = line.match(/\A\s*(\d+): \((\d+),(\d+),(\d+)\)/)
    next unless match

    count, red, green, blue = match.captures.map(&:to_i)
    next unless blue - red >= 80 && blue - green >= 35
    next unless red.between?(80, 140) && green.between?(130, 190) && blue.between?(190, 240)

    [count, format("#%02X%02X%02X", red, green, blue)]
  end
  count, color = candidates.max_by(&:first)
  raise "property_versionの青い塗り色を特定できません" unless color

  { "color" => color, "count" => count }
end

def title_color_bounds(path)
  dominant_color = dominant_title_color(path)
  solid_fill_color = dominant_color.fetch("color")
  output = run_command(
    "magick", path.to_s,
    "-crop", "900x340+650+0", "+repage",
    "-alpha", "off",
    "-fill", "black", "+opaque", solid_fill_color,
    "-fill", "white", "-opaque", solid_fill_color,
    "-trim", "-format", "%X,%Y,%w,%h", "info:"
  )
  offset_x, offset_y, width, height = output.scan(/[+-]?\d+/).map(&:to_i)
  raise "property_versionの青い実ピクセルを検出できません" unless height&.positive?

  {
    "left" => 650 + offset_x,
    "top" => offset_y,
    "right" => 650 + offset_x + width,
    "bottom" => offset_y + height,
    "width" => width,
    "height" => height,
    "solidFillColor" => solid_fill_color,
    "solidPixelCount" => dominant_color.fetch("count")
  }
end

def pixel_bounds_to_illustrator(bounds)
  [
    bounds.fetch("left") / 2.0,
    -bounds.fetch("top") / 2.0,
    bounds.fetch("right") / 2.0,
    -bounds.fetch("bottom") / 2.0
  ]
end

def write_property_version_ink_audit
  source_bounds = title_color_bounds(
    DESTINATION.join("source_original_without_debug.png")
  )
  measured_bounds = title_color_bounds(
    DESTINATION.join("preview_without_debug.png")
  )
  document = {
    "postScriptName" => nil,
    "renderingMode" => "STATIC_SOURCE_OUTLINE",
    "rasterDpi" => 144,
    "solidFillColor" => {
      "source" => source_bounds.fetch("solidFillColor"),
      "measured" => measured_bounds.fetch("solidFillColor")
    },
    "sourcePixelBounds" => source_bounds,
    "measuredPixelBounds" => measured_bounds,
    "targetGeometricBounds" => pixel_bounds_to_illustrator(source_bounds),
    "measuredGeometricBounds" => pixel_bounds_to_illustrator(measured_bounds)
  }
  File.write(
    DESTINATION.join("property_version_ink_bounds.json"),
    JSON.pretty_generate(document)
  )
end

def run_illustrator_script(path)
  apple_script = <<~APPLESCRIPT.strip
    with timeout of 600 seconds
      tell application id "com.adobe.illustrator" to do javascript (POSIX file "#{path}")
    end timeout
  APPLESCRIPT
  attempts = 0
  begin
    attempts += 1
    run_command("osascript", "-e", apple_script)
  rescue RuntimeError
    raise if attempts >= 2

    # 連続実行後にIllustratorのAppleScript辞書が応答しない場合だけ再起動する。
    system(
      "pkill", "-TERM", "-f",
      "/Adobe Illustrator.app/Contents/MacOS/Adobe Illustrator"
    )
    sleep 2
    run_command(
      "open",
      "/Applications/Adobe Illustrator 2026/Adobe Illustrator.app"
    )
    sleep 5
    retry
  end
end

def prepare_release
  run_command("ruby", V2_BUILDER.to_s)
  FileUtils.rm_rf(DESTINATION)
  FileUtils.cp_r(SOURCE, DESTINATION)
  FileUtils.rm_rf(DESTINATION.join("qa"))
  FileUtils.rm_f(DESTINATION.join("SHA256SUMS.txt"))
end

def update_layout_policy
  path = DESTINATION.join("text_layout_policy.config.json")
  document = JSON.parse(File.read(path))
  items = document.fetch("items")
  items["property_version"] = {
    "staticOutline" => true,
    "injectText" => false,
    "expectedText" => "Renovation"
  }
  items["property_type"] = {
    "horizontalAlign" => "LEFT",
    "verticalAlign" => "TOP",
    "maxLines" => 1,
    "allowWrap" => false,
    "minSize" => 16.216,
    "fitToLogicalBounds" => true
  }
  items["completion_date"] = {
    "horizontalAlign" => "LEFT",
    "verticalAlign" => "TOP",
    "maxLines" => 1,
    "allowWrap" => false,
    "minSize" => 12.4,
    "fitToLogicalBounds" => true
  }
  items["is_it_done"] = {
    "horizontalAlign" => "LEFT",
    "verticalAlign" => "TOP",
    "maxLines" => 1,
    "allowWrap" => false,
    "minSize" => 12.4,
    "fitToLogicalBounds" => true
  }
  items["room_type"] = {
    "horizontalAlign" => "LEFT",
    "verticalAlign" => "TOP",
    "maxLines" => 1,
    "allowWrap" => false,
    "minSize" => 12.4,
    "fitToLogicalBounds" => true
  }
  items["room_size"] = {
    "horizontalAlign" => "LEFT",
    "verticalAlign" => "TOP",
    "maxLines" => 1,
    "allowWrap" => false,
    "minSize" => 9.539,
    "fitToLogicalBounds" => true
  }
  items["walking_time"] = {
    "horizontalAlign" => "LEFT",
    "verticalAlign" => "TOP",
    "maxLines" => 1,
    "allowWrap" => false,
    "minSize" => 23.847,
    "fitToLogicalBounds" => true,
    "reuseSourceFrame" => true,
    "multiCharacterTracking" => 0,
    "linkedSuffix" => {
      "name" => "walking_time_suffix_static",
      "overlapPt" => 3.648,
      "rightBoundaryPt" => 140.0
    }
  }
  items["railway"] = {
    "horizontalAlign" => "RIGHT",
    "verticalAlign" => "TOP",
    "maxLines" => 1,
    "allowWrap" => false,
    "minSize" => 7,
    "fitToLogicalBounds" => true
  }
  items["line"] = {
    "horizontalAlign" => "LEFT",
    "verticalAlign" => "TOP",
    "maxLines" => 1,
    "allowWrap" => false,
    "minSize" => 7,
    "fitToLogicalBounds" => true
  }
  %w[life_information_name life_information_distance].each do |name|
    items[name]["verticalAlign"] = "TOP"
    items[name]["maxLines"] = 4
    items[name]["maxInputLines"] = 4
    items[name]["minSize"] = 6.677
    items[name]["ignoreLayoutDirectives"] = true
  end
  items["life_information_name"]["horizontalAlign"] = "LEFT"
  items["life_information_distance"]["horizontalAlign"] = "RIGHT"
  items["life_information_name"]["fitToLogicalBounds"] = true
  items["life_information_distance"]["fitToLogicalBounds"] = true
  items["price"]["verticalAlign"] = "TOP"
  items["price"]["fitToLogicalBounds"] = true
  items["station_name"]["verticalAlign"] = "TOP"
  items["station_name"]["fitToLogicalBounds"] = true
  items["station_name"]["preserveFontSizeWithHorizontalScale"] = true
  items["station_name"]["minimumHorizontalScale"] = 85
  items["detail"] = {
    "textType" => "AREATEXT",
    "horizontalAlign" => "LEFT",
    "verticalAlign" => "TOP",
    "maxLines" => 18,
    "allowWrap" => true,
    "minSize" => 6.5,
    "preserveFontSizeWithHorizontalScale" => true,
    "minimumHorizontalScale" => 95
  }
  items["point1"] = {
    "horizontalAlign" => "LEFT",
    "verticalAlign" => "TOP",
    "maxLines" => 1,
    "allowWrap" => false,
    "minSize" => 7.2,
    "fitToLogicalBounds" => true
  }
  items["point2"] = {
    "horizontalAlign" => "CENTER",
    "verticalAlign" => "TOP",
    "maxLines" => 1,
    "allowWrap" => false,
    "minSize" => 7.2,
    "fitToLogicalBounds" => true,
    "preserveFontSizeWithHorizontalScale" => true,
    "minimumHorizontalScale" => 80
  }
  items["point3"] = {
    "horizontalAlign" => "LEFT",
    "verticalAlign" => "TOP",
    "maxLines" => 1,
    "allowWrap" => false,
    "minSize" => 7.2,
    "fitToLogicalBounds" => true
  }
  items["room_name"] = {
    "horizontalAlign" => "LEFT",
    "verticalAlign" => "TOP",
    "maxLines" => 1,
    "allowWrap" => true,
    "minSize" => 20,
    "fitToLogicalBounds" => true,
    "preserveFontSizeWithHorizontalScale" => true,
    "minimumHorizontalScale" => 85
  }
  {
    "is_it_done" => "completion_date",
    "point3" => "point2",
    "line" => "railway"
  }.each do |name, composed_into|
    items[name] = {
      "injectText" => false,
      "virtualCompositePart" => true,
      "composedInto" => composed_into,
      "maxLines" => 1,
      "allowWrap" => false
    }
  end
  File.write(path, JSON.pretty_generate(document))
end

def write_display_rules
  document = {
    "schemaVersion" => 1,
    "description" => "normal_02の原本文字組みを18キー入力から再現する宣言的変換",
    "rules" => [
      {
        "operation" => "static_outline",
        "target" => "property_version",
        "value" => "Renovation"
      },
      {
        "operation" => "join_lines",
        "target" => "property_type",
        "separator" => ""
      },
      {
        "operation" => "join_lines",
        "target" => "room_name",
        "separator" => " "
      },
      {
        "operation" => "ensure_prefix",
        "target" => "detail",
        "value" => "【物件概要】"
      },
      {
        "operation" => "compact_bullet_spacing",
        "target" => "detail"
      },
      {
        "operation" => "compose_with_limit",
        "target" => "completion_date",
        "sources" => %w[completion_date is_it_done],
        "separator" => "",
        "maxCharacters" => 100,
        "clear" => ["is_it_done"]
      },
      {
        "operation" => "compose_with_limit",
        "target" => "point2",
        "sources" => %w[point2 point3],
        "separator" => "・",
        "maxCharacters" => 100,
        "clear" => ["point3"]
      },
      {
        "operation" => "compose_with_limit",
        "target" => "railway",
        "sources" => %w[railway line],
        "separator" => "",
        "maxCharacters" => 100,
        "clear" => ["line"]
      },
      {
        "operation" => "extract_numeric",
        "target" => "walking_time"
      },
      {
        "operation" => "strip_area_unit",
        "target" => "room_size"
      }
    ],
    "runRules" => []
  }
  File.write(
    DESTINATION.join("display_text_rules.config.json"),
    JSON.pretty_generate(document)
  )
end

def update_manifest
  path = DESTINATION.join("template_manifest.json")
  document = JSON.parse(File.read(path))
  document["templateId"] = "normal-02-release-v3"
  document["displayName"] = "通常物件 作成イメージ2（原本文字組み保全版）"
  document["status"] = "visual_qa_pending"
  document["source"]["baseTemplateSha256"] = Digest::SHA256.file(
    DESTINATION.join("base_templete.ai")
  ).hexdigest
  document["qa"] = {
    "textBoundsCount" => 18,
    "styleMatchedCount" => 17,
    "styleUnmatchedCount" => 0,
    "skippedCount" => 0,
    "sourceTextFrameNamesMatched" => "14/18 + virtual composite 3 + static outline 1",
    "photoParentGroupsMatched" => "4/4",
    "pdfCompatible" => true,
    "visualPreview" => "preview_without_debug.png",
    "fourLayerOverlay" => "qa/source-plus-three-pdfs-overlay-equal-25.png",
    "dynamicTextTopTolerancePt" => 0.2,
    "lifeInformationMaximumLines" => 4,
    "sourceFontSizeTolerancePt" => 0.01,
    "horizontalScaleLimitsPercent" => {
      "room_name" => 85,
      "station_name" => 85,
      "point2" => 80,
      "detail" => 95
    },
    "sourceReferenceSameContent" => {
      "status" => "pending",
      "input" => "fixtures/normal_02/source-reference/expected_display_text_map.json",
      "finalPdf" => "qa/source-reference/output/final_output.pdf",
      "overlay50" => "qa/source-reference/source-reference-overlay-50.png",
      "difference" => "qa/source-reference/source-reference-difference-enhanced.png",
      "typographyAudit" => "qa/source-reference/source-reference-typography-audit.json"
    },
    "evaluatedAt" => nil
  }
  document["displayTextRules"] = "display_text_rules.config.json"
  document["staticTextOutlines"] = {
    "property_version" => {
      "text" => "Renovation",
      "source" => "source_original.ai",
      "injection" => "display_text_rules.config.jsonで空文字化し、元アウトラインを保持"
    }
  }
  document["knownLimitations"] = {
    "propertyVersionOutline" => "Renovationは今回の座標・サイズ修正対象外。枠外のReform候補（メタデータ上はリフォームver、位置[520.783, 133.459]）を将来の再利用候補とし、現行は固定装飾アウトラインを維持する。",
    "runtimeCapability" => "display_text_rules.config.jsonの宣言的変換を入力生成時に適用する。point2とpoint3は元AIの別TextFrameを保持し、同一文字を再組版しない。",
    "fontSizePreservation" => "全動的文字の原本ポイント数を維持する。長い物件名・駅名は横倍率85〜100%、物件概要は95〜100%で調整し、下限未満が必要な入力は不合格とする。",
    "renovatedFacilities" => "AI内の専用レイヤー分離まで完了。equipment_icon_placements登録は未実施。"
  }
  File.write(path, JSON.pretty_generate(document))
end

def repair_exported_source_mapping
  path = DESTINATION.join("base_text_bounds.json")
  document = JSON.parse(File.read(path))
  entries = document.fetch("textBounds").to_h { |entry| [entry.fetch("name"), entry] }
  metadata = JSON.parse(
    File.read(DESTINATION.join("base_templete_text_frame_metadata.json"))
  ).fetch("textFrames").to_h { |frame| [frame.fetch("name", ""), frame] }
  %w[is_it_done point3 line property_version].each do |name|
    entries.fetch(name)["sourceTextFrame"] = nil
  end
  bounds_with_size = lambda do |bounds|
    bounds.merge(
      "width" => (bounds.fetch("right") - bounds.fetch("left")).round(3),
      "height" => (bounds.fetch("top") - bounds.fetch("bottom")).round(3)
    )
  end
  entries.each do |name, entry|
    source_text_frame = entry["sourceTextFrame"]
    next unless source_text_frame
    next if source_text_frame["name"] == name

    exact_frame = metadata.fetch(name)
    entry["sourceTextFrame"] = {
      "index" => exact_frame.fetch("index"),
      "name" => exact_frame.fetch("name"),
      "note" => exact_frame.fetch("note"),
      "layerPath" => exact_frame.fetch("layerPath"),
      "contents" => exact_frame.fetch("contents"),
      "position" => exact_frame.fetch("position"),
      "geometricBounds" => bounds_with_size.call(
        exact_frame.fetch("geometricBounds")
      ),
      "visibleBounds" => bounds_with_size.call(
        exact_frame.fetch("visibleBounds")
      ),
      "match" => {
        "method" => "exact_dynamic_name"
      }
    }
  end
  property_version = entries.fetch("property_version")
  property_version["sourceTextFrame"] = nil
  property_version["fontFamily"] = nil
  property_version["fontStyle"] = nil
  property_version["postScriptName"] = nil
  property_version["baseFontSize"] = nil
  property_version["staticOutline"] = {
    "text" => "Renovation",
    "layerPath" => "パーツ/property_version_static_outline",
    "geometricBounds" => [350.725, -13.89, 729.199, -134.628]
  }
  File.write(path, JSON.pretty_generate(document))
end

def write_illustrator_bridge
  File.write(
    DESTINATION.join("improve_source_typography.jsx"),
    IMPROVE_SOURCE_TYPOGRAPHY_JSX
  )
end

IMPROVE_SOURCE_TYPOGRAPHY_JSX = <<~'JSX'
  /* Rubyビルダーから生成されるIllustrator実行ブリッジ。 */
  (function () {
    var folder = new File($.fileName).parent;
    var aiFile = new File(folder.fsName + "/base_templete.ai");
    var sourceFile = new File(folder.fsName + "/source_original.ai");
    var logFile = new File(folder.fsName + "/improve_source_typography.log");
    var doc = null;
    var sourceDoc = null;

    function log(message) {
      logFile.encoding = "UTF-8";
      if (logFile.open("a")) {
        logFile.writeln(String(message));
        logFile.close();
      }
    }

    function fail(message) {
      throw new Error(message);
    }

    function findLayer(name) {
      for (var index = 0; index < doc.layers.length; index++) {
        if (doc.layers[index].name === name) return doc.layers[index];
      }
      return null;
    }

    function findTextFrame(name) {
      for (var index = 0; index < doc.textFrames.length; index++) {
        if (doc.textFrames[index].name === name) return doc.textFrames[index];
      }
      return null;
    }

    function findBound(layer, name) {
      for (var index = 0; index < layer.pathItems.length; index++) {
        if (layer.pathItems[index].name === name) return layer.pathItems[index];
      }
      return null;
    }

    function replaceBound(layer, name, left, top, right, bottom) {
      var oldBound = findBound(layer, name);
      if (!oldBound) fail("論理境界が見つかりません: " + name);
      var replacement = layer.pathItems.rectangle(top, left, right - left, top - bottom);
      replacement.name = name;
      replacement.note = oldBound.note;
      replacement.closed = true;
      replacement.guides = false;
      replacement.clipping = false;
      replacement.filled = oldBound.filled;
      replacement.stroked = oldBound.stroked;
      replacement.opacity = oldBound.opacity;
      if (oldBound.filled) replacement.fillColor = oldBound.fillColor;
      if (oldBound.stroked) {
        replacement.strokeColor = oldBound.strokeColor;
        replacement.strokeWidth = oldBound.strokeWidth;
      }
      oldBound.remove();
      log("bound " + name + "=" + replacement.geometricBounds.join(","));
    }

    function near(left, right, tolerance) {
      return Math.abs(left - right) <= tolerance;
    }

    function topLayerName(item) {
      var current = item;
      while (current && current.parent) {
        current = current.parent;
        if (current.typename === "Layer") return current.name;
      }
      return "";
    }

    function findOriginalPropertyVersionOutline(document) {
      var expected = [350.725, -13.89, 729.199, -134.628];
      for (var index = document.groupItems.length - 1; index >= 0; index--) {
        var group = document.groupItems[index];
        var bounds = group.geometricBounds;
        if (topLayerName(group) !== "パーツ") continue;
        if (near(bounds[0], expected[0], 1) &&
            near(bounds[1], expected[1], 1) &&
            near(bounds[2], expected[2], 1) &&
            near(bounds[3], expected[3], 1)) return group;
      }
      return null;
    }

    function normalizedContents(frame) {
      return String(frame.contents).replace(/\r/g, "\n");
    }

    function findOriginalTextFrame(document, contents, targetPosition) {
      var targetContents = String(contents).replace(/\r/g, "\n");
      var bestFrame = null;
      var bestDistance = Number.MAX_VALUE;
      for (var index = 0; index < document.textFrames.length; index++) {
        var candidate = document.textFrames[index];
        if (normalizedContents(candidate) !== targetContents) continue;
        var candidatePosition = candidate.position;
        var deltaX = candidatePosition[0] - targetPosition[0];
        var deltaY = candidatePosition[1] - targetPosition[1];
        var distance = Math.sqrt(deltaX * deltaX + deltaY * deltaY);
        if (distance < bestDistance) {
          bestFrame = candidate;
          bestDistance = distance;
        }
      }
      return bestDistance <= 1 ? bestFrame : null;
    }

    function copyOriginalTextFrame(original, parent, name) {
      var originalPosition = original.position;
      sourceDoc.activate();
      sourceDoc.selection = null;
      original.selected = true;
      app.executeMenuCommand("copy");
      doc.activate();
      doc.selection = null;
      app.executeMenuCommand("paste");
      if (!doc.selection || doc.selection.length !== 1) {
        fail("元AIのTextFrameを貼り付けできません: " + name);
      }
      var copied = doc.selection[0];
      copied.move(parent, ElementPlacement.PLACEATEND);
      copied.position = [originalPosition[0], originalPosition[1]];
      copied.name = name;
      copied.note = "auto-flyer exact source text frame";
      doc.selection = null;
      log("copied source TextFrame " + name + "=" + copied.geometricBounds.join(","));
      return copied;
    }

    function replaceOriginalTextFrame(name, sourceContents) {
      var frame = findTextFrame(name);
      if (!frame) fail("復元対象TextFrameが見つかりません: " + name);
      var contents = sourceContents === undefined ? normalizedContents(frame) : sourceContents;
      var original = findOriginalTextFrame(sourceDoc, contents, frame.position);
      if (!original) fail("元AIのTextFrameが見つかりません: " + name);
      var parent = frame.parent;
      frame.remove();
      return copyOriginalTextFrame(original, parent, name);
    }

    function replaceCompositeTextFrame(primaryName, companionNames, sourceContents, destinationLayerName) {
      var primary = findTextFrame(primaryName);
      if (!primary) fail("複合TextFrameの主対象が見つかりません: " + primaryName);
      var original = findOriginalTextFrame(sourceDoc, sourceContents, primary.position);
      if (!original) fail("元AIの複合TextFrameが見つかりません: " + primaryName);
      var parent = destinationLayerName ? ensureLayer(destinationLayerName) : primary.parent;
      primary.remove();
      for (var index = 0; index < companionNames.length; index++) {
        var companion = findTextFrame(companionNames[index]);
        if (companion) companion.remove();
      }
      var copied = copyOriginalTextFrame(original, parent, primaryName);
      if (destinationLayerName) copied.zOrder(ZOrderMethod.BRINGTOFRONT);
      return copied;
    }

    function ensureLayer(name) {
      var layer = findLayer(name);
      if (layer) return layer;
      layer = doc.layers.add();
      layer.name = name;
      return layer;
    }

    function replaceWalkingTimeFrames() {
      var frame = findTextFrame("walking_time");
      if (!frame) fail("復元対象TextFrameが見つかりません: walking_time");
      var numberFrame = findOriginalTextFrame(sourceDoc, "8", frame.position);
      var suffixFrame = findOriginalTextFrame(sourceDoc, " 分", [114.539, -481.667]);
      if (!numberFrame || !suffixFrame) fail("元AIの徒歩分数TextFrameが見つかりません");
      var parent = frame.parent;
      frame.remove();
      copyOriginalTextFrame(numberFrame, parent, "walking_time");
      copyOriginalTextFrame(
        suffixFrame,
        ensureLayer("背景_walking_time_suffix"),
        "walking_time_suffix_static"
      );
    }

    function restoreRoomSizeUnit() {
      var expected = [612.196, -437.704, 619.919, -445.712];
      var original = null;
      for (var sourceIndex = 0; sourceIndex < sourceDoc.compoundPathItems.length; sourceIndex++) {
        var sourceItem = sourceDoc.compoundPathItems[sourceIndex];
        var sourceBounds = sourceItem.geometricBounds;
        if (near(sourceBounds[0], expected[0], 0.2) &&
            near(sourceBounds[1], expected[1], 0.2) &&
            near(sourceBounds[2], expected[2], 0.2) &&
            near(sourceBounds[3], expected[3], 0.2)) {
          original = sourceItem;
          break;
        }
      }
      if (!original) fail("元AIの専有面積単位アウトラインが見つかりません");
      for (var targetIndex = doc.compoundPathItems.length - 1; targetIndex >= 0; targetIndex--) {
        var targetItem = doc.compoundPathItems[targetIndex];
        var targetBounds = targetItem.geometricBounds;
        if (near(targetBounds[0], expected[0], 0.2) &&
            near(targetBounds[1], expected[1], 0.2) &&
            near(targetBounds[2], expected[2], 0.2) &&
            near(targetBounds[3], expected[3], 0.2)) {
          targetItem.remove();
        }
      }
      var originalPosition = original.position;
      sourceDoc.activate();
      sourceDoc.selection = null;
      original.selected = true;
      app.executeMenuCommand("copy");
      doc.activate();
      doc.selection = null;
      app.executeMenuCommand("paste");
      if (!doc.selection || doc.selection.length !== 1) {
        fail("専有面積単位アウトラインを貼り付けできません");
      }
      var copied = doc.selection[0];
      copied.move(findLayer("テキスト"), ElementPlacement.PLACEATEND);
      copied.position = [originalPosition[0], originalPosition[1]];
      copied.name = "room_size_unit_static";
      copied.note = "auto-flyer exact source outline";
      doc.selection = null;
      log("restored room_size unit=" + copied.geometricBounds.join(","));
    }

    function restorePropertyVersionOutline() {
      var targetLayer = findLayer("パーツ");
      if (!targetLayer) fail("パーツレイヤーが見つかりません");
      var dynamicFrame = findTextFrame("property_version");
      if (dynamicFrame) dynamicFrame.remove();
      var outline = findOriginalPropertyVersionOutline(sourceDoc);
      if (!outline) fail("元AIのRenovationアウトラインが見つかりません");
      for (var index = doc.groupItems.length - 1; index >= 0; index--) {
        var existing = doc.groupItems[index];
        var existingBounds = existing.geometricBounds;
        if (topLayerName(existing) !== "パーツ") continue;
        if (near(existingBounds[0], 350.725, 1) &&
            near(existingBounds[1], -13.89, 1) &&
            near(existingBounds[2], 729.199, 1) &&
            near(existingBounds[3], -134.628, 1)) existing.remove();
      }
      var copied = outline.duplicate(targetLayer, ElementPlacement.PLACEATEND);
      copied.name = "property_version_static_outline";
      copied.note = "auto-flyer static source outline: Renovation";
      log("property_version static outline=" + copied.geometricBounds.join(","));
    }

    try {
      if (logFile.exists) logFile.remove();
      if (!aiFile.exists) fail("AIファイルが見つかりません: " + aiFile.fsName);
      app.userInteractionLevel = UserInteractionLevel.DONTDISPLAYALERTS;
      doc = app.open(aiFile);
      var boundsLayer = findLayer("__text_bounds_debug__");
      if (!boundsLayer) fail("論理境界レイヤーが見つかりません");
      boundsLayer.visible = true;
      boundsLayer.locked = false;

      if (!sourceFile.exists) fail("元AIが見つかりません: " + sourceFile.fsName);
      sourceDoc = app.open(sourceFile);
      replaceCompositeTextFrame(
        "completion_date",
        ["is_it_done"],
        "令和7年10月下旬完了予定"
      );
      replaceCompositeTextFrame(
        "point2",
        ["point3"],
        "オートロック・宅配ボックス付き",
        "テキスト"
      );
      replaceOriginalTextFrame("room_size", "77.51");
      replaceCompositeTextFrame(
        "railway",
        ["line"],
        "札幌市営地下鉄南北線"
      );
      replaceWalkingTimeFrames();
      restoreRoomSizeUnit();
      restorePropertyVersionOutline();
      sourceDoc.close(SaveOptions.DONOTSAVECHANGES);
      sourceDoc = null;
      doc.activate();
      replaceBound(boundsLayer, "property_version", 350.2, -13.4, 729.7, -135.2);
      replaceBound(boundsLayer, "property_type", 155.434, -63.026, 320, -86.231);
      replaceBound(boundsLayer, "completion_date", 149.754, -38.579, 320, -61.647);
      replaceBound(boundsLayer, "is_it_done", 249.77, -38.579, 320, -56.324);
      replaceBound(boundsLayer, "room_type", 528.971, -432.176, 582, -450.747);
      replaceBound(boundsLayer, "room_size", 582.088, -434.876, 647, -445.865);
      replaceBound(boundsLayer, "room_name", 200.08, -357.523, 510, -394.301);
      replaceBound(boundsLayer, "point1", 219.486, -393.105, 344, -406.756);
      replaceBound(boundsLayer, "point2", 330, -393.104, 493, -406.755);
      replaceBound(boundsLayer, "point3", 407.848, -393.104, 493, -406.755);
      replaceBound(boundsLayer, "railway", 41.815, -459.736, 140, -471.339);
      replaceBound(boundsLayer, "line", 99.9, -459.736, 140, -471.339);
      replaceBound(boundsLayer, "walking_time", 104.38, -469.255, 140, -503.547);
      replaceBound(boundsLayer, "station_name", 41.815, -474.111, 103.5, -499);
      replaceBound(boundsLayer, "life_information_distance", 228, -459.539, 289.607, -499);
      replaceBound(boundsLayer, "detail", 672.914, -332.672, 819.617, -499.511);

      doc.save();
      log("OK: source typography improved");
      doc.close(SaveOptions.DONOTSAVECHANGES);
      doc = null;
    } catch (error) {
      log("ERROR: " + error);
      if (sourceDoc) {
        try { sourceDoc.close(SaveOptions.DONOTSAVECHANGES); } catch (_) {}
      }
      if (doc) {
        try { doc.close(SaveOptions.DONOTSAVECHANGES); } catch (_) {}
      }
      throw error;
    }
  })();
JSX

prepare_release
update_layout_policy
write_display_rules
write_illustrator_bridge
run_illustrator_script(DESTINATION.join("improve_source_typography.jsx"))
run_illustrator_script(DESTINATION.join("export_bounds_wrapper.jsx"))
run_illustrator_script(DESTINATION.join("export_metadata_wrapper.jsx"))
repair_exported_source_mapping
FileUtils.cp(
  DESTINATION.join("base_text_bounds.json"),
  DESTINATION.join("visual_source_text_bounds.json")
)
run_illustrator_script(DESTINATION.join("export_preview_without_debug.jsx"))
write_property_version_ink_audit
update_manifest
puts "生成完了: #{DESTINATION}"
