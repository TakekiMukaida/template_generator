# frozen_string_literal: true

require "digest"
require "json"
require "minitest/autorun"

class Normal01V309ReleaseContractTest < Minitest::Test
  ROOT = File.expand_path("..", __dir__)
  VERSION = "2026.08.05.1"
  PREDECESSOR_VERSION = "2026.08.04.1"
  BUNDLE_DIR = File.join(ROOT, "templates", "normal-01", VERSION)
  SOURCE_ASSET = File.join(
    File.expand_path("../residential-flyer", ROOT),
    "storage",
    "blob-assets",
    "equipment-icons",
    "pipe_update.ai",
  )
  SOURCE_ASSET_SHA256 =
    "0ac531144b9162afb211a02862209d55645272b871bf3aba7deb4b291d824761"
  RUNTIME_COMMIT = "427e061e3f2c34cf07fe2d693c2d40b0da69f6e3"
  SOURCE_COMMIT = "6b42e85e6cc655320f21bf9b398001d12b9fe6cd"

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

  def test_pipe_update_is_supported_by_the_embedded_contract
    contract = read_json("equipment_slot_contract.json")
    exchange = contract.dig("groups", "new_exchange")
    common_api = contract.fetch("commonApi")

    assert_includes exchange.fetch("orderedItemComponentIds"), "pipe_update"
    assert_includes common_api.fetch("supportedItemIds"), "pipe_update"
    assert_empty common_api.fetch("unsupportedSourceItemIds")
    assert_equal 13, contract.dig("componentCounts", "total")
    assert_equal 10, contract.dig("componentCounts", "items")
    assert_equal 7, contract.dig("componentCounts", "compactVariants")
    assert_equal 20, contract.dig("componentCounts", "libraryComponentLayers")
    assert_equal 35, contract.dig("componentCounts", "namedSlots")
  end

  def test_seven_item_layout_uses_prebuilt_compact_variants
    contract = read_json("equipment_slot_contract.json")
    exchange = contract.dig("groups", "new_exchange")
    layout = exchange.dig("itemSlotLayoutsByCount", "7")
    variant = exchange.dig("variants", "layout_7_compact")

    assert_equal 7, layout.length
    assert_equal "new_exchange.layout.7.item.01", layout.first
    assert_equal "new_exchange.layout.7.item.07", layout.last
    assert_equal "__layout_7_compact",
                 exchange.dig("componentVariantSuffixBySelectedCount", "7")
    assert_equal false, variant.fetch("runtimeScaling")
    assert_equal exchange.fetch("orderedItemComponentIds"),
                 variant.fetch("componentIds")
  end

  def test_equipment_audit_requires_pipe_update_variants_and_seven_slots
    audit = read_json("equipment-audit.config.json")
    exchange_components = audit.dig("componentsByGroup", "new_exchange")
    exchange_slots = audit.dig("slotsByGroup", "new_exchange")

    assert_includes exchange_components, "pipe_update"
    assert_includes exchange_components, "pipe_update__layout_7_compact"
    assert_includes exchange_slots, "new_exchange.layout.7.item.01"
    assert_includes exchange_slots, "new_exchange.layout.7.item.07"
    assert_equal 15, exchange_components.length
    assert_equal 29, exchange_slots.length
  end

  def test_source_asset_and_transformation_are_pinned
    provenance = read_json("provenance.json")
    transformation = provenance.fetch("transformation")

    if File.file?(SOURCE_ASSET)
      assert_equal SOURCE_ASSET_SHA256, Digest::SHA256.file(SOURCE_ASSET).hexdigest
    end
    assert_equal PREDECESSOR_VERSION, provenance.fetch("predecessorVersion")
    assert_equal false, provenance.fetch("sourceAiUnchanged")
    assert_equal "add_embedded_pipe_update_and_seven_item_layout",
                 transformation.fetch("kind")
    assert_equal SOURCE_ASSET_SHA256,
                 transformation.fetch("pipeUpdateSourceAiSha256")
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
