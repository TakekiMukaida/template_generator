# frozen_string_literal: true

require "digest"
require "json"
require "minitest/autorun"
require "pathname"

class Gracevista03V202608148SourceCandidateTest < Minitest::Test
  ROOT = Pathname(__dir__).parent
  VERSION = "2026.08.14.8"
  CANDIDATE = ROOT.join("templates", "gracevista-3", VERSION)
  PREDECESSOR = ROOT.join("templates", "gracevista-3", "2026.08.14.3")
  PREFERRED_BREAK_PATTERN = "(?<=[ァ-ヶー])(?=[一-龠々０-９])"
  DERIVED_FILES = %w[
    adjusted_text_bounds.json
    base_templete_text_frame_metadata.json
    base_text_bounds.json
    exporter-provenance.json
    inspection.json
    required_fonts.json
  ].freeze

  def test_candidateは不合格候補14_3を変更せず作るimmutable_successorである
    manifest = read_json(CANDIDATE.join("manifest.json"))
    provenance = read_json(CANDIDATE.join("provenance.json"))

    assert_equal VERSION, manifest.fetch("version")
    assert_equal "2026.08.14.3", provenance.dig("immediatePredecessor", "version")
    refute_equal sha256(PREDECESSOR.join("base_templete.ai")),
      sha256(CANDIDATE.join("base_templete.ai"))
    assert_equal false, provenance.dig("conversion", "workerChanged")
    assert_equal false, provenance.dig("conversion", "illustratorRuntimeChanged")
    assert_equal false, provenance.dig("conversion", "databaseChanged")
    assert_equal false, provenance.dig("conversion", "demoStandardChanged")
    assert_equal false, manifest.fetch("activationPerformed")
    assert_equal false, manifest.fetch("releaseReady")
  end

  def test_物件名はフォントサイズを維持した縦長領域で語境界改行する
    contract = read_json(CANDIDATE.join("canonical_render_contract.json"))
    repair = read_json(CANDIDATE.join("source_repair_contract.json"))
    transform = contract.dig(
      "derivedBindings",
      "room_name",
      "displayValueTransform",
    )

    assert_equal PREFERRED_BREAK_PATTERN, transform.fetch("preferredBreakPattern")
    assert_equal 7, transform.fetch("maximumLineLength")
    assert_equal 2, transform.fetch("maximumLines")
    assert_equal 20.305, repair.dig("repair", "textFrameStyles", "room_name", "size")
    assert_operator repair.dig("repair", "logicalBounds", "room_name", "height"), :>=, 170
    assert_equal(-248.252, repair.dig("repair", "sourcePositions", "room_name", "y"))
    assert_equal false, read_json(CANDIDATE.join("text_layout_policy.config.json")).dig(
      "items", "room_name", "preserveSourceFramePlacement"
    )
    assert_equal(-360.967, repair.dig("repair", "separatorLine", "y"))
    assert_operator repair.dig("repair", "sourcePositions", "room_number", "y"), :<,
      repair.dig("repair", "separatorLine", "y")
  end

  def test_駅は表示パターンで駅名と一体描画して差し替え後も残す
    policy = read_json(CANDIDATE.join("text_layout_policy.config.json"))
    gate1 = read_json(CANDIDATE.join("gate1.config.json"))
    repair = read_json(CANDIDATE.join("source_repair_contract.json"))

    assert_equal "「", policy.dig("items", "station_name", "templateValuePattern", "prefix")
    assert_equal "」駅", policy.dig("items", "station_name", "templateValuePattern", "suffix")
    assert_includes gate1.fetch("fixedTextTargets"), "station_name_suffix"
    assert_equal true, repair.dig("repair", "stationSuffixRenderedByValuePattern")
    assert_equal "「南行徳」", repair.dig("repair", "sourceTexts", "station_name")
  end

  def test_完了予定日は元AIの高さを保持する
    policy = read_json(CANDIDATE.join("text_layout_policy.config.json"))
    repair = read_json(CANDIDATE.join("source_repair_contract.json"))

    assert_equal false,
      policy.dig("items", "completion_date_and_is_it_done", "preserveSourceFramePlacement")
    assert_equal({"x" => 688.0, "y" => -30.437},
      repair.dig("repair", "sourcePositions", "completion_date_and_is_it_done"))
    assert_equal 7.869,
      repair.dig("repair", "textFrameStyles", "completion_date_and_is_it_done", "size")
    assert_in_delta(-30.062,
      repair.dig("repair", "logicalBounds", "completion_date_and_is_it_done", "top"), 0.001)
    assert_operator repair.dig(
      "repair", "logicalBounds", "completion_date_and_is_it_done", "width"
    ), :>=, 142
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
