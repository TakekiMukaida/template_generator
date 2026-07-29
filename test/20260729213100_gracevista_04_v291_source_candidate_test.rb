# frozen_string_literal: true

require "digest"
require "json"
require "minitest/autorun"
require "pathname"

class Gracevista04V291SourceCandidateTest < Minitest::Test
  ROOT = Pathname(__dir__).parent
  VERSION = "2026.07.29.1"
  CANDIDATE = ROOT.join("templates", "gracevista-4", VERSION)
  PREDECESSOR_SHA256 =
    "97a881dfef377e34c82b5ae1f5fea56b52261a375932e5ab47ed57989de01780"
  RUNTIME_COMMIT = "7b05bebb179edb5c5595b1b51028d42da58a4d59"
  RUNTIME_JSX_SHA256 =
    "74174826c27d27dd02a9df7637752da37b9e4c224cf24f1fd6f60f292eb271ac"
  PHYSICAL_TARGETS = %w[
    room_name
    renovation_summary_inline
    detail
    price
    room_size
    room_type
    bus_ride_time_display
    station_name
    route_display
    bus_stop_quoted
    bus_stop_walking_time
    life_information_name
    life_information_distance
    point1
    point2
    point3
  ].freeze
  DERIVED_FILES = %w[
    adjusted_text_bounds.json
    base_templete_text_frame_metadata.json
    base_text_bounds.json
    exporter-provenance.json
    inspection.json
    required_fonts.json
  ].freeze

  def test_candidateは未使用immutable版とpinned_runtimeへ固定する
    manifest = read_json(CANDIDATE.join("manifest.json"))
    provenance = read_json(CANDIDATE.join("provenance.json"))
    repair = read_json(CANDIDATE.join("source_repair_contract.json"))

    assert_equal VERSION, manifest.fetch("version")
    assert_equal PREDECESSOR_SHA256, provenance.dig("frozenInput", "sha256")
    assert_equal sha256(CANDIDATE.join("base_templete.ai")),
      manifest.dig("files", "base_templete.ai")
    assert_equal 1, repair.dig("repair", "saveCount")
    assert_equal true, repair.dig("repair", "closedAfterSave")
    assert_equal true, repair.dig("repair", "reopenedForVerification")
    assert_equal RUNTIME_COMMIT, manifest.fetch("runtimeCommit")
    assert_equal RUNTIME_JSX_SHA256, manifest.fetch("runtimeJsxSha256")
    assert_equal false, manifest.fetch("releaseReady")
    assert_equal false, manifest.fetch("activationPerformed")
  end

  def test_bus_accessはgeneric_extensionのexact3keyだけへdirect_bindingする
    contract = read_json(CANDIDATE.join("canonical_render_contract.json"))
    extension = contract.dig("templateExtensions", "bus_access_v1")

    assert_equal "enabled", extension.fetch("status")
    assert_equal "all_or_none", extension.fetch("inputPolicy")
    assert_equal %w[
      bus_ride_time_display
      bus_stop_quoted
      bus_stop_walking_time
    ], extension.fetch("logicalFields")
    extension.fetch("logicalFields").each do |name|
      assert_equal(
        {"kind" => "text_frame", "textFrame" => name, "bounds" => name},
        extension.dig("bindings", name),
      )
    end
    assert_equal(
      {"kind" => "non_rendered_control", "renderBehavior" => "omit"},
      contract.dig("canonicalBindings", "walking_time"),
    )
    refute(
      contract.fetch("derivedBindings").keys.any? do |key|
        key.start_with?("primary_access", "secondary_")
      end,
    )
  end

  def test_life_informationはcanonical2物理frameへdirect_exact_bindingする
    contract = read_json(CANDIDATE.join("canonical_render_contract.json"))
    policy = read_json(CANDIDATE.join("text_layout_policy.config.json"))

    assert_equal 18, contract.fetch("canonicalLogicalFields").length
    assert_equal PHYSICAL_TARGETS, contract.dig("physicalRenderTargets", "textFrames")
    refute contract.fetch("derivedBindings").key?("life_information_full")
    %w[life_information_name life_information_distance].each do |name|
      assert_equal(
        {"kind" => "text_frame", "textFrame" => name, "bounds" => name},
        contract.dig("canonicalBindings", name),
      )
      assert_equal 4, policy.dig("items", name, "maxLines")
      assert_equal 4, policy.dig("items", name, "maxInputLines")
      assert_equal false, policy.dig("items", name, "allowWrap")
    end
    assert_includes(
      contract.dig("physicalRenderTargets", "fixedDecorations"),
      "life_information_bullets_fixed",
    )
  end

  def test_source_bundleは宣言hashが一致し派生物と証跡を混在させない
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

  def test_runtimeは既存generic_capabilityへpinしtemplate分岐を追加しない
    provenance = read_json(CANDIDATE.join("provenance.json"))
    repair = read_json(CANDIDATE.join("source_repair_contract.json"))

    assert_equal false, provenance.dig("conversion", "sharedRuntimeChanged")
    assert_equal RUNTIME_COMMIT, provenance.dig("runtime", "commit")
    assert_equal RUNTIME_JSX_SHA256, repair.dig("runtime", "jsxSha256")
    assert_equal false,
      provenance.dig("runtime", "templateBranchOrPositionFallbackAdded")
    assert_equal false, repair.fetch("releaseReady")
  end

  private

  def read_json(path)
    JSON.parse(path.read)
  end

  def sha256(path)
    Digest::SHA256.file(path).hexdigest
  end
end
