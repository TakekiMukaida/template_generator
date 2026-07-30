# frozen_string_literal: true

require "minitest/autorun"
require_relative "../scripts/20260730134000_evaluate_normal_01_property_type_white_difference"

class Normal01PropertyTypeWhiteDifferenceTest < Minitest::Test
  def test_passes_ink_fitted_v305_metrics
    result = Normal01PropertyTypeWhiteDifference.evaluate(
      source_white_pixels: 11_341,
      candidate_white_pixels: 10_711,
      overlap_white_pixels: 7_692,
      union_white_pixels: 14_360,
      source_bounds: { "width" => 761, "height" => 67 },
      candidate_bounds: { "width" => 761, "height" => 67 },
    )

    assert_equal "pass", result.fetch("status")
    assert_in_delta 53.5655, result.fetch("intersectionOverUnionPercent"), 0.0001
    assert_in_delta 94.4449, result.fetch("whitePixelRatioPercent"), 0.0001
    assert_equal 0, result.fetch("widthDeltaPx")
    assert_equal 0, result.fetch("heightDeltaPx")
  end

  def test_rejects_bounds_only_v304_metrics
    result = Normal01PropertyTypeWhiteDifference.evaluate(
      source_white_pixels: 11_341,
      candidate_white_pixels: 7_114,
      overlap_white_pixels: 2_673,
      union_white_pixels: 15_782,
      source_bounds: { "width" => 761, "height" => 67 },
      candidate_bounds: { "width" => 753, "height" => 43 },
    )

    assert_equal "fail", result.fetch("status")
    assert_includes result.fetch("failures"), "intersectionOverUnionPercent"
    assert_includes result.fetch("failures"), "whitePixelRatioPercent"
    assert_includes result.fetch("failures"), "widthDeltaPx"
    assert_includes result.fetch("failures"), "heightDeltaPx"
  end
end
