# frozen_string_literal: true

require "digest"
require "json"
require "minitest/autorun"
require "pathname"

class Gracevista03V2026081416SourceCandidateTest < Minitest::Test
  ROOT = Pathname(__dir__).parent
  VERSION = "2026.08.14.16"
  CANDIDATE = ROOT.join("templates", "gracevista-3", VERSION)
  PREDECESSOR = ROOT.join("templates", "gracevista-3", "2026.08.14.15")
  PREDECESSOR_AI_SHA256 =
    "65f0445c550cf9f827ce162b700ff1d176aa65cbbf95361dfda72c53888636d0"
  DERIVED_FILES = %w[
    adjusted_text_bounds.json
    base_templete_text_frame_metadata.json
    base_text_bounds.json
    exporter-provenance.json
    inspection.json
    required_fonts.json
  ].freeze

  def test_候補は14_15を上書きしないtemplate_only後継である
    manifest = read_json(CANDIDATE.join("manifest.json"))
    provenance = read_json(CANDIDATE.join("provenance.json"))

    assert_equal VERSION, manifest.fetch("version")
    assert_equal "2026.08.14.15", provenance.dig("immediatePredecessor", "version")
    assert_equal PREDECESSOR_AI_SHA256, sha256(PREDECESSOR.join("base_templete.ai"))
    refute_equal PREDECESSOR_AI_SHA256, sha256(CANDIDATE.join("base_templete.ai"))
    assert_equal true, provenance.dig("scope", "templateOnly")
    assert_equal false, provenance.dig("conversion", "commonApiChanged")
    assert_equal false, provenance.dig("conversion", "workerChanged")
    assert_equal false, provenance.dig("conversion", "illustratorRuntimeChanged")
    assert_equal false, provenance.dig("conversion", "databaseChanged")
    assert_equal false, provenance.dig("conversion", "demoStandardChanged")
    assert_equal true, manifest.fetch("activationPerformed")
    assert_equal true, manifest.fetch("releaseReady")
    assert_equal "DEV_ACTIVE_PUBLIC_SMOKE_PASS",
      manifest.fetch("releaseState")
    assert_equal false,
      manifest.dig("devReleaseEvidence", "schemaMutationPerformed")
    assert_equal false,
      manifest.dig("devReleaseEvidence", "demoStandardChanged")
  end

  def test_物件名と部屋番号は実行時の横中心を一致させる
    repair = read_json(CANDIDATE.join("source_repair_contract.json"))
    alignment = repair.dig("repair", "roomNameAndNumberAlignment")
    room_name_bounds = repair.dig("repair", "logicalBounds", "room_name")

    assert_in_delta 93.595, alignment.fetch("roomNameRuntimeCenterX"), 0.001
    assert_in_delta 93.595, alignment.fetch("roomNumberRuntimeCenterX"), 0.001
    assert_in_delta 0.0, alignment.fetch("runtimeCenterDifferencePt"), 0.001
    assert_in_delta 67.22, room_name_bounds.fetch("left"), 0.001
    assert_in_delta 119.22, room_name_bounds.fetch("right"), 0.001
  end

  def test_おすすめポイントは写真内で同一書式と等しい区切り幅を保つ
    contract = read_json(CANDIDATE.join("canonical_render_contract.json"))
    policy = read_json(CANDIDATE.join("text_layout_policy.config.json"))
    repair = read_json(CANDIDATE.join("source_repair_contract.json"))
    point_bounds = repair.dig("repair", "logicalBounds", "point1")
    acceptance = repair.dig("repair", "sellingPointsAcceptance")
    binding = contract.dig("derivedBindings", "selling_points_line")

    assert_equal %w[point1 point2 point3], binding.fetch("sources")
    assert_equal "point1", binding.fetch("target")
    assert_equal "　・", binding.fetch("separator")
    assert_equal 110.0, point_bounds.fetch("left")
    assert_equal 540.0, point_bounds.fetch("right")
    assert_equal 430.0, point_bounds.fetch("width")
    assert_equal "CENTER", policy.dig("items", "point1", "horizontalAlign")
    assert_equal false, policy.dig("items", "point1", "allowWrap")
    assert_equal 1, policy.dig("items", "point1", "maxLines")
    assert_equal 11.265, repair.dig("repair", "textFrameStyles", "point1", "size")
    assert_equal true, acceptance.fetch("singleTextFrame")
    assert_equal true, acceptance.fetch("uniformCharacterStyle")
    assert_equal true, acceptance.fetch("equalFullWidthSeparators")
    assert_equal true, acceptance.fetch("centeredInsidePhotoSafeArea")
  end

  def test_設備component参照は同じ14_16リリース単位に閉じる
    equipment = read_json(CANDIDATE.join("equipment_slot_contract.json"))

    assert_equal 13, equipment.fetch("componentAssets").length
    equipment.fetch("componentAssets").each_value do |blob_key|
      assert_match(%r{\Atemplates/gracevista-3/2026\.08\.14\.16/equipment-icons/}, blob_key)
    end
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
