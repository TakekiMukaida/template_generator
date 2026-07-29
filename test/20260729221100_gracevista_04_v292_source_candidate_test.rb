# frozen_string_literal: true

require "digest"
require "json"
require "minitest/autorun"
require "pathname"

class Gracevista04V292SourceCandidateTest < Minitest::Test
  ROOT = Pathname(__dir__).parent
  VERSION = "2026.07.29.2"
  CANDIDATE = ROOT.join("templates", "gracevista-4", VERSION)
  FAILED_V291 = ROOT.join("templates/gracevista-4/2026.07.29.1")
  FAILED_V291_AI_SHA =
    "ecc8286a76e081dd48f02aadccd71d0c21a887903fd504fccea4f11c6b37a97b"
  RUNTIME_COMMIT = "7b05bebb179edb5c5595b1b51028d42da58a4d59"

  def test_v291をbyte不変にして次の未使用successorを固定する
    manifest = read_json(CANDIDATE.join("manifest.json"))
    provenance = read_json(CANDIDATE.join("provenance.json"))
    repair = read_json(CANDIDATE.join("source_repair_contract.json"))

    assert_equal FAILED_V291_AI_SHA, sha256(FAILED_V291.join("base_templete.ai"))
    assert_equal VERSION, manifest.fetch("version")
    assert_equal FAILED_V291_AI_SHA,
      provenance.dig("immediatePredecessor", "sha256")
    assert_equal sha256(CANDIDATE.join("base_templete.ai")),
      manifest.dig("files", "base_templete.ai")
    assert_equal 1, repair.dig("repair", "saveCount")
    assert_equal true, repair.dig("repair", "closedAfterSave")
    assert_equal true, repair.dig("repair", "reopenedForVerification")
    assert_equal RUNTIME_COMMIT, manifest.fetch("runtimeCommit")
    assert_equal false, manifest.fetch("releaseReady")
  end

  def test_life_bodyはsourceの100percent_scaleと実測anchorへ固定する
    repair = read_json(CANDIDATE.join("source_repair_contract.json"))

    assert_equal(
      {"horizontal" => 100, "vertical" => 100},
      repair.dig("repair", "lifeBodyScalePercent"),
    )
    assert_equal(
      {"life_information_name" => 43.662, "life_information_distance" => 68.662},
      repair.dig("repair", "xAnchorsPt"),
    )
    assert_equal(
      {"horizontal" => 50, "vertical" => 50},
      repair.dig("repair", "fixedBulletScalePercent"),
    )
  end

  def test_source_bundleは宣言hashが一致しderivedとevidenceを混在させない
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
