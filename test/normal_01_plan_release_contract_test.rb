# frozen_string_literal: true

require "digest"
require "json"
require "minitest/autorun"

class Normal01PlanReleaseContractTest < Minitest::Test
  ROOT = File.expand_path("..", __dir__)
  VERSION = "2026.07.18.2"
  BUNDLE_DIR = File.join(ROOT, "templates", "normal-01", VERSION)
  FIXTURE_DIR = File.join(ROOT, "fixtures", "normal_01", "plan_exterior_transparent")
  REQUIRED_ASSETS = %w[
    base_templete.ai
    text_layout_policy.config.json
    image_replace.config.json
    thumbnail.jpg
  ].freeze

  def test_new_bundle_is_immutable_version_2026_07_18_2
    manifest = read_json(File.join(BUNDLE_DIR, "manifest.json"))

    assert_equal "normal-01", manifest.fetch("templateId")
    assert_equal VERSION, manifest.fetch("version")
    assert_equal "2026.07.18.1", manifest.fetch("sourceVersion")
    assert_equal "illustrator_built", manifest.fetch("buildStatus")
    assert_equal false, manifest.fetch("releaseApproved")
    assert_equal false, manifest.fetch("userVisualReviewApproved")
  end

  def test_manifest_hashes_cover_every_release_asset
    manifest = read_json(File.join(BUNDLE_DIR, "manifest.json"))

    assert_equal REQUIRED_ASSETS.sort, manifest.fetch("files").keys.sort
    REQUIRED_ASSETS.each do |filename|
      path = File.join(BUNDLE_DIR, filename)
      assert File.file?(path), path
      assert_equal Digest::SHA256.file(path).hexdigest, manifest.dig("files", filename), filename
    end
  end

  def test_base_ai_uses_the_canonical_plan_layer_and_keeps_the_guide_geometry
    contract = read_json(File.join(FIXTURE_DIR, "base_ai_plan_contract.json"))
    layer_names = contract.fetch("layers").map { |layer| layer.fetch("name") }
    guide = contract.fetch("planGuide")

    assert_equal Digest::SHA256.file(File.join(BUNDLE_DIR, "base_templete.ai")).hexdigest,
      contract.fetch("baseAiSha256")
    assert_includes layer_names, "図面"
    refute_includes layer_names, "間取り"
    assert_equal "plan", guide.fetch("name")
    assert_equal "__plan_bounds_debug__", guide.fetch("layer")
    assert_in_delta 151.0, guide.fetch("width"), 0.001
    assert_in_delta 314.0, guide.fetch("height"), 0.001
    assert_equal [646.0, -25.0, 797.0, -339.0], guide.fetch("geometricBounds")
  end

  def test_plan_layer_preserves_the_authored_notice
    contract = read_json(File.join(FIXTURE_DIR, "base_ai_plan_contract.json"))

    assert contract.fetch("planLayerText").any? { |text|
      text.include?("※図面と現況が相違する場合は現況を優先致します。")
    }
  end

  def test_transparent_plan_fixture_is_bound_to_verified_alpha_statistics
    fixture_manifest = read_json(File.join(FIXTURE_DIR, "manifest.json"))
    fixture_path = File.join(FIXTURE_DIR, fixture_manifest.fetch("file"))

    assert File.file?(fixture_path), fixture_path
    assert_equal "PNG", fixture_manifest.fetch("format")
    assert_equal [3816, 6021], fixture_manifest.fetch("dimensions")
    assert_equal "exterior_connected_white_only", fixture_manifest.fetch("transparencyRule")
    assert_operator fixture_manifest.fetch("fullyTransparentPixels"), :>, 0
    assert_operator fixture_manifest.fetch("fullyOpaqueWhitePixels"), :>, 0
    assert_equal Digest::SHA256.file(fixture_path).hexdigest, fixture_manifest.fetch("sha256")
  end

  private

  def read_json(path)
    JSON.parse(File.read(path))
  end
end
