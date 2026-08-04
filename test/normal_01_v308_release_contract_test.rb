# frozen_string_literal: true

require "digest"
require "json"
require "minitest/autorun"

class Normal01V308ReleaseContractTest < Minitest::Test
  ROOT = File.expand_path("..", __dir__)
  VERSION = "2026.08.04.1"
  PREDECESSOR_VERSION = "2026.07.31.1"
  BUNDLE_DIR = File.join(ROOT, "templates", "normal-01", VERSION)
  PREDECESSOR_DIR = File.join(
    ROOT,
    "templates",
    "normal-01",
    PREDECESSOR_VERSION,
  )
  RUNTIME_COMMIT = "427e061e3f2c34cf07fe2d693c2d40b0da69f6e3"
  SOURCE_COMMIT = "ba3b4442498946b97669c632a5a2f90d49d67a3b"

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
    assert_equal false, manifest.fetch("sharedRuntimeChanged")
  end

  def test_qr_and_band_override_are_enabled_without_changing_the_ai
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
    assert_equal true, manifest.dig("capabilities", "qr")
    assert_equal true, contract.dig("optionalCapabilities", "qr")
  end

  def test_only_qr_capability_changes_in_the_canonical_contract
    predecessor_contract = read_predecessor_json(
      "canonical_render_contract.json",
    )
    expected_contract = JSON.parse(JSON.generate(predecessor_contract))
    expected_contract.fetch("optionalCapabilities")["qr"] = true

    assert_equal expected_contract, read_json("canonical_render_contract.json")
  end

  def test_unchanged_source_assets_match_the_predecessor
    unchanged_files = %w[
      base_templete.ai
      bounds_display_contract.json
      equipment-audit.config.json
      equipment_slot_contract.json
      fixed_equipment_layer_contract.json
      font-audit.config.json
      image_replace.config.json
      property-version-audit.config.json
      property_type_typography_contract.json
      property_version_slot_contract.json
      strict-audit.config.json
      text_layout_policy.config.json
      thumbnail.jpg
    ]

    unchanged_files.each do |filename|
      current_sha256 = Digest::SHA256.file(
        File.join(BUNDLE_DIR, filename),
      ).hexdigest
      predecessor_sha256 = Digest::SHA256.file(
        File.join(PREDECESSOR_DIR, filename),
      ).hexdigest
      assert_equal predecessor_sha256, current_sha256, filename
    end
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

  def test_provenance_records_the_qr_regression_cause
    provenance = read_json("provenance.json")
    transformation = provenance.fetch("transformation")

    assert_equal PREDECESSOR_VERSION, provenance.fetch("predecessorVersion")
    assert_equal true, provenance.fetch("sourceAiUnchanged")
    assert_equal "restore_qr_capability_without_ai_change",
                 transformation.fetch("kind")
    assert_equal true, transformation.fetch("bandOverride")
    assert_equal true, transformation.fetch("qr")
    assert_includes transformation.fetch("regressionCause"),
                    PREDECESSOR_VERSION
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

  def read_predecessor_json(filename)
    JSON.parse(File.read(File.join(PREDECESSOR_DIR, filename)))
  end
end
