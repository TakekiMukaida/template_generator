# frozen_string_literal: true

require "digest"
require "json"
require "minitest/autorun"
require "pathname"

class Gracevista04V298SourceCandidateTest < Minitest::Test
  ROOT = Pathname(__dir__).parent
  VERSION = "2026.07.29.8"
  CANDIDATE = ROOT.join("templates/gracevista-4", VERSION)
  V297_SHA =
    "af94d377959755f503f0f3ede5c674a6aef0cca8da7ef44bcc047df0b7d190f5"
  V298_SHA =
    "54a3e00176f165aa7c3a719b7463171bf1f016f11086db80f3e5d4bcf06b1db9"
  RUNTIME_COMMIT = "6312dbf520b854b20eec7ad04a65b9f8dea5e9d4"
  RUNTIME_JSX_SHA =
    "1afd50468e99c7c37ebd49a49753227c98bb3e5bb2b39aa034bec60a728004f5"

  def test_v297をbyte不変にして新runtime_pinへ結び直す
    manifest = read_json(CANDIDATE.join("manifest.json"))
    repair = read_json(CANDIDATE.join("source_repair_contract.json"))

    assert_equal V297_SHA,
      sha256(ROOT.join("templates/gracevista-4/2026.07.29.7/base_templete.ai"))
    assert_equal V298_SHA, sha256(CANDIDATE.join("base_templete.ai"))
    assert_equal VERSION, manifest.fetch("version")
    assert_equal V297_SHA, repair.dig("immediatePredecessor", "sha256")
    assert_equal RUNTIME_COMMIT, manifest.fetch("runtimeCommit")
    assert_equal RUNTIME_JSX_SHA, manifest.fetch("runtimeJsxSha256")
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
