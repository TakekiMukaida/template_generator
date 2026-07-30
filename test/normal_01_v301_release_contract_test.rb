# frozen_string_literal: true

require "digest"
require "json"
require "minitest/autorun"

class Normal01V301ReleaseContractTest < Minitest::Test
  ROOT = File.expand_path("..", __dir__)
  VERSION = "2026.07.30.1"
  PREDECESSOR_VERSION = "2026.07.29.2"
  BUNDLE_DIR = File.join(ROOT, "templates", "normal-01", VERSION)
  PREDECESSOR_DIR = File.join(ROOT, "templates", "normal-01", PREDECESSOR_VERSION)
  SOURCE_AI_SHA256 = "2d002285cc6df014d62d65d3d0e246a8e5388563228e790b3d2b2e5fcd647f39"
  RUNTIME_COMMIT = "05eb8fbd07c93f6ed065a64f48a86d00daadef5b"
  SOURCE_COMMIT = "135add7d03f954216bc48079d33277b1138a0e99"

  def test_release_identity_and_runtime_are_pinned
    manifest = read_json("manifest.json")

    assert_equal "normal-01", manifest.fetch("templateId")
    assert_equal "normal-01", manifest.fetch("runtimeTemplateKey")
    assert_equal VERSION, manifest.fetch("version")
    assert_equal SOURCE_AI_SHA256, manifest.fetch("sourceAiSha256")
    assert_equal RUNTIME_COMMIT, manifest.fetch("runtimeCommit")
    assert_equal SOURCE_COMMIT, manifest.fetch("sourceCommit")
    assert_equal false, manifest.fetch("sourceCommitPending")
    assert_equal "strict-named-contract-v1", manifest.dig("capabilities", "runtimeProfile")
    assert_equal "named-contract-v2", manifest.fetch("exporterProfile")
    assert_equal false, manifest.fetch("releaseReady")
    assert_equal false, manifest.fetch("releaseApproved")
    assert_equal false, manifest.fetch("activationPerformed")
    assert_equal false, manifest.fetch("uploaded")
  end

  def test_ai_is_byte_identical_to_predecessor
    current_ai = File.join(BUNDLE_DIR, "base_templete.ai")
    predecessor_ai = File.join(PREDECESSOR_DIR, "base_templete.ai")

    assert_equal SOURCE_AI_SHA256, Digest::SHA256.file(current_ai).hexdigest
    assert_equal SOURCE_AI_SHA256, Digest::SHA256.file(predecessor_ai).hexdigest
    assert_equal File.binread(predecessor_ai), File.binread(current_ai)
  end

  def test_completion_status_is_joined_below_completion_date
    contract = read_json("canonical_render_contract.json")
    binding = contract.dig("derivedBindings", "completionStatusDisplay")

    assert_equal "completion_date", binding.fetch("target")
    assert_equal ["completion_date", "is_it_done"], binding.fetch("sources")
    assert_equal "join_nonempty", binding.fetch("operation")
    assert_equal "\n", binding.fetch("separator")
  end

  def test_property_address_uses_opt_in_overview_contract
    contract = read_json("canonical_render_contract.json")

    assert_equal(
      {
        "kind" => "property_path",
        "sourcePath" => "property.address",
        "target" => "address",
        "operation" => "japaneseAddressOverview",
      },
      contract.dig("templateDerivedFields", "address"),
    )
  end

  def test_pickup_points_preserve_source_frame_placement
    policy = read_json("text_layout_policy.config.json")

    %w[point1 point2 point3].each do |name|
      assert_equal true, policy.dig("items", name, "preserveSourceFramePlacement"), name
    end
  end

  def test_optional_asset_cleanup_remains_opted_in
    contract = read_json("canonical_render_contract.json")

    assert_equal(
      "remove-matched-item",
      contract.dig("photoSlots", "missingAssetPolicy"),
    )
    assert_equal(
      "cleanup-source",
      contract.dig("plan", "missingAssetPolicy"),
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
      equipment_audit.json
      metadata.json
      property_version_audit.json
      strict_audit.json
      text_bounds.json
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
