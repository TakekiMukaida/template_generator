# frozen_string_literal: true

# normal-03の視覚修正candidateを組み立てる純粋処理。
module Normal03VisualFixes
  SOURCE_VERSION = "2026.07.20.1"
  CANDIDATE_VERSION = "2026.07.20.4"
  PRICE_POSTSCRIPT_NAME = "KinutaMaruMaruGCSrStdN-R"
  PRICE_HORIZONTAL_SCALE_PERCENT = 92
  LIFE_INFORMATION_DISTANCE_RIGHT_EXPANSION_PT = 12.1
  LIFE_INFORMATION_DISTANCE_LEFT_EXPANSION_PT = 12
  WALKING_TIME_DOWNWARD_OFFSET_PT = 3
  DERIVED_SOURCE_PATHS = %w[
    adjusted_text_bounds.json
    base_templete_text_frame_metadata.json
    base_text_bounds.json
    exporter-provenance.json
    inspection.json
  ].freeze

  module_function

  def center_walking_time(source_policy)
    policy = duplicate_json_value(source_policy)
    walking_time = policy.fetch("items").fetch("walking_time")
    walking_time["verticalAlign"] = "MIDDLE"
    policy
  end

  def illustrator_patch_config(input_ai:, output_ai:, report_json:)
    {
      "inputAi" => input_ai,
      "outputAi" => output_ai,
      "reportJson" => report_json,
      "pricePostScriptName" => PRICE_POSTSCRIPT_NAME,
      "priceHorizontalScalePercent" => PRICE_HORIZONTAL_SCALE_PERCENT,
      "lifeInformationDistanceRightExpansionPt" =>
        LIFE_INFORMATION_DISTANCE_RIGHT_EXPANSION_PT,
      "lifeInformationDistanceLeftExpansionPt" =>
        LIFE_INFORMATION_DISTANCE_LEFT_EXPANSION_PT,
      "walkingTimeDownwardOffsetPt" => WALKING_TIME_DOWNWARD_OFFSET_PT,
    }
  end

  def source_asset_path?(relative_path)
    !DERIVED_SOURCE_PATHS.include?(relative_path)
  end

  def duplicate_json_value(value)
    case value
    when Hash
      value.to_h { |key, child| [key, duplicate_json_value(child)] }
    when Array
      value.map { |child| duplicate_json_value(child) }
    else
      value
    end
  end
end
