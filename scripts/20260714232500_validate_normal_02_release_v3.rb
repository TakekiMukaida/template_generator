#!/usr/bin/env ruby
# frozen_string_literal: true

require "digest"
require "fileutils"
require "json"
require "open3"
require "pathname"
require_relative "../lib/normal_02_visual_contract"

ROOT = Pathname.new(__dir__).parent.freeze
RELEASE = ROOT.join("output/normal_02_release_v3").freeze
QA_CASES = RELEASE.join("qa/cases").freeze
FIXTURES = ROOT.join("fixtures/normal_02").freeze
SOURCE_CASES = FIXTURES.join("cases").freeze
RUNTIME_FIXTURE = FIXTURES.join("runtime").freeze
SOURCE_REFERENCE_FIXTURE = FIXTURES.join("source-reference").freeze
TEXT_ONLY_RUNTIME_FIXTURE = FIXTURES.join("text-only").freeze
SOURCE_REFERENCE_OUTPUT = RELEASE.join("qa/source-reference").freeze
CASE_NAMES = %w[recheck-v1-adream recheck-v1-hoya recheck-v1-chisan].freeze
ADDITIONAL_TEXT_ONLY_CASE_NAMES = %w[
  recheck-v1-eclair-komatsushima
  recheck-v1-takashina-heights
].freeze

def run_command(*command)
  stdout, stderr, status = Open3.capture3(*command)
  return stdout if status.success?

  warn stdout unless stdout.empty?
  warn stderr unless stderr.empty?
  raise "コマンドに失敗しました: #{command.join(' ')}"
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

    # 連続検証後にIllustratorが応答しない場合だけ再起動する。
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

def apply_display_rules(display_map, rules_path)
  transformed = display_map.transform_values(&:dup)
  rules = JSON.parse(File.read(rules_path)).fetch("rules")
  rules.each do |rule|
    target = rule.fetch("target")
    case rule.fetch("operation")
    when "constant"
      transformed[target] = rule.fetch("value")
    when "static_outline"
      transformed[target] = ""
    when "join_lines"
      transformed[target] = transformed.fetch(target, "")
        .split(/\r?\n/)
        .map(&:strip)
        .reject(&:empty?)
        .join(rule.fetch("separator", ""))
    when "ensure_prefix"
      value = transformed.fetch(target, "")
      prefix = rule.fetch("value")
      transformed[target] = value.start_with?(prefix) ? value : "#{prefix}#{value}"
    when "compact_bullet_spacing"
      transformed[target] = transformed.fetch(target, "").gsub(/\s*●\s*/, "●")
    when "extract_numeric"
      value = transformed.fetch(target, "")
      transformed[target] = value[/[0-9０-９]+(?:[.,．，][0-9０-９]+)?/] || value.strip
    when "strip_area_unit"
      transformed[target] = transformed.fetch(target, "")
        .sub(/\s*(?:㎡|m²|m2|m\^2)\s*\z/i, "")
    when "append_separator_if_companion"
      target_value = transformed.fetch(target, "").strip
      companion_value = transformed.fetch(rule.fetch("companion"), "").strip
      separator = rule.fetch("separator", "")
      transformed[target] = if target_value.empty? || companion_value.empty?
        target_value
      elsif target_value.end_with?(separator)
        target_value
      else
        "#{target_value}#{separator}"
      end
    when "compose_with_limit"
      values = rule.fetch("sources")
        .map { |source| transformed.fetch(source, "").strip }
        .reject(&:empty?)
      composed = values.join(rule.fetch("separator", ""))
      transformed[target] = if composed.length <= rule.fetch("maxCharacters")
        composed
      else
        values.first.to_s
      end
      rule.fetch("clear", []).each { |name| transformed[name] = "" }
    else
      raise "未対応の表示変換です: #{rule.fetch('operation')}"
    end
  end
  transformed
end

def digit_runs(text, style)
  runs = []
  start_index = nil
  characters = text.each_char.to_a
  characters.each_with_index do |character, index|
    is_digit = character.match?(/[0-9０-９]/)
    start_index = index if is_digit && start_index.nil?
    next if is_digit || start_index.nil?

    runs << {
      "start" => start_index,
      "end" => index,
      "style" => style,
      "label" => "template_declared_digit_style"
    }
    start_index = nil
  end
  if start_index
    runs << {
      "start" => start_index,
      "end" => characters.length,
      "style" => style,
      "label" => "template_declared_digit_style"
    }
  end
  runs
end

def apply_display_run_rules(display_map, display_runs_map, rules_path)
  transformed = display_runs_map.transform_values(&:dup)
  document = JSON.parse(File.read(rules_path))
  document.fetch("runRules", []).each do |rule|
    target = rule.fetch("target")
    case rule.fetch("operation")
    when "digit_runs"
      transformed[target] = transformed.fetch(target, []) + digit_runs(
        display_map.fetch(target, ""),
        rule.fetch("style")
      )
    else
      raise "未対応のrun変換です: #{rule.fetch('operation')}"
    end
  end
  transformed
end

def merge_display_payload(base_bounds_path, source_adjusted_path, rules_path)
  base = JSON.parse(File.read(base_bounds_path))
  source = JSON.parse(File.read(source_adjusted_path))
  base["displayTextMap"] = apply_display_rules(
    source.fetch("displayTextMap"),
    rules_path
  )
  %w[injectTextInput outputPurpose layoutDirectives].each do |key|
    base[key] = source[key] if source.key?(key)
  end
  base["displayRunsMap"] = apply_display_run_rules(
    base.fetch("displayTextMap"),
    source.fetch("displayRunsMap", {}),
    rules_path
  )
  base["summary"]["displayTextCount"] = base.fetch("displayTextMap").length
  base["summary"]["displayRunsTargetCount"] = base.fetch("displayRunsMap", {}).length
  base
end

def validate_log(path)
  log = File.read(path).tr("\r", "\n")
  successful_keys = log.scan(/^\[OK\] (?:injected |cleared empty text for )([^\s]+)/)
    .flatten
    .uniq
  missing_keys = Normal02VisualContract::REQUIRED_NAMES - successful_keys
  issues = []
  issues << "成功していないテキストがあります: #{missing_keys.join(', ')}" unless missing_keys.empty?
  issues << "テキストの収まり失敗があります" if log.include?("result=fail")
  issues << "画像4枚の置換に失敗しました" unless log.include?("matched=4 replaced=4")
  issues << "間取りの配置に失敗しました" unless log.include?("[PLAN][OK]")
  issues << "埋め込み失敗があります" unless log.include?("failed=0")
  issues << "ログにERRORがあります" if log.match?(/\[ERROR\]|ERROR:/)
  issues
end

def validate_source_reference_log(path)
  log = File.read(path).tr("\r", "\n")
  successful_keys = log.scan(/^\[OK\] (?:injected |cleared empty text for )([^\s]+)/)
    .flatten
    .uniq
  missing_keys = Normal02VisualContract::REQUIRED_NAMES - successful_keys
  issues = []
  issues << "成功していないテキストがあります: #{missing_keys.join(', ')}" unless missing_keys.empty?
  issues << "テキストの収まり失敗があります" if log.include?("result=fail")
  issues << "元ネタ同一情報ケースで画像置換が実行されています" unless log.include?("[IMG] no image replace rules configured")
  issues << "元ネタ同一情報ケースで間取り置換が有効です" unless log.include?("planReplace enabled: false")
  issues << "ログにERRORがあります" if log.match?(/\[ERROR\]|ERROR:/)
  issues
end

def validate_text_only_log(path)
  log = File.read(path).tr("\r", "\n")
  successful_keys = log.scan(/^\[OK\] (?:injected |cleared empty text for )([^\s]+)/)
    .flatten
    .uniq
  missing_keys = Normal02VisualContract::REQUIRED_NAMES - successful_keys
  issues = []
  issues << "成功していないテキストがあります: #{missing_keys.join(', ')}" unless missing_keys.empty?
  issues << "テキストの収まり失敗があります" if log.include?("result=fail")
  issues << "文字追試で画像置換が実行されています" unless log.include?("[IMG] no image replace rules configured")
  issues << "文字追試で間取り置換が有効です" unless log.include?("planReplace enabled: false")
  issues << "ログにERRORがあります" if log.match?(/\[ERROR\]|ERROR:/)
  issues
end

def validate_source_frame(path)
  document = JSON.parse(File.read(path))
  property_version = document.fetch("items").fetch("property_version")
  room_name = document.fetch("items").fetch("room_name")
  issues = []
  static_outline = property_version.dig("appliedStyle", "layoutPolicy", "staticOutline")
  issues << "property_versionの固定アウトライン宣言が保持されていません" unless static_outline == true
  room_name_source = room_name.dig("appliedStyle", "sourceFrameMatched", "layerPath")
  issues << "room_nameが元TextFrameを参照していません" unless room_name_source&.end_with?("/room_name")
  issues
end

def typography_metrics(path)
  items = JSON.parse(File.read(path)).fetch("items")
  Normal02VisualContract::SOURCE_FONT_SIZE_REFERENCE.each_with_object({}) do |(name, expected), metrics|
    item = items.fetch(name)
    metrics[name] = {
      "expectedFontSizePt" => expected,
      "actualFontSizePt" => item.fetch("fontSize"),
      "horizontalScalePercent" => item.fetch("horizontalScale", 100),
      "positionY" => item.dig("position", "y"),
      "sourcePositionY" => item.dig("appliedStyle", "sourceFrameMatched", "position", "y")
    }
  end
end

def prepare_case(name, runtime_fixture: RUNTIME_FIXTURE)
  source = SOURCE_CASES.join(name)
  destination = QA_CASES.join(name)
  raise "検証元ケースが見つかりません: #{source}" unless source.directory?

  FileUtils.cp_r(source, destination)
  FileUtils.cp(RUNTIME_FIXTURE.join("inject_content_to_final_output.jsx"), destination)
  FileUtils.cp(runtime_fixture.join("inject_content_to_final_output.config.json"), destination)
  FileUtils.rm_rf(destination.join("output"))
  FileUtils.rm_rf(destination.join("rendered"))
  FileUtils.mkdir_p(destination.join("output"))
  FileUtils.mkdir_p(destination.join("rendered"))
  FileUtils.cp(RELEASE.join("base_templete.ai"), destination.join("input/base_templete.ai"))
  FileUtils.cp(RELEASE.join("base_templete.ai"), destination.join("input/final_templete.ai"))

  payload = merge_display_payload(
    RELEASE.join("base_text_bounds.json"),
    source.join("input/adjusted_text_bounds.json"),
    RELEASE.join("display_text_rules.config.json")
  )
  File.write(
    destination.join("input/adjusted_text_bounds.json"),
    JSON.pretty_generate(payload)
  )
  destination
end

def prepare_source_reference
  destination = SOURCE_REFERENCE_OUTPUT
  FileUtils.rm_rf(destination)
  FileUtils.mkdir_p(destination.join("input"))
  FileUtils.mkdir_p(destination.join("output"))
  FileUtils.mkdir_p(destination.join("rendered"))
  FileUtils.cp(RUNTIME_FIXTURE.join("inject_content_to_final_output.jsx"), destination)
  FileUtils.cp(
    SOURCE_REFERENCE_FIXTURE.join("inject_content_to_final_output.config.json"),
    destination
  )
  FileUtils.cp(RELEASE.join("base_templete.ai"), destination.join("input/base_templete.ai"))
  FileUtils.cp(RELEASE.join("base_templete.ai"), destination.join("input/final_templete.ai"))

  payload = JSON.parse(File.read(RELEASE.join("base_text_bounds.json")))
  expected_display = JSON.parse(
    File.read(SOURCE_REFERENCE_FIXTURE.join("expected_display_text_map.json"))
  ).fetch("displayTextMap")
  payload["displayTextMap"] = expected_display
  payload["displayRunsMap"] = {}
  payload["summary"]["displayTextCount"] = expected_display.length
  payload["summary"]["displayRunsTargetCount"] = 0
  File.write(
    destination.join("input/adjusted_text_bounds.json"),
    JSON.pretty_generate(payload)
  )
  destination
end

def cleanup_transient_case_files(destination)
  FileUtils.rm_rf(destination.join("input"))
  FileUtils.rm_f(destination.join("inject_content_to_final_output.jsx"))
  FileUtils.rm_f(destination.join("inject_content_to_final_output.config.json"))
  FileUtils.rm_f(destination.join("output/final_output.ai"))
end

def create_visual_comparisons(rendered_paths)
  source = RELEASE.join("source_original_without_debug.png")
  qa = RELEASE.join("qa")
  all_images = [source, *rendered_paths]
  run_command(
    "magick", *all_images.map(&:to_s), "+append",
    qa.join("source-and-three-pdfs-side-by-side.png").to_s
  )
  run_command(
    "magick", *all_images.map(&:to_s), "-evaluate-sequence", "mean",
    qa.join("source-plus-three-pdfs-overlay-equal-25.png").to_s
  )
  rendered_paths.each_with_index do |path, index|
    run_command(
      "magick", source.to_s, path.to_s, "-evaluate-sequence", "mean",
      qa.join("source-pair-overlay-#{index + 1}.png").to_s
    )
  end

  audit = qa.join("visual-audit")
  FileUtils.rm_rf(audit)
  FileUtils.mkdir_p(audit)
  regions = {
    "property-version" => "900x320+650+0",
    "top" => "1050x190+220+35",
    "middle" => "900x150+380+680",
    "bottom" => "1280x190+0+830",
    "right" => "360x420+1320+610"
  }
  regions.each do |name, geometry|
    crops = all_images.each_with_index.map do |path, index|
      crop = audit.join("#{name}-#{index}.png")
      run_command("magick", path.to_s, "-crop", geometry, "+repage", crop.to_s)
      crop
    end
    run_command(
      "magick", *crops.map(&:to_s), "+append",
      audit.join("#{name}-comparison.png").to_s
    )
  end
end

def image_difference_statistics(source, rendered)
  values = run_command(
    "magick", source.to_s, rendered.to_s,
    "-compose", "difference", "-composite", "-colorspace", "Gray",
    "-format", "%[fx:mean],%[fx:standard_deviation],%[fx:maxima]", "info:"
  ).strip.split(",").map(&:to_f)
  above_two_percent = run_command(
    "magick", source.to_s, rendered.to_s,
    "-compose", "difference", "-composite", "-colorspace", "Gray",
    "-threshold", "2%", "-format", "%[fx:mean]", "info:"
  ).strip.to_f
  above_five_percent = run_command(
    "magick", source.to_s, rendered.to_s,
    "-compose", "difference", "-composite", "-colorspace", "Gray",
    "-threshold", "5%", "-format", "%[fx:mean]", "info:"
  ).strip.to_f
  {
    "meanAbsoluteDifferenceNormalized" => values.fetch(0),
    "standardDeviationNormalized" => values.fetch(1),
    "maximumDifferenceNormalized" => values.fetch(2),
    "pixelFractionAbove2Percent" => above_two_percent,
    "pixelFractionAbove5Percent" => above_five_percent
  }
end

def create_source_reference_comparisons(rendered)
  source = RELEASE.join("source_original_without_debug.png")
  destination = SOURCE_REFERENCE_OUTPUT
  rendered_on_white = destination.join("source-reference-final-on-white.png")
  run_command(
    "magick", rendered.to_s,
    "-background", "white", "-alpha", "remove", "-alpha", "off",
    rendered_on_white.to_s
  )
  run_command(
    "magick", source.to_s, rendered_on_white.to_s, "+append",
    destination.join("source-reference-side-by-side.png").to_s
  )
  run_command(
    "magick", source.to_s, rendered_on_white.to_s, "-evaluate-sequence", "mean",
    destination.join("source-reference-overlay-50.png").to_s
  )
  difference = destination.join("source-reference-difference.png")
  run_command(
    "magick", source.to_s, rendered_on_white.to_s,
    "-compose", "difference", "-composite", difference.to_s
  )
  run_command(
    "magick", difference.to_s, "-colorspace", "Gray", "-auto-level",
    destination.join("source-reference-difference-enhanced.png").to_s
  )
  binary_difference_mask = destination.join(
    "source-reference-difference-mask-white.png"
  )
  transparent_difference_mask = destination.join(
    "source-reference-difference-mask-white-transparent.png"
  )
  non_plan_difference_mask = destination.join(
    "source-reference-difference-mask-non-plan-white.png"
  )
  non_plan_transparent_difference_mask = destination.join(
    "source-reference-difference-mask-non-plan-white-transparent.png"
  )
  non_plan_evaluation_mask = destination.join(
    "source-reference-evaluation-mask-non-plan.png"
  )
  run_command(
    "magick", difference.to_s, "-colorspace", "Gray", "-threshold", "2%",
    "-type", "bilevel", binary_difference_mask.to_s
  )
  run_command(
    "magick", binary_difference_mask.to_s,
    "-alpha", "copy", "-channel", "RGB", "-fill", "white", "-colorize", "100",
    "+channel", transparent_difference_mask.to_s
  )
  binary_difference_fraction = run_command(
    "magick", binary_difference_mask.to_s,
    "-format", "%[fx:mean]", "info:"
  ).strip.to_f
  exclusion_rectangles = {
    "floorPlan" => [990, 150, 1330, 840],
    "renovation" => [690, 0, 1470, 300]
  }
  exclusion_draw = exclusion_rectangles.values
    .map { |left, top, right, bottom| "rectangle #{left},#{top} #{right},#{bottom}" }
    .join(" ")
  run_command(
    "magick", binary_difference_mask.to_s,
    "-fill", "black", "-draw", exclusion_draw,
    non_plan_difference_mask.to_s
  )
  run_command(
    "magick", binary_difference_mask.to_s,
    "-fill", "white", "-colorize", "100",
    "-fill", "black", "-draw", exclusion_draw,
    non_plan_evaluation_mask.to_s
  )
  run_command(
    "magick", non_plan_difference_mask.to_s,
    "-alpha", "copy", "-channel", "RGB", "-fill", "white", "-colorize", "100",
    "+channel", non_plan_transparent_difference_mask.to_s
  )
  non_plan_whole_page_fraction = run_command(
    "magick", non_plan_difference_mask.to_s,
    "-format", "%[fx:mean]", "info:"
  ).strip.to_f
  non_plan_included_fraction = run_command(
    "magick", non_plan_evaluation_mask.to_s,
    "-format", "%[fx:mean]", "info:"
  ).strip.to_f
  non_plan_difference_fraction = if non_plan_included_fraction.positive?
    non_plan_whole_page_fraction / non_plan_included_fraction
  else
    1.0
  end

  audit = destination.join("visual-audit")
  FileUtils.rm_rf(audit)
  FileUtils.mkdir_p(audit)
  regions = {
    "top" => "1050x190+220+35",
    "middle" => "900x150+380+680",
    "bottom" => "1280x190+0+830",
    "right" => "360x420+1320+610"
  }
  region_statistics = regions.to_h do |name, geometry|
    source_crop = audit.join("#{name}-source.png")
    rendered_crop = audit.join("#{name}-final.png")
    overlay = audit.join("#{name}-overlay-50.png")
    difference_crop = audit.join("#{name}-difference-enhanced.png")
    run_command("magick", source.to_s, "-crop", geometry, "+repage", source_crop.to_s)
    run_command("magick", rendered_on_white.to_s, "-crop", geometry, "+repage", rendered_crop.to_s)
    run_command(
      "magick", source_crop.to_s, rendered_crop.to_s, "+append",
      audit.join("#{name}-side-by-side.png").to_s
    )
    run_command(
      "magick", source_crop.to_s, rendered_crop.to_s, "-evaluate-sequence", "mean",
      overlay.to_s
    )
    run_command(
      "magick", source_crop.to_s, rendered_crop.to_s,
      "-compose", "difference", "-composite", "-colorspace", "Gray", "-auto-level",
      difference_crop.to_s
    )
    [name, image_difference_statistics(source_crop, rendered_crop)]
  end
  {
    "wholePage" => image_difference_statistics(source, rendered_on_white),
    "regions" => region_statistics,
    "binaryDifferenceMask" => {
      "thresholdPercent" => 2,
      "whitePixelFraction" => binary_difference_fraction,
      "whiteOnBlack" => binary_difference_mask.basename.to_s,
      "whiteOnTransparent" => transparent_difference_mask.basename.to_s
    },
    "nonPlanAndNonRenovationDifferenceMask" => {
      "thresholdPercent" => 2,
      "whitePixelFraction" => non_plan_difference_fraction,
      "wholePageWhitePixelFraction" => non_plan_whole_page_fraction,
      "includedPixelFraction" => non_plan_included_fraction,
      "excludedRectangles" => exclusion_rectangles,
      "whiteOnBlack" => non_plan_difference_mask.basename.to_s,
      "whiteOnTransparent" => non_plan_transparent_difference_mask.basename.to_s,
      "evaluationMask" => non_plan_evaluation_mask.basename.to_s
    }
  }
end

def source_reference_typography_audit(result_path, raster_comparison)
  result = JSON.parse(File.read(result_path))
  items = result.fetch("items")
  bounds = JSON.parse(File.read(RELEASE.join("base_text_bounds.json")))
    .fetch("textBounds")
    .to_h { |entry| [entry.fetch("name"), entry] }
  display = JSON.parse(
    File.read(SOURCE_REFERENCE_FIXTURE.join("expected_display_text_map.json"))
  ).fetch("displayTextMap")
  metrics = display.filter_map do |name, expected_text|
    next if expected_text.empty?

    expected = bounds.fetch(name)
    actual = items.fetch(name)
    expected_position = expected.dig("sourceTextFrame", "position")
    actual_position = actual.fetch("position")
    expected_area_bounds = if name == "detail"
      expected.dig("sourceTextFrame", "visibleBounds")
    end
    actual_area_bounds = name == "detail" ? actual.fetch("visibleBounds") : nil
    expected_font_size = Normal02VisualContract::SOURCE_FONT_SIZE_REFERENCE.fetch(
      name,
      expected.fetch("baseFontSize")
    )
    [
      name,
      {
        "expectedText" => expected_text,
        "actualText" => actual.fetch("finalText"),
        "expectedPostScriptName" => expected.fetch("postScriptName"),
        "actualPostScriptName" => actual.dig("appliedStyle", "requested", "postScriptName"),
        "expectedFontSizePt" => expected_font_size,
        "actualFontSizePt" => actual.fetch("fontSize"),
        "fontSizeDifferencePt" => (actual.fetch("fontSize").to_f - expected_font_size.to_f).round(3),
        "expectedFontSizeRunsPt" => Normal02VisualContract::SOURCE_FONT_SIZE_RUN_REFERENCE[name],
        "actualFontSizeRunsPt" => actual.dig("fontSizes", "unique"),
        "expectedFillColor" => expected.fetch("fillColor"),
        "actualFillColor" => actual.dig("appliedStyle", "requested", "fillColor"),
        "expectedPosition" => expected_position,
        "actualPosition" => actual_position,
        "positionDifferencePt" => {
          "x" => (actual_position.fetch("x").to_f - expected_position.fetch("x").to_f).round(3),
          "y" => (actual_position.fetch("y").to_f - expected_position.fetch("y").to_f).round(3),
          "right" => if name == "life_information_distance"
            (actual.dig("visibleBounds", "right").to_f - expected.dig("sourceTextFrame", "visibleBounds", "right").to_f).round(3)
          end
        },
        "expectedAreaVisibleBounds" => expected_area_bounds,
        "actualAreaVisibleBounds" => actual_area_bounds,
        "areaVisibleBoundsDifferencePt" => if expected_area_bounds && actual_area_bounds
          %w[left top right bottom].to_h do |edge|
            [edge, (actual_area_bounds.fetch(edge).to_f - expected_area_bounds.fetch(edge).to_f).round(3)]
          end
        end,
        "expectedHorizontalScalePercent" => Normal02VisualContract::SOURCE_HORIZONTAL_SCALE_REFERENCE.fetch(name, 100.0),
        "actualHorizontalScalePercent" => actual.fetch("horizontalScale", 100),
        "actualHorizontalScaleRunsPercent" => actual.dig("horizontalScales", "unique"),
        "expectedVerticalScalePercent" => Normal02VisualContract::SOURCE_VERTICAL_SCALE_REFERENCE.fetch(name, 100.0),
        "actualVerticalScalePercent" => actual.fetch("verticalScale", 100),
        "actualVerticalScaleRunsPercent" => actual.dig("verticalScales", "unique")
      }
    ]
  end.to_h
  issues = Normal02VisualContract.source_reference_errors(
    result_path,
    RELEASE.join("base_text_bounds.json"),
    SOURCE_REFERENCE_FIXTURE.join("expected_display_text_map.json")
  )
  {
    "status" => issues.empty? ? "pass" : "fail",
    "issues" => issues,
    "tolerance" => {
      "fontSizePt" => 0.01,
      "positionPt" => 0.2,
      "areaVisibleBoundsPt" => 0.05,
      "horizontalScalePercent" => 0.01,
      "fillColor" => "effective color model and channel values must match"
    },
    "items" => metrics,
    "rasterComparison" => raster_comparison
  }
end

def update_manifest(overall_pass:, source_reference_pass:)
  path = RELEASE.join("template_manifest.json")
  document = JSON.parse(File.read(path))
  source_reference_audit = JSON.parse(
    File.read(
      SOURCE_REFERENCE_OUTPUT.join("source-reference-typography-audit.json")
    )
  )
  non_plan_difference = source_reference_audit.dig(
    "rasterComparison",
    "nonPlanAndNonRenovationDifferenceMask"
  )
  document["status"] = overall_pass ? "visual_qa_passed" : "visual_qa_failed"
  document["source"]["baseTextBoundsSha256"] = Digest::SHA256.file(
    RELEASE.join("base_text_bounds.json")
  ).hexdigest
  document["qa"]["evaluatedAt"] = "2026-07-16"
  document["qa"]["dynamicTextTopTolerancePt"] = 0.2
  document["qa"]["lifeInformationMaximumLines"] = 6
  document["qa"]["sourceFontSizeTolerancePt"] = 0.01
  document["qa"]["horizontalScaleLimitsPercent"] = {
    "room_name" => 85,
    "station_name" => 85,
    "point2" => 80,
    "detail" => 95
  }
  document["qa"]["sourceReferenceSameContent"] = {
    "status" => source_reference_pass ? "pass" : "fail",
    "input" => "fixtures/normal_02/source-reference/expected_display_text_map.json",
    "finalPdf" => "qa/source-reference/output/final_output.pdf",
    "finalOnWhite" => "qa/source-reference/source-reference-final-on-white.png",
    "overlay50" => "qa/source-reference/source-reference-overlay-50.png",
    "difference" => "qa/source-reference/source-reference-difference-enhanced.png",
    "whiteDifferenceMask" => "qa/source-reference/source-reference-difference-mask-white.png",
    "transparentWhiteDifferenceMask" => "qa/source-reference/source-reference-difference-mask-white-transparent.png",
    "nonPlanWhiteDifferenceMask" => "qa/source-reference/source-reference-difference-mask-non-plan-white.png",
    "nonPlanTransparentWhiteDifferenceMask" => "qa/source-reference/source-reference-difference-mask-non-plan-white-transparent.png",
    "typographyAudit" => "qa/source-reference/source-reference-typography-audit.json",
    "nonPlanAndNonRenovationWhitePixelFraction" => non_plan_difference.fetch(
      "whitePixelFraction"
    ),
    "maximumWhitePixelFraction" => 0.0015,
    "excludedRectangles" => non_plan_difference.fetch("excludedRectangles")
  }
  File.write(path, JSON.pretty_generate(document))
end

def write_checksums
  paths = Dir.glob(RELEASE.join("*").to_s)
    .map { |path| Pathname.new(path) }
    .select(&:file?)
    .reject { |path| path.basename.to_s == "SHA256SUMS.txt" }
    .sort
  lines = paths.map do |path|
    "#{Digest::SHA256.file(path).hexdigest}  #{path.basename}"
  end
  File.write(RELEASE.join("SHA256SUMS.txt"), "#{lines.join("\n")}\n")
end

source_reference_only = ENV.fetch("NORMAL_02_SOURCE_REFERENCE_ONLY", "0") == "1"
if source_reference_only
  FileUtils.mkdir_p(RELEASE.join("qa"))
  FileUtils.rm_rf(SOURCE_REFERENCE_OUTPUT)
else
  FileUtils.rm_rf(RELEASE.join("qa"))
  FileUtils.mkdir_p(QA_CASES)
end
property_version_ink_issues = Normal02VisualContract.property_version_ink_errors(
  RELEASE.join("property_version_ink_bounds.json")
)
unless property_version_ink_issues.empty?
  property_version_ink_issues.each { |issue| warn "NG: #{issue}" }
  exit 1
end
summary = {}
rendered_paths = []

(source_reference_only ? [] : CASE_NAMES + ADDITIONAL_TEXT_ONLY_CASE_NAMES).each do |name|
  text_only = ADDITIONAL_TEXT_ONLY_CASE_NAMES.include?(name)
  runtime_fixture = text_only ? TEXT_ONLY_RUNTIME_FIXTURE : RUNTIME_FIXTURE
  destination = prepare_case(name, runtime_fixture: runtime_fixture)
  puts "Illustrator検証: #{name}"
  run_illustrator_script(destination.join("inject_content_to_final_output.jsx"))
  pdf = destination.join("output/final_output.pdf")
  rendered_prefix = destination.join("rendered/final_output")
  run_command(
    "pdftoppm", "-png", "-singlefile", "-r", "144",
    pdf.to_s, rendered_prefix.to_s
  )
  rendered = Pathname.new("#{rendered_prefix}.png")
  rendered_paths << rendered unless text_only
  adjusted = destination.join("output/adjusted_text_bounds.json")
  issues = if text_only
    validate_text_only_log(destination.join("output/inject_content_to_final_output.log"))
  else
    validate_log(destination.join("output/inject_content_to_final_output.log"))
  end
  issues.concat(validate_source_frame(adjusted))
  issues.concat(Normal02VisualContract.runtime_errors(adjusted))
  issues.concat(
    Normal02VisualContract.runtime_life_information_errors(
      adjusted,
      SOURCE_CASES.join(name, "input/adjusted_text_bounds.json")
    )
  )
  summary[name] = {
    "status" => issues.empty? ? "pass" : "fail",
    "issues" => issues,
    "pdf" => pdf.to_s,
    "rendered" => rendered.to_s,
    "typography" => typography_metrics(adjusted)
  }
  cleanup_transient_case_files(destination)
end

source_reference = prepare_source_reference
puts "Illustrator検証: source-reference"
run_illustrator_script(source_reference.join("inject_content_to_final_output.jsx"))
source_reference_pdf = source_reference.join("output/final_output.pdf")
source_reference_rendered_prefix = source_reference.join("rendered/final_output")
run_command(
  "pdftoppm", "-png", "-singlefile", "-r", "144",
  source_reference_pdf.to_s, source_reference_rendered_prefix.to_s
)
source_reference_rendered = Pathname.new("#{source_reference_rendered_prefix}.png")
source_reference_adjusted = source_reference.join("output/adjusted_text_bounds.json")
source_reference_issues = validate_source_reference_log(
  source_reference.join("output/inject_content_to_final_output.log")
)
source_reference_issues.concat(
  Normal02VisualContract.runtime_errors(source_reference_adjusted)
)
source_reference_issues.concat(
  Normal02VisualContract.source_reference_errors(
    source_reference_adjusted,
    RELEASE.join("base_text_bounds.json"),
    SOURCE_REFERENCE_FIXTURE.join("expected_display_text_map.json")
  )
)
source_reference_raster_comparison = create_source_reference_comparisons(
  source_reference_rendered
)
non_plan_difference_fraction = source_reference_raster_comparison
  .dig("nonPlanAndNonRenovationDifferenceMask", "whitePixelFraction")
if non_plan_difference_fraction.to_f > 0.0015
  source_reference_issues << format(
    "図面・Renovation以外の白差分率が上限を超えています: %.6f > 0.001500",
    non_plan_difference_fraction
  )
end
source_reference_audit = source_reference_typography_audit(
  source_reference_adjusted,
  source_reference_raster_comparison
)
source_reference_audit_path = source_reference.join(
  "source-reference-typography-audit.json"
)
File.write(source_reference_audit_path, JSON.pretty_generate(source_reference_audit))
summary["source-reference"] = {
  "status" => source_reference_issues.empty? ? "pass" : "fail",
  "issues" => source_reference_issues,
  "pdf" => source_reference_pdf.to_s,
  "rendered" => source_reference_rendered.to_s,
  "overlay50" => source_reference.join("source-reference-overlay-50.png").to_s,
  "difference" => source_reference.join("source-reference-difference-enhanced.png").to_s,
  "typographyAudit" => source_reference_audit_path.to_s
}
cleanup_transient_case_files(source_reference)

summary_path = if source_reference_only
  SOURCE_REFERENCE_OUTPUT.join("validation.json")
else
  RELEASE.join("qa/runtime-validation.json")
end
File.write(summary_path, JSON.pretty_generate(summary))
failures = summary.select { |_name, result| result["status"] == "fail" }
unless source_reference_only
  create_visual_comparisons(rendered_paths)
  update_manifest(
    overall_pass: failures.empty?,
    source_reference_pass: source_reference_issues.empty?
  )
  write_checksums
end
unless failures.empty?
  failures.each do |name, result|
    warn "NG: #{name}: #{result['issues'].join(', ')}"
  end
  exit 1
end
message = if source_reference_only
  "OK: 元ネタ同一情報ケースの視覚忠実度検査が通過しました"
else
  "OK: 実データ5件と元ネタ同一情報ケースの視覚忠実度検査が通過しました"
end
puts message
