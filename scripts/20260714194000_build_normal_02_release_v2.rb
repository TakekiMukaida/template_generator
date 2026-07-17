#!/usr/bin/env ruby
# frozen_string_literal: true

require "fileutils"
require "json"
require "open3"
require "pathname"

ROOT = Pathname.new(__dir__).parent.freeze
SOURCE = ROOT.join("output/normal_02_current_contract_v3").freeze
DESTINATION = ROOT.join("output/normal_02_release_v2").freeze

COPY_FILES = %w[
  base_templete.ai
  export_bounds_wrapper.jsx
  export_metadata_wrapper.jsx
  export_text_bounds.config.json
  export_text_frame_metadata.config.json
  source_original.ai
  source_original_without_debug.png
  template_manifest.json
  text_layout_policy.config.json
].freeze

def run_illustrator_script(path)
  apple_script = <<~APPLESCRIPT.strip
    with timeout of 600 seconds
      tell application id "com.adobe.illustrator" to do javascript (POSIX file "#{path}")
    end timeout
  APPLESCRIPT
  stdout, stderr, status = Open3.capture3("osascript", "-e", apple_script)
  return if status.success?

  warn stdout unless stdout.empty?
  warn stderr unless stderr.empty?
  raise "Illustrator処理に失敗しました: #{path}"
end

def copy_release_inputs
  FileUtils.rm_rf(DESTINATION)
  FileUtils.mkdir_p(DESTINATION)
  COPY_FILES.each do |name|
    source_path = SOURCE.join(name)
    raise "入力が見つかりません: #{source_path}" unless source_path.exist?

    FileUtils.cp(source_path, DESTINATION.join(name))
  end
end

def write_illustrator_bridges
  File.write(
    DESTINATION.join("apply_runtime_safe_guides.jsx"),
    APPLY_RUNTIME_SAFE_GUIDES_JSX
  )
  File.write(
    DESTINATION.join("export_preview_without_debug.jsx"),
    EXPORT_PREVIEW_WITHOUT_DEBUG_JSX
  )
end

def write_runtime_bounds
  path = DESTINATION.join("base_text_bounds.json")
  visual_source_path = DESTINATION.join("visual_source_text_bounds.json")
  FileUtils.cp(path, visual_source_path)
end

APPLY_RUNTIME_SAFE_GUIDES_JSX = <<~'JSX'
  /* Rubyビルダーから生成されるIllustrator実行ブリッジ。 */
  (function () {
    var folder = new File($.fileName).parent;
    var aiFile = new File(folder.fsName + "/base_templete.ai");
    var logFile = new File(folder.fsName + "/apply_runtime_safe_guides.log");
    var doc = null;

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

    function validateOriginalSourceFrames() {
      var roomType = findTextFrame("room_type");
      var roomSize = findTextFrame("room_size");
      if (!roomType) fail("元TextFrameが見つかりません: room_type");
      if (!roomSize) fail("元TextFrameが見つかりません: room_size");
      if (String(roomType.contents) !== "3LDK") {
        fail("room_typeの元文字が変化しています: " + roomType.contents);
      }
      if (String(roomSize.contents) !== "77.51\u33A1") {
        fail("room_sizeの元文字が変化しています: " + roomSize.contents);
      }
      log("source shell preserved room_type=3LDK room_size=77.51㎡");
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

    function normalizedContents(frame) {
      return String(frame.contents).replace(/\r/g, "\n");
    }

    function outlineProtectedPlanLabels() {
      var protectedContents = {
        "BOILER": false,
        "MB\nPS": false,
        "SHOES\nCLO.": false,
        "ENT.": false,
        "FLOOR PLAN": false
      };
      for (var index = doc.textFrames.length - 1; index >= 0; index--) {
        var frame = doc.textFrames[index];
        var contents = normalizedContents(frame);
        if (!protectedContents.hasOwnProperty(contents)) continue;
        frame.createOutline();
        protectedContents[contents] = true;
        log("outlined=" + contents.replace(/\n/g, "/"));
      }
      for (var key in protectedContents) {
        if (protectedContents.hasOwnProperty(key) && !protectedContents[key]) {
          fail("保護対象テキストが見つかりません: " + key);
        }
      }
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

      validateOriginalSourceFrames();
      outlineProtectedPlanLabels();
      replaceBound(boundsLayer, "property_type", 155, -62, 320, -91);
      replaceBound(boundsLayer, "completion_date", 149, -36, 258, -62);
      replaceBound(boundsLayer, "is_it_done", 258, -38, 320, -62);
      replaceBound(boundsLayer, "room_type", 528, -431, 582, -452);
      replaceBound(boundsLayer, "room_size", 582, -433, 647, -451);
      replaceBound(boundsLayer, "room_name", 200, -353, 495, -390);
      replaceBound(boundsLayer, "point1", 219.486, -395, 330, -410);
      replaceBound(boundsLayer, "point2", 353.96, -395, 434, -410);
      replaceBound(boundsLayer, "point3", 435, -395, 494, -410);
      replaceBound(boundsLayer, "railway", 41.815, -455, 99.2, -468);
      replaceBound(boundsLayer, "line", 99.9, -455, 130, -468);

      doc.save();
      log("OK: runtime-safe guides applied");
      doc.close(SaveOptions.DONOTSAVECHANGES);
      doc = null;
    } catch (error) {
      log("ERROR: " + error);
      if (doc) {
        try { doc.close(SaveOptions.DONOTSAVECHANGES); } catch (_) {}
      }
      throw error;
    }
  })();
JSX

EXPORT_PREVIEW_WITHOUT_DEBUG_JSX = <<~'JSX'
  /* Rubyビルダーから生成されるIllustrator実行ブリッジ。 */
  (function () {
    var folder = new File($.fileName).parent;
    var input = new File(folder.fsName + "/base_templete.ai");
    var output = new File(folder.fsName + "/preview_without_debug.png");
    var doc = null;
    try {
      app.userInteractionLevel = UserInteractionLevel.DONTDISPLAYALERTS;
      doc = app.open(input);
      for (var index = 0; index < doc.layers.length; index++) {
        if (doc.layers[index].name === "__text_bounds_debug__" ||
            doc.layers[index].name === "__plan_bounds_debug__") {
          doc.layers[index].visible = false;
        }
      }
      var options = new ExportOptionsPNG24();
      options.antiAliasing = true;
      options.artBoardClipping = true;
      options.horizontalScale = 200;
      options.verticalScale = 200;
      options.transparency = false;
      doc.exportFile(output, ExportType.PNG24, options);
      doc.close(SaveOptions.DONOTSAVECHANGES);
      doc = null;
    } catch (error) {
      if (doc) {
        try { doc.close(SaveOptions.DONOTSAVECHANGES); } catch (_) {}
      }
      throw error;
    }
  })();
JSX

copy_release_inputs
write_illustrator_bridges
run_illustrator_script(DESTINATION.join("apply_runtime_safe_guides.jsx"))
run_illustrator_script(DESTINATION.join("export_bounds_wrapper.jsx"))
write_runtime_bounds
run_illustrator_script(DESTINATION.join("export_metadata_wrapper.jsx"))
run_illustrator_script(DESTINATION.join("export_preview_without_debug.jsx"))
puts "生成完了: #{DESTINATION}"
