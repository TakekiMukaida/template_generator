# frozen_string_literal: true

require "digest"
require "json"
require "minitest/autorun"
require "pathname"

class Gracevista03V202608143SourceCandidateTest < Minitest::Test
  ROOT = Pathname(__dir__).parent
  VERSION = "2026.08.14.3"
  CANDIDATE = ROOT.join("templates", "gracevista-3", VERSION)
  PREDECESSOR = ROOT.join("templates", "gracevista-3", "2026.08.13.2")
  KANJI_DIGITS = {
    "0" => "○", "1" => "一", "2" => "二", "3" => "三", "4" => "四",
    "5" => "五", "6" => "六", "7" => "七", "8" => "八", "9" => "九",
    "０" => "○", "１" => "一", "２" => "二", "３" => "三", "４" => "四",
    "５" => "五", "６" => "六", "７" => "七", "８" => "八", "９" => "九",
  }.freeze
  DERIVED_FILES = %w[
    adjusted_text_bounds.json
    base_templete_text_frame_metadata.json
    base_text_bounds.json
    exporter-provenance.json
    inspection.json
    required_fonts.json
  ].freeze

  def test_candidateは現行版のimmutable_successorである
    manifest = read_json(CANDIDATE.join("manifest.json"))
    provenance = read_json(CANDIDATE.join("provenance.json"))

    assert_equal VERSION, manifest.fetch("version")
    assert_equal "2026.08.13.2", provenance.dig("immediatePredecessor", "version")
    refute_equal sha256(PREDECESSOR.join("base_templete.ai")),
      sha256(CANDIDATE.join("base_templete.ai"))
    assert_equal true, provenance.dig("conversion", "commonApiChanged")
    assert_equal false, provenance.dig("conversion", "workerChanged")
    assert_equal false, provenance.dig("conversion", "illustratorRuntimeChanged")
    assert_equal false, provenance.dig("conversion", "databaseChanged")
    assert_equal false, provenance.dig("conversion", "demoStandardChanged")
    assert_equal false, manifest.fetch("activationPerformed")
    assert_equal false, manifest.fetch("releaseReady")
  end

  def test_物件名と漢数字部屋番号は横線の上下へ別枠で描画する
    contract = read_json(CANDIDATE.join("canonical_render_contract.json"))
    policy = read_json(CANDIDATE.join("text_layout_policy.config.json"))
    repair = read_json(CANDIDATE.join("source_repair_contract.json"))
    binding = contract.fetch("canonicalBindings").fetch("room_name")
    room_number = contract.fetch("derivedBindings").fetch("room_number")

    assert_equal "derived_input", binding.fetch("kind")
    assert_equal %w[room_name room_number], binding.fetch("derivedTargets")
    assert_equal "room_name", contract.dig("derivedBindings", "room_name", "target")
    assert_equal "regex_capture_balanced_lines",
      contract.dig("derivedBindings", "room_name", "displayValueTransform", "operation")
    assert_equal 7,
      contract.dig("derivedBindings", "room_name", "displayValueTransform", "maximumLineLength")
    assert_equal 2,
      contract.dig("derivedBindings", "room_name", "displayValueTransform", "maximumLines")
    assert_equal "room_number", room_number.fetch("target")
    assert_equal "regex_capture_character_map",
      room_number.dig("displayValueTransform", "operation")
    assert_equal 2, room_number.dig("displayValueTransform", "captureGroup")
    assert_equal KANJI_DIGITS,
      room_number.dig("displayValueTransform", "characterMap")
    assert_equal "号室", room_number.dig("displayValueTransform", "suffix")

    assert_equal 2, policy.dig("items", "room_name", "maxInputLines")
    assert_equal 2, policy.dig("items", "room_name", "maxLines")
    assert_nil policy.dig("items", "room_name", "displayValueNormalization")
    assert_equal 1, policy.dig("items", "room_number", "maxInputLines")
    assert_equal({"x" => 83.442, "y" => -248.252},
      repair.dig("repair", "sourcePositions", "room_name"))
    assert_equal({"x" => 83.442, "y" => -374.792},
      repair.dig("repair", "sourcePositions", "room_number"))
    assert_operator repair.dig("repair", "separatorLine", "y"), :<,
      repair.dig("repair", "sourcePositions", "room_name", "y")
    assert_operator repair.dig("repair", "separatorLine", "y"), :>,
      repair.dig("repair", "sourcePositions", "room_number", "y")
  end

  def test_リノベーション見出しと完了日は元デザインの大小を別枠で保つ
    contract = read_json(CANDIDATE.join("canonical_render_contract.json"))
    policy = read_json(CANDIDATE.join("text_layout_policy.config.json"))
    repair = read_json(CANDIDATE.join("source_repair_contract.json"))

    assert_includes contract.dig("physicalRenderTargets", "textFrames"),
      "property_type"
    assert_includes contract.dig("physicalRenderTargets", "textFrames"),
      "completion_date_and_is_it_done"
    assert_equal ["property_type"],
      contract.dig("derivedBindings", "property_type", "sources")
    assert_equal %w[completion_date is_it_done],
      contract.dig("derivedBindings", "completion_date_and_is_it_done", "sources")
    assert_operator policy.dig("items", "property_type", "minSize"), :>=, 10.5
    assert_operator repair.dig("repair", "textFrameStyles", "property_type", "size"), :>,
      repair.dig("repair", "textFrameStyles", "completion_date_and_is_it_done", "size")
    assert_operator repair.dig("repair", "logicalBounds", "completion_date_and_is_it_done", "right"),
      :>=, 828.0
  end

  def test_life_informationは各施設名に黒四角を付け距離を右へ字下げする
    contract = read_json(CANDIDATE.join("canonical_render_contract.json"))
    policy = read_json(CANDIDATE.join("text_layout_policy.config.json"))
    repair = read_json(CANDIDATE.join("source_repair_contract.json"))

    assert_equal "derived_input",
      contract.dig("canonicalBindings", "life_information_name", "kind")
    assert_equal "prefix_nonempty_lines",
      contract.dig(
        "derivedBindings",
        "life_information_name",
        "displayValueTransform",
        "operation",
      )
    assert_equal "■ ",
      contract.dig(
        "derivedBindings",
        "life_information_name",
        "displayValueTransform",
        "prefix",
      )
    refute_includes contract.dig("physicalRenderTargets", "fixedDecorations"),
      "life_information_bullets_fixed"
    assert_equal "LEFT", policy.dig("items", "life_information_name", "horizontalAlign")
    assert_equal "LEFT", policy.dig("items", "life_information_distance", "horizontalAlign")
    assert_equal 22.672,
      repair.dig("repair", "textFrameStyles", "life_information_name", "leading")
    assert_equal 22.672,
      repair.dig("repair", "textFrameStyles", "life_information_distance", "leading")
    assert_equal 6, policy.dig("items", "life_information_name", "maxInputLines")
    assert_equal 6, policy.dig("items", "life_information_distance", "maxInputLines")
    assert_operator repair.dig("repair", "sourcePositions", "life_information_distance", "x"),
      :>, repair.dig("repair", "sourcePositions", "life_information_name", "x")
  end

  def test_おすすめポイントは実物17文字を収める3等分枠である
    repair = read_json(CANDIDATE.join("source_repair_contract.json"))

    %w[point1 point2 point3].each do |name|
      assert_equal 130.0, repair.dig("repair", "logicalBounds", name, "width")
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
