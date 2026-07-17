# frozen_string_literal: true

require "minitest/autorun"
require "open3"
require "tempfile"
require_relative "../lib/normal_02_visual_contract"

class Normal02VisualContractTest < Minitest::Test
  DEFAULT_ARTIFACT = File.expand_path(
    "../output/normal_02_release_v3/base_text_bounds.json",
    __dir__
  )
  DEFAULT_RUNTIME_RESULTS = %w[
    recheck-v1-adream
    recheck-v1-hoya
    recheck-v1-chisan
  ].map do |name|
    File.expand_path(
      "../output/normal_02_release_v3/qa/cases/#{name}/output/adjusted_text_bounds.json",
      __dir__
    )
  end.freeze
  DEFAULT_PROPERTY_VERSION_INK_AUDIT = File.expand_path(
    "../output/normal_02_release_v3/property_version_ink_bounds.json",
    __dir__
  )
  DEFAULT_TEXT_FRAME_METADATA = File.expand_path(
    "../output/normal_02_release_v3/base_templete_text_frame_metadata.json",
    __dir__
  )
  DEFAULT_MANIFEST = File.expand_path(
    "../output/normal_02_release_v3/template_manifest.json",
    __dir__
  )
  DEFAULT_BASE_TEMPLATE = File.expand_path(
    "../output/normal_02_release_v3/base_templete.ai",
    __dir__
  )
  DEFAULT_PREVIEW = File.expand_path(
    "../output/normal_02_release_v3/preview_without_debug.png",
    __dir__
  )
  DEFAULT_SOURCE_REFERENCE_RESULT = File.expand_path(
    "../output/normal_02_release_v3/qa/source-reference/output/adjusted_text_bounds.json",
    __dir__
  )
  DEFAULT_SOURCE_REFERENCE_DISPLAY = File.expand_path(
    "../fixtures/normal_02/source-reference/expected_display_text_map.json",
    __dir__
  )
  DEFAULT_BINARY_DIFFERENCE_MASK = File.expand_path(
    "../output/normal_02_release_v3/qa/source-reference/source-reference-difference-mask-white.png",
    __dir__
  )
  DEFAULT_TRANSPARENT_DIFFERENCE_MASK = File.expand_path(
    "../output/normal_02_release_v3/qa/source-reference/source-reference-difference-mask-white-transparent.png",
    __dir__
  )
  DEFAULT_DISPLAY_RULES = File.expand_path(
    "../output/normal_02_release_v3/display_text_rules.config.json",
    __dir__
  )
  DEFAULT_SOURCE_REFERENCE_AUDIT = File.expand_path(
    "../output/normal_02_release_v3/qa/source-reference/source-reference-typography-audit.json",
    __dir__
  )
  ADDITIONAL_PROPERTY_CASES = {
    "recheck-v1-eclair-komatsushima" => 5,
    "recheck-v1-takashina-heights" => 6
  }.freeze
  TEXT_ONLY_RUNTIME_CONFIG = File.expand_path(
    "../fixtures/normal_02/text-only/inject_content_to_final_output.config.json",
    __dir__
  )

  def test_template_preserves_source_design_and_runtime_contract
    artifact = ENV.fetch("NORMAL_02_ARTIFACT", DEFAULT_ARTIFACT)
    source_artifact = ENV.fetch("NORMAL_02_SOURCE_ARTIFACT", artifact)
    issues = Normal02VisualContract.errors(artifact, source_path: source_artifact)

    assert_empty issues, "視覚契約違反:\n- #{issues.join("\n- ")}"
  end

  def test_generated_outputs_preserve_source_typography
    runtime_results = ENV.fetch("NORMAL_02_RUNTIME_RESULTS", "")
      .split(File::PATH_SEPARATOR)
      .reject(&:empty?)
    runtime_results = DEFAULT_RUNTIME_RESULTS if runtime_results.empty?

    refute_empty runtime_results, "生成結果がありません"
    issues = runtime_results.flat_map do |path|
      Normal02VisualContract.runtime_errors(path).map do |issue|
        "#{File.basename(File.dirname(File.dirname(path)))}: #{issue}"
      end
    end

    assert_empty issues, "生成後の視覚契約違反:\n- #{issues.join("\n- ")}"
  end

  def test_property_version_matches_source_ink_outline
    audit = ENV.fetch(
      "NORMAL_02_PROPERTY_VERSION_INK_AUDIT",
      DEFAULT_PROPERTY_VERSION_INK_AUDIT
    )
    issues = Normal02VisualContract.property_version_ink_errors(audit)

    assert_empty issues, "実インク輪郭の視覚契約違反:\n- #{issues.join("\n- ")}"
  end

  def test_actual_text_frame_font_sizes_match_source
    metadata = ENV.fetch(
      "NORMAL_02_TEXT_FRAME_METADATA",
      DEFAULT_TEXT_FRAME_METADATA
    )
    issues = Normal02VisualContract.text_frame_metadata_errors(metadata)

    assert_empty issues, "実TextFrameサイズの視覚契約違反:\n- #{issues.join("\n- ")}"
  end

  def test_manifest_hash_matches_base_template
    issues = Normal02VisualContract.base_template_hash_errors(
      DEFAULT_MANIFEST,
      DEFAULT_BASE_TEMPLATE
    )

    assert_empty issues, "成果物ハッシュ契約違反:\n- #{issues.join("\n- ")}"
  end

  def test_source_reference_output_matches_original_typography
    issues = Normal02VisualContract.source_reference_errors(
      DEFAULT_SOURCE_REFERENCE_RESULT,
      DEFAULT_ARTIFACT,
      DEFAULT_SOURCE_REFERENCE_DISPLAY
    )

    assert_empty issues, "元ネタ同一情報の視覚契約違反:\n- #{issues.join("\n- ")}"
  end

  def test_source_reference_has_white_difference_masks
    [DEFAULT_BINARY_DIFFERENCE_MASK, DEFAULT_TRANSPARENT_DIFFERENCE_MASK].each do |path|
      assert File.file?(path), "白色差分マスクがありません: #{path}"
      assert_operator File.size(path), :>, 0, "白色差分マスクが空です: #{path}"
    end
  end

  def test_base_preserves_original_room_summary_source_shells
    entries = Normal02VisualContract.load_entries(DEFAULT_ARTIFACT)

    assert_equal "3LDK", entries.fetch("room_type").dig("sourceTextFrame", "contents")
    assert_equal "77.51", entries.fetch("room_size").dig("sourceTextFrame", "contents")
  end

  def test_exported_source_frames_keep_the_same_dynamic_name
    entries = Normal02VisualContract.load_entries(DEFAULT_ARTIFACT)
    mismatches = entries.filter_map do |name, entry|
      source_name = entry.dig("sourceTextFrame", "name")
      next unless source_name && source_name != name

      "#{name}=#{source_name}"
    end

    assert_empty mismatches,
      "論理領域が別のTextFrameへ誤対応しています: #{mismatches.join(', ')}"
  end

  def test_original_composite_text_frame_structure_is_declared
    rules = JSON.parse(File.read(DEFAULT_DISPLAY_RULES)).fetch("rules")
    composed_targets = rules
      .select { |rule| rule.fetch("operation") == "compose_with_limit" }
      .map { |rule| rule.fetch("target") }

    assert_includes composed_targets, "completion_date"
    assert_includes composed_targets, "point2"
    assert_includes composed_targets, "railway"
    entries = Normal02VisualContract.load_entries(DEFAULT_ARTIFACT)
    assert_equal "オートロック・宅配ボックス付き",
      entries.fetch("point2").dig("sourceTextFrame", "contents")
    assert_nil entries.fetch("point3")["sourceTextFrame"]
    assert_includes Normal02VisualContract::VIRTUAL_COMPOSITE_NAMES, "point3"
    metadata = JSON.parse(File.read(DEFAULT_TEXT_FRAME_METADATA)).fetch("textFrames")
    point2 = metadata.find { |frame| frame.fetch("name", "") == "point2" }
    assert_equal "Layer", point2.dig("parent", "typename")
  end

  def test_point2_composite_is_visible_above_its_background
    histogram, error, status = Open3.capture3(
      "magick", DEFAULT_PREVIEW,
      "-crop", "300x40+700+790", "+repage",
      "-format", "%c", "histogram:info:"
    )
    assert status.success?, error
    blue_pixel_count = histogram.each_line.sum do |line|
      match = line.match(/\A\s*(\d+): \((\d+),(\d+),(\d+)\)/)
      next 0 unless match

      count, red, green, blue = match.captures.map(&:to_i)
      blue > 150 && blue - red > 40 && blue - green > 15 ? count : 0
    end

    assert_operator blue_pixel_count, :>, 100,
      "point2の複合TextFrameが背景の背面に隠れています: #{blue_pixel_count}px"
  end

  def test_same_content_reference_preserves_unchanged_source_frames
    items = JSON.parse(File.read(DEFAULT_SOURCE_REFERENCE_RESULT)).fetch("items")
    expected_preserved_names = %w[
      property_type completion_date price room_size room_type
      life_information_distance life_information_name walking_time station_name
      railway detail point1 room_name
    ]
    missing_names = expected_preserved_names.reject do |name|
      items.fetch(name).fetch("unchangedSourceFramePreserved", false)
    end

    assert_empty missing_names,
      "同一文字で元TextFrameを無変更保持していません: #{missing_names.join(', ')}"

    virtual_names = Normal02VisualContract::VIRTUAL_COMPOSITE_NAMES.reject do |name|
      items.fetch(name).fetch("virtualCompositePart", false)
    end
    assert_empty virtual_names,
      "複合TextFrameの仮想入力になっていません: #{virtual_names.join(', ')}"
  end

  def test_non_plan_white_difference_is_nearly_absent
    audit = JSON.parse(File.read(DEFAULT_SOURCE_REFERENCE_AUDIT))
    fraction = audit.dig(
      "rasterComparison",
      "nonPlanAndNonRenovationDifferenceMask",
      "whitePixelFraction"
    )

    refute_nil fraction, "図面・Renovation除外差分が記録されていません"
    assert_operator fraction, :<=, 0.0015,
      "図面・Renovation以外の白差分が多すぎます: #{fraction}"
    manifest = JSON.parse(File.read(DEFAULT_MANIFEST))
    manifest_fraction = manifest.dig(
      "qa",
      "sourceReferenceSameContent",
      "nonPlanAndNonRenovationWhitePixelFraction"
    )
    assert_equal fraction, manifest_fraction
  end

  def test_additional_property_pdf_cases_cover_all_dynamic_texts
    ADDITIONAL_PROPERTY_CASES.each do |name, expected_life_information_rows|
      path = File.expand_path(
        "../fixtures/normal_02/cases/#{name}/input/adjusted_text_bounds.json",
        __dir__
      )
      assert File.file?(path), "追試フィクスチャがありません: #{path}"

      document = JSON.parse(File.read(path))
      assert_equal Normal02VisualContract::REQUIRED_NAMES.sort,
        document.fetch("displayTextMap").keys.sort
      assert_equal expected_life_information_rows,
        document.dig("layoutDirectives", "conditions", "lifeInformationRowsCount")
      assert_equal expected_life_information_rows,
        document.dig(
          "layoutDirectives",
          "textBounds",
          "life_information_name",
          "layoutPolicyOverrides",
          "maxLines"
        )
    end
  end

  def test_additional_property_pdf_cases_keep_images_and_plan_unchanged
    config = JSON.parse(File.read(TEXT_ONLY_RUNTIME_CONFIG))

    assert_equal false, config.dig("bandReplace", "enabled")
    assert_equal false, config.dig("planReplace", "enabled")
    refute config.key?("imageReplaceConfigJson")
  end

  def test_runtime_life_information_validation_accepts_fillers_but_detects_missing_rows
    expected = {
      "displayTextMap" => {
        "life_information_name" => "施設A\n施設B",
        "life_information_distance" => "約100m(徒歩2分)\n約200m(徒歩3分)"
      }
    }
    complete_result = {
      "items" => {
        "life_information_name" => {"finalText" => "施設A\n施設B"},
        "life_information_distance" => {
          "finalText" => "・・約100m(徒歩2分)\n・約200m(徒歩3分)"
        }
      }
    }
    incomplete_result = Marshal.load(Marshal.dump(complete_result))
    incomplete_result["items"]["life_information_name"]["finalText"] = "施設A"
    incomplete_result["items"]["life_information_distance"]["finalText"] =
      "・・約100m(徒歩2分)"

    Tempfile.create(["normal-02-expected", ".json"]) do |expected_file|
      expected_file.write(JSON.generate(expected))
      expected_file.flush
      Tempfile.create(["normal-02-result", ".json"]) do |result_file|
        result_file.write(JSON.generate(complete_result))
        result_file.flush
        assert_empty Normal02VisualContract.runtime_life_information_errors(
          result_file.path,
          expected_file.path
        )

        result_file.rewind
        result_file.truncate(0)
        result_file.write(JSON.generate(incomplete_result))
        result_file.flush
        issues = Normal02VisualContract.runtime_life_information_errors(
          result_file.path,
          expected_file.path
        )
        assert_equal 2, issues.length
        assert issues.all? { |issue| issue.include?("expectedLines=2 actualLines=1") }
      end
    end
  end

  def test_extended_life_information_accepts_six_rows_and_ten_point_top_shift
    items = %w[life_information_name life_information_distance].to_h do |name|
      [
        name,
        {
          "lineCount" => 6,
          "position" => {"y" => -449.539},
          "appliedStyle" => {
            "sourceFrameMatched" => {"position" => {"y" => -459.539}}
          }
        }
      ]
    end
    issues = []

    Normal02VisualContract.require_source_top_anchor(issues, items)

    assert_empty issues
  end

  def test_walking_time_suffix_follows_one_and_two_digit_numbers
    cases = {
      "recheck-v1-chisan" => {"text" => "8", "tracking" => 300},
      "recheck-v1-eclair-komatsushima" => {"text" => "12", "tracking" => 0},
      "recheck-v1-takashina-heights" => {"text" => "19", "tracking" => 0}
    }

    cases.each do |name, expected|
      path = File.expand_path(
        "../output/normal_02_release_v3/qa/cases/#{name}/output/adjusted_text_bounds.json",
        __dir__
      )
      item = JSON.parse(File.read(path)).fetch("items").fetch("walking_time")
      suffix = item.fetch("linkedSuffix")
      number_right = item.dig("visibleBounds", "right")
      suffix_left = suffix.dig("visibleBounds", "left")

      assert_equal expected.fetch("text"), item.fetch("finalText")
      assert_equal expected.fetch("tracking"),
        item.dig("appliedStyle", "requested", "tracking")
      assert_equal "walking_time_suffix_static", suffix.fetch("name")
      assert_in_delta 3.648, number_right - suffix_left, 0.2,
        "#{name}: 数字と『分』の間隔が元AIと異なります"
      assert_operator suffix.dig("visibleBounds", "right"), :<=, 140.2,
        "#{name}: 『分』がAccess欄の右端を超えています"
    end
  end
end
