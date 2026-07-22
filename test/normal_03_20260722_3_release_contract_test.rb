# frozen_string_literal: true

require "digest"
require "json"
require "minitest/autorun"

class Normal03202607223ReleaseContractTest < Minitest::Test
  ROOT = File.expand_path("..", __dir__)
  SOURCE_BUNDLE_DIR = File.join(ROOT, "templates", "normal-03-v1", "2026.07.22.2")
  BUNDLE_DIR = File.join(ROOT, "templates", "normal-03-v1", "2026.07.22.3")
  SOURCE_AI_SHA256 = "9abea081cbb4a68f889ffc46c38147d1e0da3590ddaef623865614ad792e1d99"
  SOURCE_COMMIT = "eea7a1515a3b367d027904960e2ecf4c7402aa86"

  def test_reuses_the_verified_source_ai_without_mutation
    assert_equal SOURCE_AI_SHA256,
      Digest::SHA256.file(File.join(BUNDLE_DIR, "base_templete.ai")).hexdigest
  end

  def test_preserves_the_full_source_for_all_property_photos
    source_config = read_json(File.join(SOURCE_BUNDLE_DIR, "image_replace.config.json"))
    config = read_json(File.join(BUNDLE_DIR, "image_replace.config.json"))

    assert_equal 4, config.fetch("rules").length
    config.fetch("rules").each do |rule|
      preprocess = rule.fetch("preprocess")
      assert_equal true, preprocess.fetch("preserveFullSource")
      refute preprocess.key?("fullSourcePlacement")
    end
    refute source_config.dig("rules", 0, "preprocess").key?("preserveFullSource")
  end

  def test_manifest_points_to_the_immutable_candidate_and_blocks_release
    manifest = read_json(File.join(BUNDLE_DIR, "manifest.json"))
    tracked_files = manifest.fetch("files").merge(manifest.fetch("sidecarFiles"))

    assert_equal "normal-03-v1", manifest.fetch("templateId")
    assert_equal "2026.07.22.3", manifest.fetch("version")
    assert_equal "2026.07.22.2", manifest.fetch("sourceVersion")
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
