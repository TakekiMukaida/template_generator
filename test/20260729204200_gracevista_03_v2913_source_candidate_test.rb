# frozen_string_literal: true

require "digest"
require "json"
require "minitest/autorun"
require "pathname"

class Gracevista03V2913SourceCandidateTest < Minitest::Test
  ROOT = Pathname(__dir__).parent
  VERSION = "2026.07.29.13"
  CANDIDATE = ROOT.join("templates", "gracevista-3", VERSION)
  PREDECESSOR_SHA256 =
    "07df8799f6846b84ccce477c73456fa152b85d59a9890c96b6f3cb300c579005"
  CANDIDATE_SHA256 =
    "0c2c1249015dbae9ce05884c03902728902bf64435311fdd6fc6f80b70725abd"
  RUNTIME_COMMIT = "7b05bebb179edb5c5595b1b51028d42da58a4d59"
  PHYSICAL_TARGETS = %w[
    room_name
    renovation_summary_inline
    detail
    price
    room_size
    room_type
    walking_time
    station_name
    route_display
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

  def test_candidateは凍結predecessorを上書きせず新AIへ固定する
    manifest = read_json(CANDIDATE.join("manifest.json"))
    provenance = read_json(CANDIDATE.join("provenance.json"))
    repair = read_json(CANDIDATE.join("source_repair_contract.json"))

    assert_equal VERSION, manifest.fetch("version")
    assert_equal PREDECESSOR_SHA256, provenance.dig("frozenInput", "sha256")
    assert_equal CANDIDATE_SHA256, sha256(CANDIDATE.join("base_templete.ai"))
    assert_equal CANDIDATE_SHA256, manifest.dig("files", "base_templete.ai")
    assert_equal "byte_identical_runtime_pin_successor",
      repair.dig("sourceCandidate", "status")
    assert_equal 12, repair.fetch("failedImmutableVersions").length
    assert_equal 0, repair.dig("repair", "saveCount")
    assert_equal true, repair.dig("repair", "sourceAiByteIdentical")
    assert_equal "2026.07.29.12",
      repair.dig("immediatePredecessor", "version")
    assert_equal CANDIDATE_SHA256,
      repair.dig("immediatePredecessor", "sha256")
    assert_equal RUNTIME_COMMIT, manifest.fetch("runtimeCommit")
    assert_equal false, manifest.fetch("releaseReady")
    assert_equal false, manifest.fetch("activationPerformed")
  end

  def test_life_informationはcanonical2物理frameへdirect_exact_bindingする
    contract = read_json(CANDIDATE.join("canonical_render_contract.json"))
    policy = read_json(CANDIDATE.join("text_layout_policy.config.json"))

    assert_equal 18, contract.fetch("canonicalLogicalFields").length
    assert_equal PHYSICAL_TARGETS,
      contract.dig("physicalRenderTargets", "textFrames")
    refute contract.fetch("derivedBindings").key?("life_information_full")
    %w[life_information_name life_information_distance].each do |name|
      assert_equal(
        {
          "kind" => "text_frame",
          "textFrame" => name,
          "bounds" => name,
        },
        contract.dig("canonicalBindings", name),
      )
      assert_equal 5, policy.dig("items", name, "maxLines")
      assert_equal 5, policy.dig("items", name, "maxInputLines")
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

  def test_runtimeはgeneric_fixへpinnedでtemplate分岐を追加しない
    provenance = read_json(CANDIDATE.join("provenance.json"))
    repair = read_json(CANDIDATE.join("source_repair_contract.json"))

    assert_equal true, provenance.dig("conversion", "sharedRuntimeChanged")
    assert_equal RUNTIME_COMMIT, provenance.dig("runtime", "commit")
    assert_equal true, provenance.dig("runtime", "changed")
    assert_equal false,
      provenance.dig("runtime", "templateBranchOrPositionFallbackAdded")
    assert_equal(
      "74174826c27d27dd02a9df7637752da37b9e4c224cf24f1fd6f60f292eb271ac",
      repair.dig("runtime", "jsxSha256"),
    )
    assert_equal false, repair.fetch("releaseReady")
  end

  def test_detailはnative_output_layerへ移しruntime追加先をexact指定する
    gate1 = read_json(CANDIDATE.join("gate1.config.json"))
    provenance = read_json(CANDIDATE.join("provenance.json"))

    assert_equal(
      "__dynamic_text_detail_output__",
      gate1.dig("textLayerByName", "detail"),
    )
    assert_equal(
      "__dynamic_text_detail_output__",
      provenance.dig("conversion", "detailOutputLayer"),
    )
    assert_equal false,
      provenance.dig("conversion", "detailFrameContentGeometryOrStyleChanged")
    assert_equal true, provenance.dig("conversion", "sharedRuntimeChanged")
  end

  def test_new_replaceの2slotはfixed_region内で非衝突中心へ分離する
    provenance = read_json(CANDIDATE.join("provenance.json"))
    repair = read_json(CANDIDATE.join("source_repair_contract.json"))

    assert_equal(
      {"x" => 720.693, "y" => -425.074},
      provenance.dig("conversion", "equipmentSlotCenters", "new_replace.item.01"),
    )
    assert_equal(
      {"x" => 719.55, "y" => -456.012},
      provenance.dig("conversion", "equipmentSlotCenters", "new_replace.item.02"),
    )
    assert_equal true, repair.dig("repair", "sourceAiByteIdentical")
    assert_equal "runtime-pin-metadata-only",
      repair.dig("repair", "changeScope")
    assert_equal false,
      provenance.dig("conversion", "equipmentLibraryArtworkChanged")
  end

  private

  def read_json(path)
    JSON.parse(path.read)
  end

  def sha256(path)
    Digest::SHA256.file(path).hexdigest
  end
end
