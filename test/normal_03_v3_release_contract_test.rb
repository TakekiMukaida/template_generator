# frozen_string_literal: true

require "digest"
require "json"
require "minitest/autorun"

class Normal03V3ReleaseContractTest < Minitest::Test
  ROOT = File.expand_path("..", __dir__)
  VERSION = "2026.07.19.3"
  BUNDLE_DIR = File.join(ROOT, "templates", "normal-03-v1", VERSION)
  BASELINE_DIR = File.join(BUNDLE_DIR, "evidence", "baseline-2026.07.19.2")
  V2_AI_SHA = "35a881e455aba3cfd8cc816996868380010f57b69595ec65fcd4ab4058670ca2"

  def test_v2_is_immutable_and_v3_has_source_assets_without_manifest_dependency
    assert_equal V2_AI_SHA, Digest::SHA256.file(
      File.join(ROOT, "templates", "normal-03-v1", "2026.07.19.2", "base_templete.ai"),
    ).hexdigest

    %w[
      base_templete.ai
      equipment_slot_contract.json
      fixed_raster_contract.json
      gate1.config.json
      image_replace.config.json
      property_version_slot_contract.json
      text_layout_policy.config.json
      thumbnail.jpg
    ].each do |filename|
      assert File.file?(File.join(BUNDLE_DIR, filename)), filename
    end
  end

  def test_failure_fixtures_capture_the_original_room_size_and_point3_failures
    dev = read_json(File.join(BASELINE_DIR, "dev-adjusted_text_bounds.json"))
    local = read_json(File.join(BASELINE_DIR, "local-adjusted_text_bounds.json"))

    assert_equal false, dev.dig("items", "room_size", "fits")
    assert_in_delta 10.303, dev.dig("items", "room_size", "validation", "overflow", "right"), 0.001
    assert_equal false, local.dig("items", "room_size", "fits")
    assert_in_delta 10.303, local.dig("items", "room_size", "validation", "overflow", "right"), 0.001
    assert_equal false, local.dig("items", "point3", "fits")
    assert_in_delta 0.898, local.dig("items", "point3", "validation", "overflow", "top"), 0.001
  end

  def test_policy_declares_generic_fit_regions_and_shared_font_groups
    items = read_json(File.join(BUNDLE_DIR, "text_layout_policy.config.json")).fetch("items")

    room_size = items.fetch("room_size")
    assert_equal true, room_size.fetch("fitToLogicalBounds")
    assert_equal true, room_size.fetch("validateToLogicalBounds")
    assert_equal "LEFT", room_size.fetch("horizontalAlign")
    assert_equal 76, room_size.dig("fitBoundsOverride", "width")

    railway = items.fetch("railway")
    line = items.fetch("line")
    %w[railway line].each do |name|
      assert_equal true, items.dig(name, "fitToLogicalBounds")
      assert_equal true, items.dig(name, "validateToLogicalBounds")
      assert_equal 4.75, items.dig(name, "minSize")
      assert_equal 0.25, items.dig(name, "sizeStep")
      assert_equal "route_pair", items.dig(name, "sharedFontGroup")
    end
    assert_equal 48, railway.dig("fitBoundsOverride", "width")
    assert_equal 26, line.dig("fitBoundsOverride", "width")

    %w[point2 point3].each do |name|
      assert_equal 135, items.dig(name, "fitBoundsOverride", "width")
      assert_equal 16, items.dig(name, "fitBoundsOverride", "height")
      assert_equal "point_pair", items.dig(name, "sharedFontGroup")
      assert_equal 4.5, items.dig(name, "minSize")
      assert_equal 0.25, items.dig(name, "sizeStep")
    end

    assert_equal 67, items.dig("station_name", "fitBoundsOverride", "width")

    detail = items.fetch("detail")
    assert_equal 485, detail.dig("fitBoundsOverride", "width")
    assert_equal 47, detail.dig("fitBoundsOverride", "height")
    assert_equal 4.5, detail.fetch("minSize")
  end

  def test_fixed_rasters_are_classified_as_embedded_decoration
    contract = read_json(File.join(BUNDLE_DIR, "fixed_raster_contract.json"))
    items = contract.fetch("items")

    assert_equal "fixed_decorations_v1", contract.fetch("sourceMode")
    assert_equal %w[fixed_kids_support_badge fixed_kids_support_photo],
      items.map { |item| item.fetch("id") }.sort
    assert items.all? { |item| item.fetch("embedded") }
    assert items.all? { |item| item.fetch("replaceable") == false }
  end

  def test_detail_fixture_and_source_leading_contract
    patch_config = read_json(File.join(BUNDLE_DIR, "quality-patch.config.json"))
    assert_equal 8, patch_config.fetch("detailLeading")
    assert_equal 2, patch_config.fetch("stationNameLogicalLeftExpansion")

    fixture_dir = File.join(BUNDLE_DIR, "evidence", "fixtures")
    lengths = {
      short: read_json(File.join(fixture_dir, "short-detail-canonical.json")).dig("displayTextMap", "detail").length,
      source: read_json(File.join(fixture_dir, "source-265-canonical.json")).dig("displayTextMap", "detail").length,
      dev: read_json(File.join(fixture_dir, "dev-294-canonical.json")).dig("displayTextMap", "detail").length,
      long: read_json(File.join(fixture_dir, "long-detail-canonical.json")).dig("displayTextMap", "detail").length,
    }
    assert_equal 265, lengths.fetch(:source)
    assert_equal 294, lengths.fetch(:dev)
    assert_operator lengths.fetch(:short), :<, lengths.fetch(:source)
    assert_operator lengths.fetch(:long), :>, lengths.fetch(:dev)
  end

  def test_final_source_audit_has_no_font_or_raster_residue
    audit = read_json(File.join(BUNDLE_DIR, "evidence", "final-2026.07.19.3", "source-quality-audit.json"))
    assert_empty audit.fetch("sourceHanSansJPFrames")

    detail = audit.dig("relevantFields", "detail").fetch(0)
    assert_equal 265, detail.fetch("contentLength")
    assert_equal 4, detail.fetch("actualLineCount")
    assert_equal false, detail.fetch("overset")
    assert_equal 8, detail.fetch("leading")

    raster_names = audit.fetch("rasterCandidates").map { |item| item.fetch("name") }
    assert_includes raster_names, "fixed_kids_support_badge"
    assert_includes raster_names, "fixed_kids_support_photo"
    refute_includes raster_names, "EGMVch"
    refute_includes raster_names, "cLfcrC"
  end

  def test_exporter_promotes_fit_bounds_override_to_the_target_contract
    exporter = File.read(File.join(ROOT, "scripts", "export_text_bounds.jsx"))

    assert_includes exporter, "meta.fitBoundsOverride = copyFitBoundsOverride(layoutPolicy.fitBoundsOverride);"
  end

  private

  def read_json(path)
    JSON.parse(File.read(path))
  end
end
