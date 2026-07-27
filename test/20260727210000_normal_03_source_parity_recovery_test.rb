# frozen_string_literal: true

require "digest"
require "json"
require "minitest/autorun"
require "pathname"

class Normal03SourceParityRecoveryTest < Minitest::Test
  ROOT = Pathname(__dir__).parent
  ACTIVE_VERSION = "2026.07.26.6"
  RECOVERY_SOURCE_VERSION = "2026.07.26.4"
  VERSION = "2026.07.27.1"
  ACTIVE = ROOT.join("templates", "normal-03", ACTIVE_VERSION)
  RECOVERY_SOURCE = ROOT.join(
    "templates",
    "normal-03",
    RECOVERY_SOURCE_VERSION,
  )
  CANDIDATE = ROOT.join("templates", "normal-03", VERSION)
  WORK = ROOT.join("work", "normal-03-#{VERSION}-candidate")
  DERIVED = WORK.join("derived")
  ACTIVE_AI_SHA256 =
    "1a81e5b50266865e4b57e2f833a5aca4d1469527e3ee9b3689684f55f8182ad0"
  RECOVERY_AI_SHA256 =
    "97eb6cb45eaba8477d06d24be0f6d1a059fc972ebe7638b3bf8b5f896d1f6589"
  SOURCE_PARITY_FILES = %w[
    base_templete.ai
    canonical_render_contract.json
    cross_platform_text_compensation.json
    equipment-audit.config.json
    equipment-color-audit.config.json
    equipment-fixtures.config.json
    equipment_slot_contract.json
    export-clean-pdf.config.json
    fixed_raster_contract.json
    fixed_text_clearance_contract.json
    gate1.config.json
    image_layer_contract.json
    image_replace.config.json
    property-version-audit.config.json
    property_version_slot_contract.json
    strict-audit.config.json
    text_layout_policy.config.json
    thumbnail.jpg
  ].freeze
  EXPECTED_POINT_BACKGROUNDS = {
    "point1" => {
      "left" => 204.222,
      "top" => -389.744,
      "right" => 327.17,
      "bottom" => -405.637,
    },
    "point2_point3_display" => {
      "left" => 329.805,
      "top" => -389.954,
      "right" => 494.106,
      "bottom" => -405.427,
    },
  }.freeze
  POINT_BACKGROUND_OBJECT_NAMES = {
    "point1" => "fixed_point1_background",
    "point2_point3_display" => "fixed_point2_point3_background",
  }.freeze
  EXPECTED_ROOM_SIZE_UNIT = {
    "left" => 612.196,
    "top" => -437.704,
    "right" => 619.919,
    "bottom" => -445.712,
  }.freeze

  def test_candidateは現行版を上書きしない元ネタ一致後継である
    manifest = read_json(CANDIDATE.join("manifest.json"))
    provenance = read_json(CANDIDATE.join("provenance.json"))

    assert_equal VERSION, manifest.fetch("version")
    assert_equal ACTIVE_VERSION, provenance.fetch("predecessorVersion")
    assert_equal(
      RECOVERY_SOURCE_VERSION,
      provenance.fetch("recoverySourceVersion"),
    )
    assert_equal ACTIVE_AI_SHA256, sha256(ACTIVE.join("base_templete.ai"))
    assert_equal RECOVERY_AI_SHA256, sha256(CANDIDATE.join("base_templete.ai"))
    assert_equal false, manifest.fetch("releaseReady")
    assert_equal false, manifest.fetch("releaseEligibility")
    assert_equal false, manifest.fetch("activationPerformed")
    assert_equal false, provenance.fetch("commonRuntimeChangedForThisVersion")
  end

  def test_AIと元ネタ一致sidecarを既知の正常版から復元する
    SOURCE_PARITY_FILES.each do |relative_path|
      assert_equal(
        sha256(RECOVERY_SOURCE.join(relative_path)),
        sha256(CANDIDATE.join(relative_path)),
        relative_path,
      )
    end
  end

  def test_物件名とおすすめポイントは元ネタと同じ一行領域を使う
    policy = read_json(CANDIDATE.join("text_layout_policy.config.json"))
    room_name = policy.dig("items", "room_name")
    point1 = policy.dig("items", "point1")
    point23 = policy.dig("items", "point2_point3_display")

    assert_equal "POINTTEXT", room_name.fetch("textType")
    assert_equal 1, room_name.fetch("maxLines")
    assert_equal false, room_name.fetch("allowWrap")
    assert_equal true, room_name.fetch("collapseInputLineBreaks")
    [point1, point23].each do |point|
      assert_equal "POINTTEXT", point.fetch("textType")
      assert_equal 1, point.fetch("maxLines")
      assert_equal false, point.fetch("allowWrap")
      assert_equal true, point.fetch("preserveSourceTextRuns")
    end
  end

  def test_白背景と平方メートル固定文字の寸法を元ネタへ戻す
    contract = read_json(
      CANDIDATE.join("fixed_text_clearance_contract.json"),
    )
    backgrounds = contract.dig("pointHighlights", "items").to_h do |item|
      [item.fetch("targetName"), item.fetch("visibleBounds")]
    end
    unit = contract.dig("fixedSuffixes", "room_size")

    assert_equal EXPECTED_POINT_BACKGROUNDS, backgrounds
    assert_equal "m²", unit.fetch("display")
    assert_equal "fixed_room_size_unit", unit.fetch("objectName")
    assert_equal EXPECTED_ROOM_SIZE_UNIT, unit.fetch("visibleBounds")
    assert_equal false, unit.fetch("runtimeReplaceable")
  end

  def test_間取り_販売価格_完成予定日は元文字runを保持する
    policy = read_json(CANDIDATE.join("text_layout_policy.config.json"))

    %w[room_type price completion_date_and_is_it_done].each do |name|
      assert_equal(
        true,
        policy.dig("items", name, "preserveSourceTextRuns"),
        name,
      )
    end
    assert_equal(
      true,
      policy.dig(
        "items",
        "completion_date_and_is_it_done",
        "preserveSourceCharacterTransforms",
      ),
    )
    assert_equal "RIGHT", policy.dig("items", "price", "horizontalAlign")
    assert_equal "MIDDLE", policy.dig("items", "price", "verticalAlign")
  end

  def test_派生監査は固定装飾と元文字形状を検出する
    metadata = read_json(
      DERIVED.join("base_templete_text_frame_metadata.json"),
    )
    page_items = metadata.fetch("pageItems")

    assert_named_item(
      page_items,
      "fixed_room_size_unit",
      "CompoundPathItem",
      EXPECTED_ROOM_SIZE_UNIT,
    )
    EXPECTED_POINT_BACKGROUNDS.each do |target_name, bounds|
      assert_named_item(
        page_items,
        POINT_BACKGROUND_OBJECT_NAMES.fetch(target_name),
        "PathItem",
        bounds,
      )
    end
    room_type = named_text_frame(page_items, "room_type")
    assert_equal "3LDK", room_type.fetch("contents")
    assert_in_delta 33.191, room_type.fetch("width"), 0.002
    assert_in_delta 18.571, room_type.fetch("height"), 0.002
  end

  def test_元ネタ一致モードの白背景監査が合格する
    report = read_json(
      WORK.join(
        "evidence",
        "local-static",
        "point-background-source-parity-audit.json",
      ),
    )

    assert_equal "pass", report.fetch("status")
    assert_equal [], report.fetch("issues")
    assert report.fetch("items").all? do |item|
      item.fetch("sourceParityTextMatches") == true
    end
  end

  private

  def assert_named_item(page_items, name, typename, visible_bounds)
    matches = page_items.select { |item| item["name"] == name }

    assert_equal 1, matches.length, name
    item = matches.fetch(0)
    assert_equal typename, item.fetch("typename"), name
    assert_equal visible_bounds, rounded_bounds(item.fetch("visibleBounds")), name
  end

  def named_text_frame(page_items, name)
    matches = page_items.select do |item|
      item["name"] == name && item["typename"] == "TextFrame"
    end

    assert_equal 1, matches.length, name
    matches.fetch(0)
  end

  def read_json(path)
    JSON.parse(path.read)
  end

  def rounded_bounds(bounds)
    bounds.transform_values { |value| value.round(3) }
  end

  def sha256(path)
    Digest::SHA256.file(path).hexdigest
  end
end
