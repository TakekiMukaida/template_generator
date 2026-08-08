# frozen_string_literal: true

require "digest"
require "json"
require "minitest/autorun"

class Normal01V315Point3PlacementTest < Minitest::Test
  ROOT = File.expand_path("..", __dir__)
  VERSION = "2026.08.08.3"
  PREDECESSOR_VERSION = "2026.08.08.2"
  BUNDLE_DIR = File.join(ROOT, "templates", "normal-01", VERSION)
  EXPECTED_AI_SHA256 =
    "f8f7f304640714480d71f6f3ace88228ca8f67623c1eb6e0e491236e569fe215"

  def test_point3_uses_its_logical_bound_for_placement_and_validation
    manifest = read_json("manifest.json")
    provenance = read_json("provenance.json")
    point3 = read_json("text_layout_policy.config.json").dig(
      "items", "point3",
    )

    assert_equal VERSION, manifest.fetch("version")
    assert_equal PREDECESSOR_VERSION, provenance.fetch("predecessorVersion")
    assert_equal false, point3.fetch("preserveSourceFramePlacement")
    assert_equal 6, point3.fetch("minSize")
    assert_equal "use_point3_logical_bound_for_runtime_placement",
                 provenance.dig("transformation", "kind")
    assert_equal false, manifest.fetch("sharedRuntimeChanged")
  end

  def test_ai_is_byte_identical_to_the_lightweight_predecessor
    ai_path = File.join(BUNDLE_DIR, "base_templete.ai")
    predecessor_path = File.join(
      ROOT,
      "templates/normal-01",
      PREDECESSOR_VERSION,
      "base_templete.ai",
    )

    assert_equal EXPECTED_AI_SHA256, Digest::SHA256.file(ai_path).hexdigest
    assert_equal Digest::SHA256.file(predecessor_path).hexdigest,
                 Digest::SHA256.file(ai_path).hexdigest
    assert_operator File.size(ai_path), :<=, 20 * 1024 * 1024
  end

  def test_manifest_hashes_match_every_declared_source_file
    manifest = read_json("manifest.json")

    manifest.fetch("files").merge(manifest.fetch("sidecarFiles")).each do |path, sha256|
      assert_equal sha256, Digest::SHA256.file(File.join(BUNDLE_DIR, path)).hexdigest, path
    end
  end

  private

  def read_json(filename)
    JSON.parse(File.read(File.join(BUNDLE_DIR, filename)))
  end
end
