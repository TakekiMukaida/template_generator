# frozen_string_literal: true

require "json"
require "minitest/autorun"

class Normal0120260719ReleaseContractTest < Minitest::Test
  ROOT = File.expand_path("..", __dir__)
  VERSION = "2026.07.19.1"
  BUNDLE_DIR = File.join(ROOT, "templates", "normal-01", VERSION)
  CONTRACT_PATH = File.join(BUNDLE_DIR, "template_contract.json")
  CANONICAL_KEYS = %w[
    property_version
    property_type
    is_it_done
    completion_date
    price
    room_size
    room_type
    life_information_distance
    life_information_name
    walking_time
    station_name
    line
    railway
    detail
    point3
    point2
    point1
    room_name
  ].freeze

  def test_contract_keeps_eighteen_canonical_text_frames_and_derived_address
    contract = read_json(CONTRACT_PATH)

    assert_equal CANONICAL_KEYS, contract.dig("text", "canonicalKeys")
    assert_equal ["address"], contract.dig("text", "derivedKeys")
    assert_equal 19, contract.dig("text", "logicalFrameCount")
    assert_equal "TextFrame", contract.dig("text", "propertyVersionRepresentation")
    assert_equal "station_name_suffix", contract.dig("text", "linkedDecorations", 0, "name")
  end

  def test_contract_keeps_four_photo_slots_and_classifies_fixed_rasters
    contract = read_json(CONTRACT_PATH)

    assert_equal %w[img_living img_bathroom img_powderroom img_kitchen],
      contract.dig("images", "replaceableTargets")
    assert_equal 3, contract.dig("images", "fixedRasterCount")
    assert_equal "authored_fixed_decoration", contract.dig("images", "fixedRasters", 0, "classification")
  end

  def test_contract_keeps_explicit_plan_bounds_and_cleanup_semantics
    contract = read_json(CONTRACT_PATH)
    plan = contract.fetch("plan")

    assert_equal "__plan_bounds_debug__", plan.fetch("boundsLayer")
    assert_equal "plan", plan.fetch("slotName")
    assert_equal [646.0, -25.0, 797.0, -339.0], plan.fetch("geometricBounds")
    assert_equal 151.0, plan.fetch("width")
    assert_equal 314.0, plan.fetch("height")
    assert_equal "図面", plan.fetch("cleanupLayer")
    assert_equal "exterior_connected_white_only", plan.dig("rasterPreprocess", "mode")
    assert_equal true, plan.dig("rasterPreprocess", "preserveEnclosedWhite")
  end

  def test_library_slot_contract_is_explicitly_not_applicable
    contract = read_json(CONTRACT_PATH)

    assert_equal "not_applicable", contract.dig("librarySlot", "status")
    assert_equal [], contract.dig("librarySlot", "detectedLayers")
  end

  private

  def read_json(path)
    JSON.parse(File.read(path))
  end
end
