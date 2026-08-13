# frozen_string_literal: true

require "digest"
require "json"
require "minitest/autorun"
require "pathname"

class Gracevista03V2026081411SourceCandidateTest < Minitest::Test
  ROOT = Pathname(__dir__).parent
  VERSION = "2026.08.14.11"
  CANDIDATE = ROOT.join("templates", "gracevista-3", VERSION)
  SOURCE = ROOT.join("templates", "gracevista-3", "2026.08.14.8")
  DERIVED_FILES = %w[
    adjusted_text_bounds.json
    base_templete_text_frame_metadata.json
    base_text_bounds.json
    exporter-provenance.json
    inspection.json
    required_fonts.json
  ].freeze

  def test_候補は不合格14_10を上書きせず14_8から作るtemplate_onlyのimmutable_successorである
    manifest = read_json(CANDIDATE.join("manifest.json"))
    provenance = read_json(CANDIDATE.join("provenance.json"))

    assert_equal VERSION, manifest.fetch("version")
    assert_equal "2026.08.14.10", provenance.dig("immediatePredecessor", "version")
    refute_equal sha256(SOURCE.join("base_templete.ai")),
      sha256(CANDIDATE.join("base_templete.ai"))
    assert_equal true, provenance.dig("scope", "templateOnly")
    assert_equal false, provenance.dig("conversion", "commonApiChanged")
    assert_equal false, provenance.dig("conversion", "workerChanged")
    assert_equal false, provenance.dig("conversion", "illustratorRuntimeChanged")
    assert_equal false, provenance.dig("conversion", "databaseChanged")
    assert_equal false, provenance.dig("conversion", "demoStandardChanged")
    assert_equal false, manifest.fetch("activationPerformed")
    assert_equal false, manifest.fetch("releaseReady")
  end

  def test_物件名は20_305ptを基準に横線直上へ一列で下揃えする
    contract = read_json(CANDIDATE.join("canonical_render_contract.json"))
    policy = read_json(CANDIDATE.join("text_layout_policy.config.json"))
    repair = read_json(CANDIDATE.join("source_repair_contract.json"))
    transform = contract.dig("derivedBindings", "room_name", "displayValueTransform")
    room_policy = policy.dig("items", "room_name")
    bounds = repair.dig("repair", "logicalBounds", "room_name")

    assert_equal 12, transform.fetch("maximumLineLength")
    assert_equal 1, transform.fetch("maximumLines")
    assert_equal "^[^\\r\\n]+$", transform.fetch("outputPattern")
    refute transform.key?("preferredBreakPattern")
    assert_equal 1, room_policy.fetch("maxLines")
    assert_equal 1, room_policy.fetch("maxInputLines")
    assert_equal "BOTTOM", room_policy.fetch("verticalAlign")
    assert_equal false, room_policy.fetch("preserveSourceFramePlacement")
    assert_equal 20.305, repair.dig("repair", "textFrameStyles", "room_name", "size")
    assert_operator bounds.fetch("height"), :>=, 230
    assert_in_delta(-356.0, bounds.fetch("bottom"), 0.001)
    assert_operator repair.dig("repair", "separatorLine", "y"), :<, bounds.fetch("bottom")
  end

  def test_完了予定は長文対応の再配置を保ち元AIの高さへ補正する
    policy = read_json(CANDIDATE.join("text_layout_policy.config.json"))
    repair = read_json(CANDIDATE.join("source_repair_contract.json"))
    bounds = repair.dig("repair", "logicalBounds", "completion_date_and_is_it_done")

    assert_equal false,
      policy.dig("items", "completion_date_and_is_it_done", "preserveSourceFramePlacement")
    assert_equal({"x" => 688.0, "y" => -30.437},
      repair.dig("repair", "sourcePositions", "completion_date_and_is_it_done"))
    assert_in_delta(-26.812, bounds.fetch("top"), 0.001)
    assert_in_delta(-45.0, bounds.fetch("bottom"), 0.001)
  end

  def test_おすすめポイントは元AIと同じ一続きの11_265pt一行に結合する
    contract = read_json(CANDIDATE.join("canonical_render_contract.json"))
    policy = read_json(CANDIDATE.join("text_layout_policy.config.json"))
    repair = read_json(CANDIDATE.join("source_repair_contract.json"))
    bounds = repair.dig("repair", "logicalBounds")
    physical_targets = contract.dig("physicalRenderTargets", "textFrames")
    binding = contract.dig("derivedBindings", "selling_points_line")

    assert_equal %w[point1 point2 point3], binding.fetch("sources")
    assert_equal "point1", binding.fetch("target")
    assert_equal "　・", binding.fetch("separator")
    assert_includes physical_targets, "point1"
    refute_includes physical_targets, "point2"
    refute_includes physical_targets, "point3"
    assert policy.dig("items", "point1")
    refute policy.dig("items", "point2")
    refute policy.dig("items", "point3")
    assert_equal 11.265, repair.dig("repair", "textFrameStyles", "point1", "size")
    assert_operator bounds.dig("point1", "width"), :>=, 440
    refute bounds.key?("point2")
    refute bounds.key?("point3")
  end

  def test_その他ラベルと項目は新規貼替と同じ全高配置にする
    repair = read_json(CANDIDATE.join("source_repair_contract.json"))
    equipment_layout = repair.dig("repair", "equipmentOtherLayout")

    assert_equal "full_height_like_new_replace", equipment_layout.fetch("mode")
    assert_in_delta 51.676, equipment_layout.dig("libraryLabelBounds", "height"), 0.01
    assert_in_delta(-442.933, equipment_layout.dig("labelSlot", "centerY"), 0.01)
    assert_in_delta(-443.086, equipment_layout.dig("itemSlot", "centerY"), 0.01)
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
