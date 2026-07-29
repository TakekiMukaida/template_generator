# frozen_string_literal: true

require "digest"
require "json"
require "minitest/autorun"
require "pathname"

class Gracevista04V293SourceCandidateTest < Minitest::Test
  ROOT = Pathname(__dir__).parent
  VERSION = "2026.07.29.3"
  CANDIDATE = ROOT.join("templates/gracevista-4", VERSION)
  V292_SHA =
    "db97370390a4453657733449376e61bc48ee0e5f71fa08828b4fbd3ca07869a2"

  def test_v292をbyte不変にしてbody_colorだけをsourceへ合わせる
    manifest = read_json(CANDIDATE.join("manifest.json"))
    repair = read_json(CANDIDATE.join("source_repair_contract.json"))

    assert_equal V292_SHA,
      sha256(ROOT.join("templates/gracevista-4/2026.07.29.2/base_templete.ai"))
    assert_equal VERSION, manifest.fetch("version")
    assert_equal V292_SHA, repair.dig("immediatePredecessor", "sha256")
    assert_equal "C=0 M=0 Y=0 K=90", repair.dig("repair", "nameFillSpot")
    assert_equal "C=0 M=0 Y=0 K=90", repair.dig("repair", "nameStrokeSpot")
    assert_equal "C=0 M=0 Y=0 K=90", repair.dig("repair", "distanceFillSpot")
    assert_equal "NoColor", repair.dig("repair", "distanceStroke")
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
