# frozen_string_literal: true

require "digest"
require "json"
require "minitest/autorun"
require "pathname"

class Normal03BaseHueBandSuccessorTest < Minitest::Test
  ROOT = Pathname(__dir__).parent
  PREDECESSOR_VERSION = "2026.07.27.3"
  VERSION = "2026.07.28.1"
  PREDECESSOR = ROOT.join("templates", "normal-03", PREDECESSOR_VERSION)
  CANDIDATE = ROOT.join("templates", "normal-03", VERSION)
  EXPECTED_AI_SHA256 =
    "97eb6cb45eaba8477d06d24be0f6d1a059fc972ebe7638b3bf8b5f896d1f6589"
  EXPECTED_BASE_HUE = 211.4

  def test_dev有効化済みversionは公開済みaiを変えないimmutable_successorである
    manifest = read_json(CANDIDATE.join("manifest.json"))
    provenance = read_json(CANDIDATE.join("provenance.json"))

    assert_equal VERSION, manifest.fetch("version")
    assert_equal PREDECESSOR_VERSION, provenance.fetch("predecessorVersion")
    assert_equal EXPECTED_AI_SHA256, sha256(PREDECESSOR.join("base_templete.ai"))
    assert_equal EXPECTED_AI_SHA256, sha256(CANDIDATE.join("base_templete.ai"))
    assert_equal true, manifest.fetch("releaseReady")
    assert_equal true, manifest.fetch("releaseApproved")
    assert_equal true, manifest.fetch("activationPerformed")
    assert_equal false, provenance.fetch("commonRuntimeChangedForThisVersion")
  end

  def test_base_hueは元aiの青系主要色を表す
    manifest = read_json(CANDIDATE.join("manifest.json"))
    evidence = manifest.fetch("designMetadata").fetch("baseHueEvidence")

    assert_equal EXPECTED_BASE_HUE, manifest.dig("designMetadata", "baseHue")
    assert_equal(
      %w[#6EA0D4 #5184C3 #96B8E0],
      evidence.fetch("sampleHexColors"),
    )
    assert_in_delta 210.59, evidence.fetch("sampleHues").fetch("#6EA0D4"), 0.01
    assert_in_delta 213.16, evidence.fetch("sampleHues").fetch("#5184C3"), 0.01
    assert_in_delta 212.42, evidence.fetch("sampleHues").fetch("#96B8E0"), 0.01
  end

  def test_selected_bandだけをnormal_03固有capabilityとして有効化する
    predecessor = read_json(
      PREDECESSOR.join("canonical_render_contract.json"),
    )
    candidate = read_json(
      CANDIDATE.join("canonical_render_contract.json"),
    )

    assert_equal(
      predecessor.except("optionalCapabilities"),
      candidate.except("optionalCapabilities"),
    )
    assert_equal false, predecessor.dig("optionalCapabilities", "bandOverride")
    assert_equal true, candidate.dig("optionalCapabilities", "bandOverride")
    assert_equal false, candidate.dig("optionalCapabilities", "qr")
  end

  private

  def read_json(path)
    JSON.parse(path.read)
  end

  def sha256(path)
    Digest::SHA256.file(path).hexdigest
  end
end
