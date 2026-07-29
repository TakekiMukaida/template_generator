# frozen_string_literal: true

require "digest"
require "json"
require "minitest/autorun"
require "pathname"

class Gracevista04V295SourceCandidateTest < Minitest::Test
  ROOT = Pathname(__dir__).parent
  VERSION = "2026.07.29.5"
  CANDIDATE = ROOT.join("templates/gracevista-4", VERSION)
  V294_SHA =
    "98e0860e1bd373ab3c18b1f7f6804b3f4902f0c429a9edb851b7789fd129039e"

  def test_v294をbyte不変にしてsource_body_baselineだけを合わせる
    manifest = read_json(CANDIDATE.join("manifest.json"))
    repair = read_json(CANDIDATE.join("source_repair_contract.json"))

    assert_equal V294_SHA,
      sha256(ROOT.join("templates/gracevista-4/2026.07.29.4/base_templete.ai"))
    assert_equal VERSION, manifest.fetch("version")
    assert_equal V294_SHA, repair.dig("immediatePredecessor", "sha256")
    assert_equal 0, repair.dig("repair", "nameBaselineShiftPt")
    assert_equal 0, repair.dig("repair", "distanceBaselineShiftPt")
    assert_in_delta 2.2737500667572,
      repair.dig("repair", "fixedBulletBaselineShiftPt"), 0.000000001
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
