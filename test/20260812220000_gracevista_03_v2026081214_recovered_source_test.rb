# frozen_string_literal: true

require "digest"
require "json"
require "minitest/autorun"
require "open3"
require "pathname"
require_relative "../scripts/lib/20260812222900_gracevista_03_local_payload"

class Gracevista03V2026081214RecoveredSourceTest < Minitest::Test
  ROOT = Pathname(__dir__).parent
  VERSION = "2026.08.12.14"
  CANDIDATE = ROOT.join("templates", "gracevista-3", VERSION)
  RECOVERED_SOURCE_SHA256 =
    "eaecdaa7711f772e5e63f023b40631bc0073530759164cec7120b1027addc2a0"
  SOURCE_COMMIT = "2d7aca7832087c755434771c863f3ce32344669f"
  TEXT_TARGETS = %w[
    room_name
    point1
    point2
    point3
    detail
    railway
    line
    station_name
    walking_time
    school_names
    school_distances
    property_type
    completion_date
    is_it_done
    room_type
    room_size
    price
  ].freeze

  def test_recovered_source_is_frozen_as_a_new_inactive_release_unit
    manifest = read_json("manifest.json")
    provenance = read_json("provenance.json")

    assert_equal VERSION, manifest.fetch("version")
    assert_equal VERSION, provenance.fetch("version")
    assert_equal SOURCE_COMMIT, manifest.fetch("sourceCommit")
    assert_equal SOURCE_COMMIT, provenance.dig("generator", "sourceCommit")
    assert_equal RECOVERED_SOURCE_SHA256,
      provenance.dig("sourceAssetProvenance", "recoveredSourceAiSha256")
    assert_equal sha256(CANDIDATE.join("base_templete.ai")),
      manifest.dig("files", "base_templete.ai")
    manifest.fetch("files").merge(manifest.fetch("sidecarFiles")).each do |name, digest|
      assert_equal digest, sha256(CANDIDATE.join(name)), name
    end
    assert_equal false, manifest.fetch("releaseReady")
    assert_equal false, manifest.fetch("activationPerformed")
    assert_equal "LOCAL_GATE_PASS_DEV_PENDING", manifest.fetch("releaseState")
    assert_equal "pass", manifest.dig("validation", "apiEquivalentProperties")
    assert_equal "pass", provenance.dig("localValidation", "apiEquivalentProperties")
    assert_equal 5, provenance.dig("localValidation", "apiEquivalentPropertyCount")
    assert_equal 0, provenance.dig("localValidation", "warningCount")
    assert_equal false, provenance.dig("conversion", "commonApiChanged")
    assert_equal false, provenance.dig("conversion", "databaseSchemaChanged")
  end

  def test_source_commit_contains_all_non_self_referential_bundle_files
    manifest = read_json("manifest.json")
    declared_files = manifest.fetch("files").merge(manifest.fetch("sidecarFiles"))

    declared_files.each do |name, digest|
      next if name == "provenance.json"

      assert_equal digest, committed_sha256(name), name
    end
  end

  def test_text_contract_uses_the_recovered_source_layout_directly
    contract = read_json("canonical_render_contract.json")

    assert_equal TEXT_TARGETS,
      contract.dig("physicalRenderTargets", "textFrames")
    assert_equal ["property_version"],
      contract.dig("physicalRenderTargets", "nonRenderedCanonicalFields")
    assert_equal({}, contract.fetch("derivedBindings"))
    assert_equal "price",
      contract.dig("canonicalBindings", "price", "textFrame")
    assert_equal "school_names",
      contract.dig("canonicalBindings", "life_information_name", "textFrame")
    assert_equal "school_distances",
      contract.dig("canonicalBindings", "life_information_distance", "textFrame")
    assert_equal false, contract.dig("dynamicEquipment", "enabled")
    assert_equal true, contract.dig("fixedEquipment", "enabled")
    assert_equal "__dynamic_text_detail_output__",
      contract.dig("layerOverrides", "detail")
    assert_equal "POINTTEXT",
      read_json("text_layout_policy.config.json").dig("items", "detail", "textType")
    assert_equal "DETAIL_SEMANTIC_GROUPS_4",
      read_json("text_layout_policy.config.json")
        .dig("items", "detail", "displayValueNormalization", "rule")
  end

  def test_reported_typography_matches_the_recovered_source
    reference = read_json("source_reference_contract.json")
    items = reference.fetch("items")

    assert_item(items, "room_name", 27.0, 2653.145, 563.374)
    assert_item(items, "point1", 7.0, 2709.416, 491.673)
    assert_item(items, "point2", 9.0, 2865.065, 499.722)
    assert_item(items, "point3", 9.0, 2869.938, 484.548)
    assert_item(items, "property_type", 6.0, 2984.963, 418.847)
    assert_item(items, "completion_date", 7.0, 2978.063, 444.715)
    assert_item(items, "is_it_done", 12.0, 2978.913, 433.909)
  end

  def test_life_information_columns_share_one_vertical_rhythm
    policy = read_json("text_layout_policy.config.json").fetch("items")
    name = policy.fetch("school_names")
    distance = policy.fetch("school_distances")

    [name, distance].each do |item|
      assert_equal 6.5, item.dig("sourceStyleOverride", "baseFontSize")
      assert_equal 7.5, item.dig("sourceStyleOverride", "leading")
      assert_equal 6, item.fetch("maxLines")
      assert_equal 6, item.fetch("maxInputLines")
      assert_equal "TOP", item.fetch("verticalAlign")
      assert_equal false, item.fetch("preserveSourceFramePlacement")
      assert_equal "life_information_pair", item.fetch("sharedFontGroup")
      assert_equal 0, item.fetch("sharedFontPriority")
      assert_equal true, item.fetch("preserveSharedFontMemberPlacement")
    end
    assert_equal 432.412, name.dig("sourcePosition", "y")
    assert_equal 432.412, distance.dig("sourcePosition", "y")
    assert_equal "KozMinPr6N-Bold", name.dig("sourceStyleOverride", "postScriptName")
    assert_equal "KozMinPr6N-Regular",
      distance.dig("sourceStyleOverride", "postScriptName")
    assert_equal false, distance.fetch("preserveSourceTextRuns")
  end

  def test_local_display_map_matches_api_template_alias_adaptation
    adjusted = {
      "textBounds" => [
        {"name" => "school_names"},
        {"name" => "school_distances"},
      ],
    }
    display_map = {
      "life_information_name" => "小学校",
      "life_information_distance" => "約100m",
    }

    adapted = Gracevista03LocalPayload.adapt_display_map(display_map, adjusted)

    assert_equal({
      "school_names" => "小学校",
      "school_distances" => "約100m",
    }, adapted)
  end

  def test_access_labels_keep_source_top_left_with_wider_validation_bounds
    policy = read_json("text_layout_policy.config.json").fetch("items")

    assert_equal false, policy.dig("railway", "preserveSourceFramePlacement")
    assert_equal false, policy.dig("line", "preserveSourceFramePlacement")
    assert_equal({"x" => 3073.228, "y" => 483.533},
      policy.dig("railway", "sourcePosition"))
    assert_equal({"x" => 3073.12, "y" => 473.855},
      policy.dig("line", "sourcePosition"))
  end

  def test_local_payload_matches_api_life_information_adaptation
    adjusted = {
      "textBounds" => [
        {"name" => "school_names", "layoutPolicy" => {"maxLines" => 6}},
        {"name" => "school_distances", "layoutPolicy" => {"maxLines" => 6}},
      ],
    }
    directives = {
      "conditions" => {"lifeInformationRowsCount" => 6},
      "textBounds" => {
        "life_information_name" => {"heightDelta" => 10},
        "life_information_distance" => {"heightDelta" => 10},
        "school_names" => {"heightDelta" => 10},
      },
      "linkedObjects" => {"lifeInformationHeading" => {"translateY" => 10}},
    }

    adapted = Gracevista03LocalPayload.adapt_layout_directives(directives, adjusted)

    assert_equal({}, adapted.fetch("textBounds"))
    assert_equal({}, adapted.fetch("linkedObjects"))
    assert_equal 6, adapted.dig("conditions", "lifeInformationRowsCount")
  end

  def test_fixed_renovated_facilities_are_printable_and_preserved
    contract = read_json("fixed_equipment_layer_contract.json")

    assert_equal "リフォームコンテンツ", contract.dig("layer", "name")
    assert_equal true, contract.dig("layer", "visible")
    assert_equal true, contract.dig("layer", "printable")
    assert_equal "preserve_authored_fixed_equipment",
      contract.fetch("runtimeBehavior")
    assert_operator contract.fetch("minimumVisibleComponentCount"), :>=, 10
  end

  private

  def read_json(name)
    JSON.parse(CANDIDATE.join(name).read)
  end

  def sha256(path)
    Digest::SHA256.file(path).hexdigest
  end

  def committed_sha256(name)
    stdout, stderr, status = Open3.capture3(
      "git", "-C", ROOT.to_s, "show",
      "#{SOURCE_COMMIT}:templates/gracevista-3/#{VERSION}/#{name}",
    )
    raise stderr unless status.success?

    stdout[/^oid sha256:([0-9a-f]{64})$/, 1] || Digest::SHA256.hexdigest(stdout)
  end

  def assert_item(items, name, font_size, x, y)
    item = items.fetch(name)
    assert_equal font_size, item.fetch("baseFontSize"), name
    assert_in_delta x, item.dig("position", "x"), 0.001, name
    assert_in_delta y, item.dig("position", "y"), 0.001, name
  end
end
