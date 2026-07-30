# frozen_string_literal: true

require "digest"
require "json"
require "minitest/autorun"

class Normal01V307ReleaseContractTest < Minitest::Test
  ROOT = File.expand_path("..", __dir__)
  VERSION = "2026.07.31.1"
  PREDECESSOR_VERSION = "2026.07.30.6"
  BUNDLE_DIR = File.join(ROOT, "templates", "normal-01", VERSION)
  PREDECESSOR_DIR = File.join(
    ROOT,
    "templates",
    "normal-01",
    PREDECESSOR_VERSION,
  )
  RUNTIME_COMMIT = "972f92308047d710f9bd5177b26145d2f2467fe4"
  SOURCE_COMMIT = "9f9cc8ac5356dc6add13af932a3d7acb99cb3dc6"

  def test_release_identity_is_unpublished_and_source_commit_pending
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
    assert_equal true, manifest.fetch("sharedRuntimeChanged")
  end

  def test_band_override_is_enabled_without_changing_the_ai
    manifest = read_json("manifest.json")
    contract = read_json("canonical_render_contract.json")
    current_ai = File.join(BUNDLE_DIR, "base_templete.ai")
    predecessor_ai = File.join(PREDECESSOR_DIR, "base_templete.ai")
    current_sha256 = Digest::SHA256.file(current_ai).hexdigest

    assert_equal Digest::SHA256.file(predecessor_ai).hexdigest, current_sha256
    assert_equal current_sha256, manifest.fetch("sourceAiSha256")
    assert_equal current_sha256, manifest.dig("files", "base_templete.ai")
    assert_equal true, manifest.dig("capabilities", "bandOverride")
    assert_equal true, contract.dig("optionalCapabilities", "bandOverride")
    assert_equal false, manifest.dig("capabilities", "qr")
    assert_equal false, contract.dig("optionalCapabilities", "qr")
  end

  def test_manifest_hashes_match_source_authored_files
    manifest = read_json("manifest.json")
    declared_files = manifest.fetch("files").merge(
      manifest.fetch("sidecarFiles"),
    )

    declared_files.each do |relative_path, expected_sha256|
      actual_sha256 = Digest::SHA256.file(
        File.join(BUNDLE_DIR, relative_path),
      ).hexdigest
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
