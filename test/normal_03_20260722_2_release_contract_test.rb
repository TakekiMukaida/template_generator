# frozen_string_literal: true

require "digest"
require "json"
require "minitest/autorun"

class Normal03202607222ReleaseContractTest < Minitest::Test
  ROOT = File.expand_path("..", __dir__)
  BUNDLE_DIR = File.join(ROOT, "templates", "normal-03-v1", "2026.07.22.2")
  SOURCE_AI_SHA256 = "9abea081cbb4a68f889ffc46c38147d1e0da3590ddaef623865614ad792e1d99"
  SOURCE_COMMIT = "1f7630e091c27a5b358028dd435e2089990a0a0c"

  def test_reuses_the_verified_source_ai_without_mutation
    assert_equal SOURCE_AI_SHA256,
      Digest::SHA256.file(File.join(BUNDLE_DIR, "base_templete.ai")).hexdigest
  end

  def test_only_failed_runtime_anchored_fields_use_logical_placement
    items = read_json(File.join(BUNDLE_DIR, "text_layout_policy.config.json")).fetch("items")

    %w[room_name room_size point1].each do |name|
      assert_equal false, items.dig(name, "preserveSourceFramePlacement"), name
      assert_equal true, items.dig(name, "fitToLogicalBounds"), name
      assert_equal true, items.dig(name, "validateToLogicalBounds"), name
    end
  end

  def test_release_notes_keep_the_candidate_inactive_until_vm_validation
    notes = File.read(File.join(BUNDLE_DIR, "release-notes.md"))

    assert_includes notes, "2026.07.22.2"
    assert_includes notes, "releaseReady=false"
    assert_includes notes, "VM validation pending"
  end

  def test_manifest_points_to_the_committed_assets_and_blocks_release
    manifest = read_json(File.join(BUNDLE_DIR, "manifest.json"))
    tracked_files = manifest.fetch("files").merge(manifest.fetch("sidecarFiles"))

    assert_equal "normal-03-v1", manifest.fetch("templateId")
    assert_equal "2026.07.22.2", manifest.fetch("version")
    assert_equal SOURCE_COMMIT, manifest.fetch("sourceCommit")
    assert_equal SOURCE_AI_SHA256, tracked_files.fetch("base_templete.ai")
    assert_equal false, manifest.fetch("releaseEligibility")
    assert_equal false, manifest.fetch("releaseReady")

    tracked_files.each do |filename, sha256|
      assert_equal sha256, Digest::SHA256.file(File.join(BUNDLE_DIR, filename)).hexdigest
    end
  end

  private

  def read_json(path)
    JSON.parse(File.read(path))
  end
end
