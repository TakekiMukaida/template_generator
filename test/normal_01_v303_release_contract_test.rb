# frozen_string_literal: true

require "digest"
require "json"
require "minitest/autorun"

class Normal01V303ReleaseContractTest < Minitest::Test
  ROOT = File.expand_path("..", __dir__)
  VERSION = "2026.07.30.3"
  PREDECESSOR_VERSION = "2026.07.30.2"
  BUNDLE_DIR = File.join(ROOT, "templates", "normal-01", VERSION)
  PREDECESSOR_DIR = File.join(ROOT, "templates", "normal-01", PREDECESSOR_VERSION)
  RUNTIME_COMMIT = "05eb8fbd07c93f6ed065a64f48a86d00daadef5b"
  SOURCE_COMMIT = "8360a89424636a69265a2d25a255968d291ec09c"

  def test_release_identity_and_runtime_are_pinned
    manifest = read_json("manifest.json")

    assert_equal "normal-01", manifest.fetch("templateId")
    assert_equal VERSION, manifest.fetch("version")
    assert_equal RUNTIME_COMMIT, manifest.fetch("runtimeCommit")
    assert_equal SOURCE_COMMIT, manifest.fetch("sourceCommit")
    assert_equal false, manifest.fetch("sourceCommitPending")
    assert_equal false, manifest.fetch("releaseReady")
    assert_equal false, manifest.fetch("releaseApproved")
    assert_equal false, manifest.fetch("activationPerformed")
    assert_equal false, manifest.fetch("uploaded")
  end

  def test_property_type_frame_is_made_print_visible
    manifest = read_json("manifest.json")
    provenance = read_json("provenance.json")
    current_ai = File.join(BUNDLE_DIR, "base_templete.ai")
    predecessor_ai = File.join(PREDECESSOR_DIR, "base_templete.ai")
    current_sha256 = Digest::SHA256.file(current_ai).hexdigest

    refute_equal Digest::SHA256.file(predecessor_ai).hexdigest, current_sha256
    assert_equal current_sha256, manifest.fetch("sourceAiSha256")
    assert_equal current_sha256, manifest.dig("files", "base_templete.ai")
    assert_equal "property_type", provenance.dig("transformation", "targetTextFrame")
    assert_equal 0, provenance.dig("transformation", "originalOpacity")
    assert_equal 100, provenance.dig("transformation", "finalOpacity")
    assert_equal(
      "背景/property_type__renovation_outline",
      provenance.dig("transformation", "removedGroupPath"),
    )
  end

  def test_manifest_hashes_match_source_authored_files
    manifest = read_json("manifest.json")
    declared_files = manifest.fetch("files").merge(manifest.fetch("sidecarFiles"))

    declared_files.each do |relative_path, expected_sha256|
      actual_sha256 = Digest::SHA256.file(File.join(BUNDLE_DIR, relative_path)).hexdigest
      assert_equal expected_sha256, actual_sha256, relative_path
    end
  end

  def test_source_bundle_does_not_contain_vm_derived_files
    forbidden_files = %w[
      adjusted_text_bounds.json
      base_templete_text_frame_metadata.json
      base_text_bounds.json
      inspection.json
    ]

    forbidden_files.each do |filename|
      refute File.exist?(File.join(BUNDLE_DIR, filename)), filename
    end
  end

  private

  def read_json(filename)
    JSON.parse(File.read(File.join(BUNDLE_DIR, filename)))
  end
end
