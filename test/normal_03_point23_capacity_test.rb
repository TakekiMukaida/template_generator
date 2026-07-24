# frozen_string_literal: true

require "json"
require "minitest/autorun"

class Normal03Point23CapacityTest < Minitest::Test
  ROOT = File.expand_path("..", __dir__)
  VERSION = "2026.07.24.2"
  BUNDLE = File.join(ROOT, "templates", "normal-03", VERSION)
  DERIVED_BOUNDS = File.join(
    ROOT,
    "work",
    "normal-03-2026.07.24.2-dev-candidate",
    "derived",
    "base_text_bounds.json",
  )
  ADJUSTED_BOUNDS = File.join(
    ROOT,
    "work",
    "normal-03-2026.07.24.2-dev-candidate",
    "derived",
    "adjusted_text_bounds.json",
  )
  METADATA = File.join(
    ROOT,
    "work",
    "normal-03-2026.07.24.2-dev-candidate",
    "derived",
    "base_templete_text_frame_metadata.json",
  )
  CANONICAL_ORDER = %w[
    room_size
    walking_time
    route_display
    completion_date_and_is_it_done
    point2_point3_display
    property_type
    detail
    property_version
    room_name
    point1
    station_name
    life_information_name
    life_information_distance
    room_type
    price
  ].freeze

  def test_point23_policy_allows_two_line_area_text_without_tiny_type
    policy = read_json(File.join(BUNDLE, "text_layout_policy.config.json"))
    point_policy = policy.dig("items", "point2_point3_display")

    assert_equal "AREATEXT", point_policy.fetch("textType")
    assert_equal true, point_policy.fetch("allowWrap")
    assert_equal 2, point_policy.fetch("maxLines")
    assert_operator point_policy.fetch("minSize"), :>=, 6
  end

  def test_point23_logical_bound_has_two_line_capacity
    bounds = read_json(DERIVED_BOUNDS)
      .fetch("textBounds")
      .find { |entry| entry.fetch("name") == "point2_point3_display" }

    assert_operator bounds.fetch("height"), :>=, 24
    assert_in_delta 159, bounds.fetch("width"), 0.01
    assert_equal "point2_point3_display", bounds.dig("sourceTextFrame", "name")
  end

  def test_room_name_preserves_two_lines_for_long_property_names
    policy = read_json(File.join(BUNDLE, "text_layout_policy.config.json"))
    room_name_policy = policy.dig("items", "room_name")

    assert_equal "AREATEXT", room_name_policy.fetch("textType")
    assert_equal true, room_name_policy.fetch("allowWrap")
    assert_equal 2, room_name_policy.fetch("maxLines")
    assert_equal false, room_name_policy.fetch("collapseInputLineBreaks")
    assert_operator room_name_policy.fetch("minSize"), :>=, 15
  end

  def test_detail_uses_area_text_for_variable_length_property_descriptions
    policy = read_json(File.join(BUNDLE, "text_layout_policy.config.json"))
    detail_policy = policy.dig("items", "detail")
    adjusted_detail = read_json(ADJUSTED_BOUNDS)
      .fetch("textBounds")
      .find { |entry| entry.fetch("name") == "detail" }

    assert_equal "AREATEXT", detail_policy.fetch("textType")
    assert_equal true, detail_policy.fetch("allowWrap")
    assert_equal 18, detail_policy.fetch("maxLines")
    assert_operator detail_policy.fetch("minSize"), :>=, 5
    assert_equal "TextType.AREATEXT",
      adjusted_detail.dig("layoutPolicy", "textType")
  end

  def test_point1_has_the_same_two_line_capacity_as_point23
    policy = read_json(File.join(BUNDLE, "text_layout_policy.config.json"))
    point1_policy = policy.dig("items", "point1")
    bounds = read_json(DERIVED_BOUNDS)
      .fetch("textBounds")
      .find { |entry| entry.fetch("name") == "point1" }

    assert_equal "POINTTEXT", point1_policy.fetch("textType")
    assert_equal true, point1_policy.fetch("allowWrap")
    assert_equal 2, point1_policy.fetch("maxLines")
    assert_operator point1_policy.fetch("minSize"), :>=, 6
    assert_operator bounds.fetch("height"), :>=, 24
  end

  def test_room_type_keeps_storage_suffixes_clear_of_fixed_room_size_artwork
    policy = read_json(File.join(BUNDLE, "text_layout_policy.config.json"))
    clearance = read_json(
      File.join(BUNDLE, "fixed_text_clearance_contract.json"),
    ).fetch("roomType")
    room_type_policy = policy.dig("items", "room_type")
    bounds = read_json(DERIVED_BOUNDS)
      .fetch("textBounds")
      .find { |entry| entry.fetch("name") == "room_type" }
    page_items = read_json(METADATA).fetch("pageItems")
    separator = page_items.find do |entry|
      entry["name"] == clearance.dig("fixedSeparator", "name")
    end
    fixed_label = page_items.find do |entry|
      entry["name"] == clearance.dig("fixedRoomSizeLabel", "name")
    end

    assert_equal 1, room_type_policy.fetch("maxLines")
    assert_equal false, room_type_policy.fetch("allowWrap")
    assert_equal "CENTER", room_type_policy.fetch("horizontalAlign")
    assert_equal true, room_type_policy.fetch("preserveFontSizeWithHorizontalScale")
    assert_operator room_type_policy.fetch("minimumHorizontalScale"), :>=, 85
    assert_operator room_type_policy.fetch("minSize"), :>=, 8
    assert_operator bounds.fetch("width"), :>=, 52
    assert_operator bounds.dig("bounds", "bottom"), :>, -453.658
    assert_equal(
      clearance.fetch("safeBounds"),
      bounds.fetch("bounds").slice("left", "top", "right", "bottom"),
    )
    refute_nil separator
    refute_nil fixed_label
    assert_operator(
      separator.dig("visibleBounds", "left") - bounds.dig("bounds", "right"),
      :>=,
      clearance.dig("fixedSeparator", "minimumGapPt"),
    )
    assert_operator(
      fixed_label.dig("visibleBounds", "left") - bounds.dig("bounds", "right"),
      :>=,
      clearance.dig("fixedRoomSizeLabel", "minimumGapPt"),
    )
    assert_equal 85,
      clearance.dig("sourceCharacterTransform", "horizontalScale")
    assert_equal 100,
      clearance.dig("sourceCharacterTransform", "verticalScale")
  end

  def test_adjusted_bounds_keep_the_stable_canonical_injection_order
    adjusted = read_json(ADJUSTED_BOUNDS)
    names = adjusted.fetch("textBounds").map { |entry| entry.fetch("name") }

    assert_equal CANONICAL_ORDER, names
  end

  private

  def read_json(path)
    JSON.parse(File.read(path))
  end
end
