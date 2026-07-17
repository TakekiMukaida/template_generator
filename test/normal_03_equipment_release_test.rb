# frozen_string_literal: true

require "json"
require "minitest/autorun"
require "pathname"
require_relative "../scripts/20260718_prepare_normal_03_equipment_release"
require_relative "../scripts/20260718_finalize_normal_03_equipment_release"
require_relative "../scripts/20260718_stage_normal_03_common_equipment_bundle"

class Normal03EquipmentReleaseTest < Minitest::Test
  ROOT = Pathname.new(__dir__).parent.expand_path.freeze

  def test_layout_profile_declares_the_generic_anchor_and_exactly_three_db_rows
    profile = Normal03EquipmentRelease.load_layout_profile

    assert_equal 2, profile.fetch("version")
    assert_equal "artboard_top_left", profile.fetch("coordinateSystem")
    assert_equal Normal03EquipmentRelease::DESTINATION_LAYER, profile.fetch("destinationLayer")
    assert_equal [Normal03EquipmentRelease::LEGACY_FIXED_LAYER], profile.fetch("cleanupLayers")
    assert_equal %w[new_exchange new_replace other], profile.fetch("groups").map { |group| group.fetch("key") }

    placements = profile.fetch("dbPlacementRows")
    assert_equal %w[new_exchange new_replace other], placements.map { |row| row.fetch("group_key") }
    assert placements.all? { |row| row.fetch("row_span_slots").positive? }
    assert placements.all? { |row| row.fetch("slot_pitch_pt").positive? }
  end

  def test_profile_capacity_and_safety_cover_empty_default_and_maximum_selection
    profile = Normal03EquipmentRelease.load_layout_profile
    results = Normal03EquipmentRelease.validate_profile_cases!(profile)

    assert_equal %w[all_default_on group_empty max_selected].sort, results.keys.sort
    results.each_value do |result|
      assert result.fetch("withinArtboard")
      assert_equal [], result.fetch("overlaps")
    end
    assert_equal 13, results.fetch("max_selected").fetch("componentCount")
  end

  def test_exporter_contract_requires_dedicated_named_style_sources
    contract = Normal03EquipmentRelease.load_style_source_contract

    assert_equal 4, contract.fetch("items").length
    assert_equal(
      {
        "completion_date" => ["KinutaMaruMaruGCSrStdN-R", 8.667],
        "is_it_done" => ["KinutaMaruMaruGCSrStdN-R", 8.667],
        "property_type" => ["KozGoPr6N-Medium", 6.0],
        "property_version" => ["KinutaMaruMaruGCSrStdN-R", 6.432]
      },
      contract.fetch("items").to_h do |item|
        [item.fetch("key"), [item.fetch("postScriptName"), item.fetch("fontSizePt")]]
      end
    )
    refute contract.fetch("items").any? { |item| item.fetch("sourceTextFrame") == "room_name" }
  end

  def test_existing_common_asset_inventory_is_recorded_without_claiming_style_equivalence
    inventory = Normal03EquipmentRelease.common_asset_inventory

    assert_equal 13, inventory.fetch("assetCount")
    assert_equal "fail", inventory.dig("alignment", "status")
    assert_includes inventory.dig("alignment", "reasons"), "request names 12 assets but the installed common inventory contains 13 files"
  end

  def test_shared_master_bundle_profile_excludes_components_absent_from_dev_master
    source_profile = JSON.parse(Normal03CommonEquipmentBundle::SOURCE_PROFILE.read)
    profile = Normal03CommonEquipmentBundle.shared_master_profile(source_profile)
    components = profile.fetch("groups").flat_map { |group| group.fetch("orderedItemComponentIds") }

    assert_equal Normal03CommonEquipmentBundle::SHARED_MASTER_ITEM_COMPONENTS.sort, components.sort
    refute_includes components, "pipe_update"
  end

  def test_final_manifest_keeps_core_assets_and_equipment_profile_as_a_sidecar
    manifest = Normal03EquipmentReleaseFinalizer.build_manifest(
      source_commit: "abc123",
      files: {
        "base_templete.ai" => "a" * 64,
        "text_layout_policy.config.json" => "b" * 64,
        "image_replace.config.json" => "c" * 64,
        "thumbnail.jpg" => "d" * 64
      },
      sidecar_files: {"equipment_icon_layout.config.json" => "e" * 64}
    )

    assert_equal "normal-03-v1", manifest.fetch("templateId")
    assert_equal "2026.07.18.2", manifest.fetch("version")
    assert_equal "abc123", manifest.fetch("sourceCommit")
    assert_equal 4, manifest.fetch("files").length
    assert_equal "e" * 64, manifest.dig("sidecarFiles", "equipment_icon_layout.config.json")
  end
end
