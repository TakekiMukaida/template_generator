# frozen_string_literal: true

require "digest"
require "json"
require "minitest/autorun"
require "pathname"

class Gracevista04V297SourceCandidateTest < Minitest::Test
  ROOT = Pathname(__dir__).parent
  VERSION = "2026.07.29.7"
  CANDIDATE = ROOT.join("templates/gracevista-4", VERSION)
  V296_SHA =
    "b4b0027412518ff064044f2523e463168d049fb0617af91ed361cf79b609a8ca"
  V297_SHA =
    "af94d377959755f503f0f3ede5c674a6aef0cca8da7ef44bcc047df0b7d190f5"
  RUNTIME_COMMIT = "5561e47537c4de6588c38ce59b20e8a76e1a2b29"
  RUNTIME_JSX_SHA =
    "be42857cb86225ab85579c21deb30018ecc4c73ecc5576c96dd46fea71f40dc2"

  def test_v296をbyte不変にしてtemplate_boundaryだけを修正する
    manifest = read_json(CANDIDATE.join("manifest.json"))
    repair = read_json(CANDIDATE.join("source_repair_contract.json"))

    assert_equal V296_SHA,
      sha256(ROOT.join("templates/gracevista-4/2026.07.29.6/base_templete.ai"))
    assert_equal V297_SHA, sha256(CANDIDATE.join("base_templete.ai"))
    assert_equal VERSION, manifest.fetch("version")
    assert_equal V296_SHA, repair.dig("immediatePredecessor", "sha256")
    assert_equal 4,
      read_json(CANDIDATE.join("text_layout_policy.config.json"))
        .dig("items", "bus_stop_quoted", "minSize")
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
