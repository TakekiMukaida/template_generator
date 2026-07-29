# frozen_string_literal: true

require "digest"
require "json"
require "minitest/autorun"
require "pathname"

class Gracevista04V296SourceCandidateTest < Minitest::Test
  ROOT = Pathname(__dir__).parent
  VERSION = "2026.07.29.6"
  CANDIDATE = ROOT.join("templates/gracevista-4", VERSION)
  V295_SHA =
    "eee3c3fe5e2a652de1c94b731d22329570c89c34c98c09f6ce5ba07f79ea4e1e"
  RUNTIME_COMMIT = "5561e47537c4de6588c38ce59b20e8a76e1a2b29"
  RUNTIME_JSX_SHA =
    "be42857cb86225ab85579c21deb30018ecc4c73ecc5576c96dd46fea71f40dc2"

  def test_v295をbyte不変にして新runtime_pinへ結び直す
    manifest = read_json(CANDIDATE.join("manifest.json"))
    repair = read_json(CANDIDATE.join("source_repair_contract.json"))

    assert_equal V295_SHA,
      sha256(ROOT.join("templates/gracevista-4/2026.07.29.5/base_templete.ai"))
    assert_equal VERSION, manifest.fetch("version")
    assert_equal V295_SHA, repair.dig("immediatePredecessor", "sha256")
    assert_equal RUNTIME_COMMIT, repair.dig("runtime", "commit")
    assert_equal RUNTIME_JSX_SHA, repair.dig("runtime", "jsxSha256")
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
