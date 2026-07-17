# frozen_string_literal: true

require "json"
require "minitest/autorun"

class Normal01ReleaseContractTest < Minitest::Test
  ROOT = File.expand_path("..", __dir__)
  VERSION = "2026.07.18.1"
  BUNDLE_DIR = File.join(ROOT, "templates", "normal-01", VERSION)
  WORK_DIR = File.join(ROOT, "work", "normal-01", VERSION)
  REQUIRED_ASSETS = %w[
    base_templete.ai
    text_layout_policy.config.json
    image_replace.config.json
    thumbnail.jpg
    manifest.json
  ].freeze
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
  LEGACY_KEYS = %w[
    address
    completion_date_and_is_it_done
    railway_and_line
    station_name_with_brackets
    room_type_suffix
  ].freeze

  def test_required_assets_exist_in_new_version
    missing = REQUIRED_ASSETS.reject { |filename| File.file?(File.join(BUNDLE_DIR, filename)) }

    assert_empty missing
  end

  def test_layout_policy_uses_only_the_demo_standard_canonical_keys
    policy = read_json(File.join(BUNDLE_DIR, "text_layout_policy.config.json"))
    item_keys = policy.fetch("items").keys

    assert_equal CANONICAL_KEYS.sort, item_keys.sort
    assert_empty item_keys & LEGACY_KEYS
  end

  def test_image_config_has_exactly_four_replaceable_photo_slots
    config = read_json(File.join(BUNDLE_DIR, "image_replace.config.json"))
    rules = config.fetch("rules")

    assert_equal 4, rules.length
    assert_equal %w[bathroom kitchen living powderroom], rules.map { |rule|
      rule.fetch("to").split("/").last.delete_suffix(".jpg")
    }.sort
  end

  def test_variable_display_parts_use_the_normal_03_structural_pattern
    policy = read_json(File.join(BUNDLE_DIR, "text_layout_policy.config.json")).fetch("items")

    assert_equal({
      "numericOnly" => true,
      "prefix" => "徒歩",
      "suffix" => "分",
      "preserveSourceNumericStyle" => true,
    }, policy.fetch("walking_time").fetch("templateValuePattern"))
    assert_equal "「", policy.dig("station_name", "templateValuePattern", "prefix")
    assert_equal "」", policy.dig("station_name", "templateValuePattern", "suffix")
    assert_equal "■ ", policy.dig("point2", "templateValuePattern", "prefix")
    assert_equal "■ ", policy.dig("point3", "templateValuePattern", "prefix")
    assert_equal true, policy.dig("room_size", "templateValuePattern", "numericOnly")
    assert_equal true, policy.dig("room_type", "preserveSourceTextRuns")
    assert_equal true, policy.dig("room_type", "preserveSourceCharacterTransforms")
    %w[completion_date point1 room_name].each do |name|
      assert_equal true, policy.dig(name, "reuseSourceFrame")
      assert_equal true, policy.dig(name, "preserveSourceFramePlacement")
    end
  end

  def test_access_route_is_two_contiguous_structural_frames
    config = read_json(File.join(WORK_DIR, "input", "patch.config.json"))
    slots = config.fetch("textSlots").to_h { |slot| [slot.fetch("name"), slot] }
    policy = read_json(File.join(BUNDLE_DIR, "text_layout_policy.config.json")).fetch("items")

    assert_in_delta slots.fetch("railway").fetch("right"), slots.fetch("line").fetch("left"), 0.001
    assert_equal "RIGHT", policy.dig("railway", "horizontalAlign")
    assert_equal "LEFT", policy.dig("line", "horizontalAlign")
    assert_equal "access_route_pair", policy.dig("railway", "sharedFontGroup")
    assert_equal "access_route_pair", policy.dig("line", "sharedFontGroup")
  end

  def test_policy_never_requests_unchanged_text_equality_reuse
    policy = read_json(File.join(BUNDLE_DIR, "text_layout_policy.config.json"))

    policy.fetch("items").each_value do |item|
      assert_nil item["preserveUnchangedSourceFrame"]
      assert_nil item["preserveSourceLeaderFillers"]
    end
  end

  def test_canonical_fixtures_are_actual_resolver_outputs
    fixture_paths = Dir.glob(File.join(WORK_DIR, "output", "canonical", "*.json")).sort
    provenance = read_json(File.join(WORK_DIR, "output", "resolver-provenance.json"))

    assert_equal 4, fixture_paths.length
    assert_equal 4, provenance.fetch("fixtures").length
    refute_empty provenance.fetch("residentialFlyerCommit")
    refute_empty provenance.fetch("resolverSha256")

    fixture_paths.each do |path|
      payload = read_json(path)
      assert_equal %w[displayRunsMap displayTextMap layoutDirectives], payload.keys.sort, path
      assert_equal CANONICAL_KEYS.sort, payload.fetch("displayTextMap").keys.sort, path
      assert_empty payload.fetch("displayTextMap").keys & LEGACY_KEYS, path
    end
  end

  def test_manifest_is_explicitly_not_a_release_approval
    manifest = read_json(File.join(BUNDLE_DIR, "manifest.json"))

    assert_equal "normal-01", manifest.fetch("templateId")
    assert_equal VERSION, manifest.fetch("version")
    assert_equal "illustrator_built_uncommitted", manifest.fetch("buildStatus")
    assert_equal false, manifest.fetch("releaseApproved")
    assert_equal false, manifest.fetch("userVisualReviewApproved")
  end

  def test_runtime_report_separates_static_preflight_from_illustrator_finalization
    report = read_json(File.join(WORK_DIR, "output", "qa", "runtime-validation.json"))
    gate1 = report.fetch("gates").find { |gate| gate.fetch("id") == 1 }
    gate2 = report.fetch("gates").find { |gate| gate.fetch("id") == 2 }

    assert_equal "ILLUSTRATOR_READY", report.fetch("overallStatus")
    assert_equal "pass", gate1.fetch("preflightStatus")
    assert_equal "pending", gate1.fetch("finalStatus")
    assert_equal "pass", gate2.fetch("status")
    assert_equal false, report.fetch("forbiddenActionsConfirmed").fetch("illustratorInvoked")
  end

  private

  def read_json(path)
    JSON.parse(File.read(path))
  end
end
