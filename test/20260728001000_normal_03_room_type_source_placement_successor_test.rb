# frozen_string_literal: true

require "digest"
require "json"
require "minitest/autorun"
require "pathname"

class Normal03RoomTypeSourcePlacementSuccessorTest < Minitest::Test
  ROOT = Pathname(__dir__).parent
  PREDECESSOR_VERSION = "2026.07.27.2"
  VERSION = "2026.07.27.3"
  PREDECESSOR = ROOT.join("templates", "normal-03", PREDECESSOR_VERSION)
  CANDIDATE = ROOT.join("templates", "normal-03", VERSION)
  WORK = ROOT.join("work", "normal-03-#{VERSION}-candidate")
  EXPECTED_AI_SHA256 =
    "97eb6cb45eaba8477d06d24be0f6d1a059fc972ebe7638b3bf8b5f896d1f6589"
  EXPECTED_SOURCE_COMMIT = "43652c9a0f3afaaff65b01bc808c80117ecbab1c"
  EXPECTED_ROOM_TYPE_LEFT = 528.971
  ROOM_TYPE_LOGICAL_RIGHT = 563.0
  GLYPH_OPTICAL_LEFT_TOLERANCE = 0.1

  def test_candidateは不採用候補を上書きしないimmutable_successorである
    manifest = read_json(CANDIDATE.join("manifest.json"))
    provenance = read_json(CANDIDATE.join("provenance.json"))

    assert_equal VERSION, manifest.fetch("version")
    assert_equal PREDECESSOR_VERSION, provenance.fetch("predecessorVersion")
    assert_equal EXPECTED_AI_SHA256, sha256(CANDIDATE.join("base_templete.ai"))
    assert_equal false, manifest.fetch("releaseReady")
    assert_equal false, manifest.fetch("releaseApproved")
    assert_equal false, manifest.fetch("activationPerformed")
    assert_equal false, provenance.fetch("commonRuntimeChangedForThisVersion")
    assert_equal EXPECTED_SOURCE_COMMIT, manifest.fetch("sourceCommit")
    assert_equal true, provenance.fetch("sourceCommitBacked")
  end

  def test_room_typeの元frame位置保持以外のpolicyを変えない
    predecessor = read_json(
      PREDECESSOR.join("text_layout_policy.config.json"),
    )
    candidate = read_json(CANDIDATE.join("text_layout_policy.config.json"))
    predecessor_item = predecessor.dig("items", "room_type")
    candidate_item = candidate.dig("items", "room_type")

    assert_equal predecessor.except("items"), candidate.except("items")
    assert_equal(
      predecessor.fetch("items").except("room_type"),
      candidate.fetch("items").except("room_type"),
    )
    assert_equal(
      predecessor_item.except("preserveSourceFramePlacement"),
      candidate_item.except("preserveSourceFramePlacement"),
    )
    assert_equal false, predecessor_item.fetch("preserveSourceFramePlacement")
    assert_equal true, candidate_item.fetch("preserveSourceFramePlacement")
  end

  def test_4ldkの左端を元aiのframe位置へ戻して論理枠内へ収める
    room_type = output_item("eclair-komatsushima-301", "room_type")

    assert_equal "4LDK", room_type.fetch("finalText")
    assert_in_delta(
      EXPECTED_ROOM_TYPE_LEFT,
      room_type.dig("position", "x"),
      GLYPH_OPTICAL_LEFT_TOLERANCE,
    )
    assert_in_delta(
      EXPECTED_ROOM_TYPE_LEFT,
      room_type.dig("visibleBounds", "left"),
      GLYPH_OPTICAL_LEFT_TOLERANCE,
    )
    assert_operator(
      room_type.dig("visibleBounds", "right"),
      :<=,
      ROOM_TYPE_LOGICAL_RIGHT + 0.002,
    )
    assert_equal true, room_type.fetch("fits")
    assert_nil room_type["warning"]
    assert_equal(
      true,
      room_type.dig(
        "appliedStyle",
        "layoutPolicy",
        "preserveSourceFramePlacement",
      ),
    )
    assert_in_delta(
      EXPECTED_ROOM_TYPE_LEFT,
      room_type.dig(
        "appliedStyle",
        "sourceFrameMatched",
        "position",
        "x",
      ),
      0.002,
    )
  end

  def test_1桁系間取りでも元frame位置を保持して見た目を壊さない
    room_type = output_item("chisan-ichijoji-307", "room_type")

    assert_equal "2LDK", room_type.fetch("finalText")
    assert_in_delta(
      EXPECTED_ROOM_TYPE_LEFT,
      room_type.dig("position", "x"),
      GLYPH_OPTICAL_LEFT_TOLERANCE,
    )
    assert_equal true, room_type.fetch("fits")
    assert_nil room_type["warning"]
  end

  private

  def output_item(case_name, item_name)
    read_json(
      WORK.join(
        "local-layout-jobs",
        case_name,
        "output",
        "adjusted_text_bounds.json",
      ),
    ).dig("items", item_name)
  end

  def read_json(path)
    JSON.parse(path.read)
  end

  def sha256(path)
    Digest::SHA256.file(path).hexdigest
  end
end
