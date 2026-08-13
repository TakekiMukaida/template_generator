# frozen_string_literal: true

require "digest"
require "json"
require "minitest/autorun"
require "pathname"

class Gracevista03V202608132SourceCandidateTest < Minitest::Test
  ROOT = Pathname(__dir__).parent
  VERSION = "2026.08.13.2"
  CANDIDATE = ROOT.join("templates", "gracevista-3", VERSION)
  PREDECESSOR = ROOT.join("templates", "gracevista-3", "2026.08.09.2")
  DERIVED_FILES = %w[
    adjusted_text_bounds.json
    base_templete_text_frame_metadata.json
    base_text_bounds.json
    exporter-provenance.json
    inspection.json
    required_fonts.json
  ].freeze

  def test_candidateはgracevista固有のimmutable_successorである
    manifest = read_json(CANDIDATE.join("manifest.json"))
    provenance = read_json(CANDIDATE.join("provenance.json"))
    repair = read_json(CANDIDATE.join("source_repair_contract.json"))

    assert_equal VERSION, manifest.fetch("version")
    assert_equal VERSION, provenance.fetch("version")
    assert_equal VERSION, repair.fetch("version")
    assert_equal "2026.08.09.2",
      provenance.dig("immediatePredecessor", "version")
    refute_equal sha256(PREDECESSOR.join("base_templete.ai")),
      sha256(CANDIDATE.join("base_templete.ai"))
    assert_equal false, provenance.dig("conversion", "sharedRuntimeChanged")
    assert_equal false, provenance.dig("conversion", "commonApiChanged")
    assert_equal "80198e3e3a35630a938c98c59dfea1ba0d3607be",
      manifest.fetch("sourceCommit")
    assert_equal manifest.fetch("sourceCommit"),
      provenance.dig("generator", "sourceCommit")
    assert_equal false, manifest.fetch("activationPerformed")
    assert_equal false, manifest.fetch("releaseReady")
  end

  def test_物件名は元デザインの縦組み位置を維持して2行入力を許容する
    policy = read_json(CANDIDATE.join("text_layout_policy.config.json"))
    repair = read_json(CANDIDATE.join("source_repair_contract.json"))
    room_name = policy.dig("items", "room_name")

    assert_equal "CENTER", room_name.fetch("horizontalAlign")
    assert_equal "TOP", room_name.fetch("verticalAlign")
    assert_equal 2, room_name.fetch("maxLines")
    assert_equal 2, room_name.fetch("maxInputLines")
    assert_equal false, room_name.fetch("allowWrap")
    assert_equal true, room_name.fetch("preserveSourceFramePlacement")
    assert_equal({"x" => 83.442, "y" => -248.252},
      repair.dig("repair", "sourcePositions", "room_name"))
  end

  def test_おすすめポイントは南東向き帯の3項目で文字サイズと位置を揃える
    policy = read_json(CANDIDATE.join("text_layout_policy.config.json"))
    repair = read_json(CANDIDATE.join("source_repair_contract.json"))
    point_items = %w[point1 point2 point3].map do |name|
      policy.dig("items", name)
    end

    point_items.each do |item|
      assert_equal "selling_points", item.fetch("sharedFontGroup")
      assert_equal "CENTER", item.fetch("horizontalAlign")
      assert_equal "MIDDLE", item.fetch("verticalAlign")
      assert_equal false, item.fetch("preserveSourceFramePlacement")
      assert_equal false, item.fetch("reuseSourceFrame")
      assert_equal 7, item.fetch("minSize")
      assert_equal ["・"], item.dig("templateValuePattern", "stripInputPrefixes")
      assert_equal "・", item.dig("templateValuePattern", "prefix")
    end

    bounds = repair.dig("repair", "logicalBounds").values_at(
      "point1",
      "point2",
      "point3",
    )
    assert_equal [70.0, 170.0, 185.0], bounds.map { |item| item.fetch("width") }
    assert_equal [-426.0], bounds.map { |item| item.fetch("top") }.uniq
    assert_equal [-448.0], bounds.map { |item| item.fetch("bottom") }.uniq
  end

  def test_リノベーション帯は元デザインの短い表記へ正規化する
    policy = read_json(CANDIDATE.join("text_layout_policy.config.json"))
    normalization = policy.dig(
      "items",
      "renovation_summary_inline",
      "displayValueNormalization",
    )

    assert_equal "gracevista_renovation_summary_inline_v3",
      normalization.fetch("rule")
    assert_equal "$1 〈$3$4〉", normalization.fetch("replacement")
    assert_equal "新規リノベーション 〈令和9年1月下旬完了予定〉",
      normalize_renovation_summary(
        "新規リノベーション\n物件\u001f令和9年1月下旬\u001f完了予定",
        normalization,
      )
    assert_equal "新規リノベーション 〈令和9年1月下旬完了予定〉",
      normalize_renovation_summary(
        "新規リノベーション物件\u001f令和9年1月下旬\u001f完了予定",
        normalization,
      )
  end

  def test_life_informationは施設名を太字にして行間を均一にする
    policy = read_json(CANDIDATE.join("text_layout_policy.config.json"))
    repair = read_json(CANDIDATE.join("source_repair_contract.json"))
    name = policy.dig("items", "life_information_name")
    distance = policy.dig("items", "life_information_distance")

    assert_equal "life_information", name.fetch("sharedFontGroup")
    assert_equal "life_information", distance.fetch("sharedFontGroup")
    assert_equal 0, name.fetch("sharedFontPriority")
    assert_equal 0, distance.fetch("sharedFontPriority")
    assert_equal 5, name.fetch("maxLines")
    assert_equal 5, distance.fetch("maxLines")
    assert_equal 22.672,
      repair.dig("repair", "textFrameStyles", "life_information_name", "leading")
    assert_equal 22.672,
      repair.dig("repair", "textFrameStyles", "life_information_distance", "leading")
    assert_equal "GenWanMin2JP-SB",
      repair.dig(
        "repair",
        "textFrameStyles",
        "life_information_name",
        "postScriptName",
      )
    assert_equal 11.336, repair.dig("repair", "lifeInformation", "rowOffsetPt")
  end

  def test_改修済み設備の埋込契約を維持する
    slots = read_json(CANDIDATE.join("equipment_slot_contract.json"))
    fixed = read_json(CANDIDATE.join("fixed_equipment_layer_contract.json"))

    assert_equal true, slots.fetch("runtimeReady")
    assert_equal "embedded_library_slots_v1", slots.fetch("sourceMode")
    assert_operator slots.dig("componentCounts", "items"), :>=, 10
    assert_equal "__equipment_output__", slots.dig("layers", "output")
    assert_equal "改修済み設備", fixed.dig("layer", "name")
    assert_equal true, fixed.dig("layer", "visible")
    assert_equal true, fixed.dig("layer", "printable")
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

  def test_local_gate結果はstatic_passとして固定される
    manifest = read_json(CANDIDATE.join("manifest.json"))
    provenance = read_json(CANDIDATE.join("provenance.json"))
    validation = manifest.fetch("validation")

    assert_equal "STATIC_PASS_VM_PENDING", manifest.fetch("releaseState")
    assert_equal "STATIC_PASS_VM_PENDING", provenance.fetch("releaseState")
    assert_equal "STATIC_PASS", provenance.dig("localValidation", "status")
    assert_equal "pass", validation.fetch("gate1LocalIllustrator")
    assert_equal "pass", validation.fetch("gate2ActualAdapter")
    assert_equal 16, validation.fetch("gate3ProcessFreshCases")
    assert_equal 0, validation.fetch("gate3RepeatRasterAe")
    assert_equal "pass", validation.fetch("sellingPointsVisual")
    assert_equal [11.265], validation.fetch("sellingPointsFontSizes").uniq
    assert_equal "pass", validation.fetch("lifeInformationVisual")
    assert_equal "GenWanMin2JP-SB",
      validation.fetch("lifeInformationNameFont")
    assert_equal "GenWanMin2JP-R",
      validation.fetch("lifeInformationDistanceFont")
    assert_equal "pass", validation.fetch("equipmentVisual")
    assert_equal 7, validation.fetch("equipmentImportedComponents")
    assert_equal 0, validation.fetch("warningCount")
    assert_equal 0, validation.fetch("errorCount")
    assert_equal 0, validation.fetch("fallbackCount")
    assert_equal 0, validation.fetch("overflowCount")
    assert_equal "not_required_template_local_change",
      validation.fetch("demoStandardLegacyRegression")
  end

  private

  def normalize_renovation_summary(raw_value, policy)
    match = Regexp.new(policy.fetch("inputPattern")).match(raw_value)
    return nil unless match && match.begin(0).zero? && match[0] == raw_value

    normalized = "#{match[1]} 〈#{match[3]}#{match[4]}〉"
    return nil unless Regexp.new(policy.fetch("normalizedPattern")).match?(normalized)

    normalized
  end

  def read_json(path)
    JSON.parse(path.read)
  end

  def sha256(path)
    Digest::SHA256.file(path).hexdigest
  end
end
