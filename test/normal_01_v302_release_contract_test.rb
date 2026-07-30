# frozen_string_literal: true

require "digest"
require "json"
require "minitest/autorun"

class Normal01V302ReleaseContractTest < Minitest::Test
  ROOT = File.expand_path("..", __dir__)
  VERSION = "2026.07.30.2"
  PREDECESSOR_VERSION = "2026.07.30.1"
  BUNDLE_DIR = File.join(ROOT, "templates", "normal-01", VERSION)
  PREDECESSOR_DIR = File.join(ROOT, "templates", "normal-01", PREDECESSOR_VERSION)
  RUNTIME_COMMIT = "05eb8fbd07c93f6ed065a64f48a86d00daadef5b"
  SOURCE_COMMIT = "80279e9dec0177c9d5ac86b00d53d6313e013efc"

  def test_release_identity_and_runtime_are_pinned
    manifest = read_json("manifest.json")

    assert_equal "normal-01", manifest.fetch("templateId")
    assert_equal "normal-01", manifest.fetch("runtimeTemplateKey")
    assert_equal VERSION, manifest.fetch("version")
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

  def test_ai_removes_the_stale_property_type_outline
    manifest = read_json("manifest.json")
    provenance = read_json("provenance.json")
    current_ai = File.join(BUNDLE_DIR, "base_templete.ai")
    predecessor_ai = File.join(PREDECESSOR_DIR, "base_templete.ai")
    current_sha256 = Digest::SHA256.file(current_ai).hexdigest

    refute_equal Digest::SHA256.file(predecessor_ai).hexdigest, current_sha256
    assert_equal current_sha256, manifest.fetch("sourceAiSha256")
    assert_equal current_sha256, manifest.dig("files", "base_templete.ai")
    assert_equal(
      "背景/property_type__renovation_outline",
      provenance.dig("transformation", "removedGroupPath"),
    )
    assert_equal 1, provenance.dig("transformation", "removedGroupCount")
  end

  def test_display_contracts_are_inherited
    contract = read_json("canonical_render_contract.json")
    policy = read_json("text_layout_policy.config.json")

    assert_equal(
      {
        "kind" => "property_path",
        "sourcePath" => "property.address",
        "target" => "address",
        "operation" => "japaneseAddressOverview",
      },
      contract.dig("templateDerivedFields", "address"),
    )
    assert_equal(
      {
        "target" => "completion_date",
        "sources" => ["completion_date", "is_it_done"],
        "operation" => "join_nonempty",
        "separator" => "\n",
      },
      contract.dig("derivedBindings", "completionStatusDisplay"),
    )
    %w[point1 point2 point3].each do |name|
      assert_equal true, policy.dig("items", name, "preserveSourceFramePlacement"), name
    end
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
