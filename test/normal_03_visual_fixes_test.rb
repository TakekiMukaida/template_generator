# frozen_string_literal: true

require "minitest/autorun"
require_relative "../lib/normal_03_visual_fixes"

class Normal03VisualFixesTest < Minitest::Test
  def test_新候補は既存versionを上書きしない
    assert_equal "2026.07.20.1", Normal03VisualFixes::SOURCE_VERSION
    assert_equal "2026.07.20.4", Normal03VisualFixes::CANDIDATE_VERSION
  end

  def test_徒歩時間だけを中央揃えへ変更する
    source_policy = {
      "defaults" => { "verticalAlign" => "MIDDLE" },
      "items" => {
        "walking_time" => {
          "verticalAlign" => "TOP",
          "minSize" => 8,
        },
        "price" => {
          "verticalAlign" => "TOP",
        },
      },
    }

    result = Normal03VisualFixes.center_walking_time(source_policy)

    assert_equal "MIDDLE", result.dig("items", "walking_time", "verticalAlign")
    assert_equal 8, result.dig("items", "walking_time", "minSize")
    assert_equal "TOP", result.dig("items", "price", "verticalAlign")
    assert_equal "TOP", source_policy.dig("items", "walking_time", "verticalAlign")
  end

  def test_Illustratorパッチ契約は価格書体と距離枠拡張量を固定する
    config = Normal03VisualFixes.illustrator_patch_config(
      input_ai: "source.ai",
      output_ai: "base_templete.ai",
      report_json: "evidence/visual-fix-report.json",
    )

    assert_equal "KinutaMaruMaruGCSrStdN-R", config.fetch("pricePostScriptName")
    assert_equal 92, config.fetch("priceHorizontalScalePercent")
    assert_equal 12.1, config.fetch("lifeInformationDistanceRightExpansionPt")
    assert_equal 12, config.fetch("lifeInformationDistanceLeftExpansionPt")
    assert_equal 3, config.fetch("walkingTimeDownwardOffsetPt")
    assert_equal "source.ai", config.fetch("inputAi")
    assert_equal "base_templete.ai", config.fetch("outputAi")
    assert_equal "evidence/visual-fix-report.json", config.fetch("reportJson")
  end

  def test_generator正本から派生JSONを除外する
    refute Normal03VisualFixes.source_asset_path?("adjusted_text_bounds.json")
    refute Normal03VisualFixes.source_asset_path?("base_templete_text_frame_metadata.json")
    refute Normal03VisualFixes.source_asset_path?("base_text_bounds.json")
    refute Normal03VisualFixes.source_asset_path?("inspection.json")
    refute Normal03VisualFixes.source_asset_path?("exporter-provenance.json")
    assert Normal03VisualFixes.source_asset_path?("base_templete.ai")
    assert Normal03VisualFixes.source_asset_path?("text_layout_policy.config.json")
  end
end
