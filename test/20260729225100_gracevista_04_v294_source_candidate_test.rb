# frozen_string_literal: true

require "digest"
require "json"
require "minitest/autorun"
require "pathname"

class Gracevista04V294SourceCandidateTest < Minitest::Test
  ROOT = Pathname(__dir__).parent
  VERSION = "2026.07.29.4"
  CANDIDATE = ROOT.join("templates/gracevista-4", VERSION)
  V293_SHA =
    "ec9406da10921759309af747719135cfb9e8b2ef504747e8c840887bdfe50adb"

  def test_v293をbyte不変にしてsource実測geometryだけを合わせる
    manifest = read_json(CANDIDATE.join("manifest.json"))
    repair = read_json(CANDIDATE.join("source_repair_contract.json"))

    assert_equal V293_SHA,
      sha256(ROOT.join("templates/gracevista-4/2026.07.29.3/base_templete.ai"))
    assert_equal VERSION, manifest.fetch("version")
    assert_equal V293_SHA, repair.dig("immediatePredecessor", "sha256")
    assert_in_delta 0.1387600004673,
      repair.dig("repair", "nameStrokeWeightPt"), 0.000000001
    assert_equal [43.662109375, -259.015625],
      repair.dig("repair", "namePositionPt")
    assert_equal [68.662109375, -268.015625],
      repair.dig("repair", "distancePositionPt")
    assert_equal false, manifest.fetch("releaseReady")
  end

  def test_source_bundle_hashとsource_derived分離
    manifest = read_json(CANDIDATE.join("manifest.json"))
    manifest.fetch("files").merge(manifest.fetch("sidecarFiles")).each do |name, expected|
      path = CANDIDATE.join(name)
      assert path.file?, name
      assert_equal expected, sha256(path), name
    end
    %w[
      adjusted_text_bounds.json
      base_templete_text_frame_metadata.json
      base_text_bounds.json
      exporter-provenance.json
      inspection.json
      required_fonts.json
      evidence
    ].each { |name| refute CANDIDATE.join(name).exist?, name }
  end

  private

  def read_json(path)
    JSON.parse(path.read)
  end

  def sha256(path)
    Digest::SHA256.file(path).hexdigest
  end
end
