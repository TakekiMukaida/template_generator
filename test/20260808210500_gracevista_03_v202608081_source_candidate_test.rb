# frozen_string_literal: true

require "digest"
require "json"
require "minitest/autorun"
require "pathname"

class Gracevista03V202608081SourceCandidateTest < Minitest::Test
  ROOT = Pathname(__dir__).parent
  VERSION = "2026.08.08.1"
  CANDIDATE = ROOT.join("templates", "gracevista-3", VERSION)
  PREDECESSOR = ROOT.join(
    "templates",
    "gracevista-3",
    "2026.07.29.13",
  )
  PREDECESSOR_SHA256 =
    "0c2c1249015dbae9ce05884c03902728902bf64435311fdd6fc6f80b70725abd"
  PIPE_UPDATE_SOURCE_SHA256 =
    "0ac531144b9162afb211a02862209d55645272b871bf3aba7deb4b291d824761"
  CURRENT_EQUIPMENT_ITEM_IDS = %w[
    system_kitchen
    unit_bath
    washstand
    toilet
    fittings
    dishwasher
    pipe_update
    all_wallpaper
    flooring
    house_cleaning
  ].freeze
  DERIVED_FILES = %w[
    adjusted_text_bounds.json
    base_templete_text_frame_metadata.json
    base_text_bounds.json
    exporter-provenance.json
    inspection.json
    required_fonts.json
  ].freeze

  def test_candidateは既存versionを上書きせず新release_unitとして作る
    manifest = read_json(CANDIDATE.join("manifest.json"))
    provenance = read_json(CANDIDATE.join("provenance.json"))

    assert_equal VERSION, manifest.fetch("version")
    assert_equal VERSION, provenance.fetch("version")
    assert_equal PREDECESSOR_SHA256, sha256(PREDECESSOR.join("base_templete.ai"))
    refute_equal PREDECESSOR_SHA256, sha256(CANDIDATE.join("base_templete.ai"))
    assert_equal PREDECESSOR_SHA256,
      provenance.dig("immediatePredecessor", "sha256")
    assert_equal PIPE_UPDATE_SOURCE_SHA256,
      provenance.dig("conversion", "pipeUpdateSourceSha256")
    assert_equal false, manifest.fetch("releaseReady")
    assert_equal false, manifest.fetch("activationPerformed")
    assert_equal "STATIC_PASS_VM_PENDING", manifest.fetch("releaseState")
    assert_equal "STATIC_PASS", provenance.dig("localValidation", "status")
    assert_equal "pass", manifest.dig("validation", "apiEquipmentSelectionValidation")
    assert_equal "pending", manifest.dig("validation", "windowsVmIllustrator")
  end

  def test_current_equipment_masterの10設備をすべて埋め込む
    contract = read_json(CANDIDATE.join("equipment_slot_contract.json"))

    assert_equal CURRENT_EQUIPMENT_ITEM_IDS,
      contract.dig("commonApi", "allItemIds")
    assert_equal CURRENT_EQUIPMENT_ITEM_IDS.sort,
      contract.dig("commonApi", "supportedItemIds").sort
    assert_empty contract.dig("commonApi", "unsupportedItemIds")
    assert_equal 13, contract.dig("componentCounts", "total")
    assert_equal 10, contract.dig("componentCounts", "items")
    assert_equal 3, contract.dig("componentCounts", "labels")
    assert_equal 7, contract.dig("componentCounts", "compactVariants")
    assert_equal 20, contract.dig("componentCounts", "libraryComponentLayers")
    assert_equal 35, contract.dig("componentCounts", "namedSlots")
  end

  def test_new_exchangeは7設備専用slotとcompact_variantを宣言する
    contract = read_json(CANDIDATE.join("equipment_slot_contract.json"))
    group = contract.dig("groups", "new_exchange")

    assert_equal CURRENT_EQUIPMENT_ITEM_IDS.first(7),
      group.fetch("orderedItemComponentIds")
    assert_equal 7, group.dig("itemSlotLayoutsByCount", "7").length
    assert_equal "__layout_7_compact",
      group.dig("componentVariantSuffixBySelectedCount", "7")
    assert_equal CURRENT_EQUIPMENT_ITEM_IDS.first(7),
      group.dig("variants", "layout_7_compact", "componentIds")
    assert_equal false, contract.dig("rules", "runtimeScaling")
    assert_equal "error", contract.dig("rules", "unknownSelectedComponent")
  end

  def test_source_bundleは宣言hashが一致し派生物を混在させない
    manifest = read_json(CANDIDATE.join("manifest.json"))
    declared = manifest.fetch("files").merge(manifest.fetch("sidecarFiles"))

    declared.each do |relative_path, expected_sha256|
      path = CANDIDATE.join(relative_path)
      assert path.file?, relative_path
      assert_equal expected_sha256, sha256(path), relative_path
    end
    DERIVED_FILES.each do |relative_path|
      refute CANDIDATE.join(relative_path).exist?, relative_path
    end
    refute CANDIDATE.join("evidence").exist?
  end

  private

  def read_json(path)
    JSON.parse(path.read)
  end

  def sha256(path)
    Digest::SHA256.file(path).hexdigest
  end
end
