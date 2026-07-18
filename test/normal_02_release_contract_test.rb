# frozen_string_literal: true

require "digest"
require "json"
require "minitest/autorun"

class Normal02ReleaseContractTest < Minitest::Test
  ROOT = File.expand_path("..", __dir__)
  VERSION = "2026.07.18.1"
  BUNDLE_DIR = File.join(ROOT, "templates", "normal-02", VERSION)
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
  REQUIRED_FILES = %w[
    base_templete.ai
    text_layout_policy.config.json
    image_replace.config.json
    thumbnail.jpg
    manifest.json
  ].freeze
  ASSET_ROLES = {
    "base_templete.ai" => "illustratorSource",
    "text_layout_policy.config.json" => "textLayoutPolicy",
    "image_replace.config.json" => "imageReplacementPolicy",
    "thumbnail.jpg" => "thumbnail",
  }.freeze

  def test_bundle_has_only_canonical_source_assets
    REQUIRED_FILES.each do |filename|
      path = File.join(BUNDLE_DIR, filename)
      assert File.file?(path), "missing #{path}"
      assert_operator File.size(path), :>, 0
    end

    generated_files = %w[
      adjusted_text_bounds.json
      base_text_bounds.json
      base_templete_text_frame_metadata.json
    ]
    generated_files.each do |filename|
      refute File.exist?(File.join(BUNDLE_DIR, filename)), filename
    end
  end

  def test_policy_declares_exactly_the_18_canonical_keys
    policy = read_json("text_layout_policy.config.json")

    assert_equal CANONICAL_KEYS.sort, policy.fetch("items").keys.sort
    policy.fetch("items").each_value do |item|
      refute item.key?("preserveUnchangedSourceFrame")
    end
  end

  def test_composites_are_declared_by_canonical_structure
    policy = read_json("text_layout_policy.config.json")
    rules = policy.fetch("templateDisplayRules")

    assert_join_rule(rules, "completion_date", %w[completion_date is_it_done], "")
    assert_join_rule(rules, "point2", %w[point2 point3], "・")
    assert_join_rule(rules, "railway", %w[railway line], "")
    point2_rule = rules.find { |rule| rule["target"] == "point2" }
    assert_equal true, point2_rule.fetch("omitEmptySources")
    rules.reject { |rule| rule["target"] == "point2" }.each do |rule|
      refute rule.key?("omitEmptySources")
    end
  end

  def test_life_information_preserves_separate_name_and_distance_frames
    items = read_json("text_layout_policy.config.json").fetch("items")
    name_policy = items.fetch("life_information_name")
    distance_policy = items.fetch("life_information_distance")
    pair = name_policy.fetch("combinedLinePair")

    assert_equal "life_information_distance", pair.fetch("partner")
    assert_equal true, pair.fetch("preserveSeparateFrames")
    assert_equal "LEFT", name_policy.fetch("horizontalAlign")
    assert_equal "RIGHT", distance_policy.fetch("horizontalAlign")
    assert_equal 6, name_policy.fetch("maxLines")
    assert_equal 6, distance_policy.fetch("maxLines")
  end

  def test_numeric_patterns_preserve_source_run_styles
    items = read_json("text_layout_policy.config.json").fetch("items")

    assert_equal true,
      items.dig("walking_time", "templateValuePattern", "preserveSourceNumericStyle")
    assert_equal true,
      items.dig("room_size", "templateValuePattern", "preserveSourceNumericStyle")
    assert_equal 0, items.fetch("walking_time").fetch("multiCharacterTracking")
  end

  def test_manifest_is_bound_to_assets_and_waits_for_visual_approval
    manifest = read_json("manifest.json")

    assert_equal 2, manifest.fetch("schemaVersion")
    assert_equal "normal-02", manifest.fetch("templateId")
    assert_equal VERSION, manifest.fetch("version")
    assert_equal 18, manifest.fetch("canonicalTextFrameCount")
    assert_equal false, manifest.fetch("releaseApproved")
    assert_equal false, manifest.fetch("userVisualReviewApproved")
    assert_match(/\A[0-9a-f]{40}\z/, manifest.fetch("sourceCommit"))
    refute manifest.key?("files")
    refute manifest.key?("sidecarFiles")

    assets = manifest.fetch("assets")
    assert_equal ASSET_ROLES.keys.sort, assets.map { |asset| asset.fetch("path") }.sort
    assert_equal ASSET_ROLES, assets.to_h { |asset| [asset.fetch("path"), asset.fetch("role")] }
    assets.each do |asset|
      filename = asset.fetch("path")
      path = File.join(BUNDLE_DIR, filename)
      assert_equal asset.fetch("sha256"), Digest::SHA256.file(path).hexdigest, filename
    end

    actual_source_files = Dir.children(BUNDLE_DIR).reject { |name| name == "manifest.json" }
    assert_equal assets.map { |asset| asset.fetch("path") }.sort, actual_source_files.sort
    assert_equal false, manifest.dig("capabilities", "equipmentIcons", "enabled")
    assert_operator manifest.dig("capabilities", "equipmentIcons", "disabledReason").length,
      :>, 0
    refute assets.any? { |asset| asset.fetch("role") == "equipmentProfile" }
  end

  private

  def read_json(filename)
    JSON.parse(File.read(File.join(BUNDLE_DIR, filename)))
  end

  def assert_join_rule(rules, target, sources, separator)
    rule = rules.find do |entry|
      entry["type"] == "joinDisplayText" && entry["target"] == target
    end

    refute_nil rule, target
    assert_equal sources, rule.fetch("sources")
    assert_equal separator, rule.fetch("separator")
    assert_equal true, rule.fetch("clearConsumedSources")
  end
end
