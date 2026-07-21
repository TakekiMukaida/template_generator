# frozen_string_literal: true

require "digest"
require "json"
require "minitest/autorun"

class Normal02202607221ReleaseContractTest < Minitest::Test
  ROOT = File.expand_path("..", __dir__)
  SOURCE_DIR = File.join(ROOT, "templates", "normal-03-v1", "2026.07.20.4")
  BUNDLE_DIR = File.join(ROOT, "templates", "normal-02", "2026.07.22.1")
  SOURCE_AI_SHA256 = "2064ab83f1895388d853095c2c8989ceed2eacf388440bcf65025648c0086b3f"
  SOURCE_COMMIT = "1ff49ecd5e22052fe5bf49d1ad5ecdd1533b499b"

  def test_reuses_the_verified_source_ai_without_mutating_the_predecessor
    assert_equal SOURCE_AI_SHA256, Digest::SHA256.file(File.join(SOURCE_DIR, "base_templete.ai")).hexdigest
    assert_equal SOURCE_AI_SHA256, Digest::SHA256.file(File.join(BUNDLE_DIR, "base_templete.ai")).hexdigest
  end

  def test_runtime_anchored_fields_do_not_preserve_source_frame_placement
    items = read_json(File.join(BUNDLE_DIR, "text_layout_policy.config.json")).fetch("items")

    %w[room_name point1 room_size].each do |name|
      assert_equal false, items.dig(name, "preserveSourceFramePlacement"), name
      assert_equal true, items.dig(name, "fitToLogicalBounds"), name
      assert_equal true, items.dig(name, "validateToLogicalBounds"), name
    end
  end

  def test_manifest_points_to_the_committed_canonical_assets
    manifest = read_json(File.join(BUNDLE_DIR, "manifest.json"))

    assert_equal "normal-02", manifest.fetch("templateId")
    assert_equal "2026.07.22.1", manifest.fetch("version")
    assert_equal SOURCE_COMMIT, manifest.fetch("sourceCommit")
    assert_equal SOURCE_AI_SHA256, manifest.dig("files", "base_templete.ai")
  end

  private

  def read_json(path)
    JSON.parse(File.read(path))
  end
end
