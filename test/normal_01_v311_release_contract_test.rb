# frozen_string_literal: true

require "digest"
require "json"
require "minitest/autorun"

class Normal01V311ReleaseContractTest < Minitest::Test
  ROOT = File.expand_path("..", __dir__)
  VERSION = "2026.08.05.3"
  PREDECESSOR_VERSION = "2026.08.05.1"
  BUNDLE_DIR = File.join(ROOT, "templates", "normal-01", VERSION)
  EXPECTED_AI_SHA256 =
    "53bc7dc6eda09f4da95eaa1234868dd38e0efe9d439ed9ad149b84fbc654116d"
  RUNTIME_COMMIT = "427e061e3f2c34cf07fe2d693c2d40b0da69f6e3"
  SOURCE_COMMIT = "3133ef77a6f97e508ef6f9e4697657818fa8510e"

  def test_release_identity_is_unpublished_and_source_commit_pinned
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

  def test_pipe_update_and_seven_item_layout_remain_supported
    contract = read_json("equipment_slot_contract.json")
    exchange = contract.dig("groups", "new_exchange")
    common_api = contract.fetch("commonApi")

    assert_includes exchange.fetch("orderedItemComponentIds"), "pipe_update"
    assert_includes common_api.fetch("supportedItemIds"), "pipe_update"
    assert_empty common_api.fetch("unsupportedSourceItemIds")
    assert_equal 7, exchange.dig("itemSlotLayoutsByCount", "7").length
    assert_equal "__layout_7_compact",
                 exchange.dig("componentVariantSuffixBySelectedCount", "7")
    assert_equal false,
                 exchange.dig("variants", "layout_7_compact", "runtimeScaling")
  end

  def test_normal_equipment_is_pre_scaled_without_runtime_change
    provenance = read_json("provenance.json")
    transformation = provenance.fetch("transformation")

    assert_equal PREDECESSOR_VERSION, provenance.fetch("predecessorVersion")
    assert_equal EXPECTED_AI_SHA256, provenance.fetch("candidateAiSha256")
    assert_equal "scale_embedded_normal_equipment_safe_area",
                 transformation.fetch("kind")
    assert_equal %w[
      system_kitchen
      unit_bath
      washstand
      toilet
      fittings
      dishwasher
      pipe_update
    ], transformation.fetch("componentIds")
    assert_equal 90.0, transformation.fetch("scalePercent")
    assert_equal true, transformation.fetch("allNormalComponentsPreScaled")
    assert_equal true, transformation.fetch("sevenItemCompactVariantsUnchanged")
    assert_equal false, transformation.fetch("runtimeScaling")
    assert_equal false, transformation.fetch("sharedRuntimeChanged")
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
    assert_equal EXPECTED_AI_SHA256,
                 Digest::SHA256.file(
                   File.join(BUNDLE_DIR, "base_templete.ai"),
                 ).hexdigest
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

  def test_v310_source_bundle_is_replaced_by_v311
    versions = Dir.children(File.join(ROOT, "templates", "normal-01")).select do |entry|
      File.directory?(File.join(ROOT, "templates", "normal-01", entry))
    end

    assert_includes versions, VERSION
    refute_includes versions, PREDECESSOR_VERSION
  end

  private

  def read_json(filename)
    JSON.parse(File.read(File.join(BUNDLE_DIR, filename)))
  end
end
