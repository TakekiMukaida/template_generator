# frozen_string_literal: true

require "digest"
require "json"
require "minitest/autorun"
require "pathname"

class Gracevista03V202608122PolicySuccessorTest < Minitest::Test
  ROOT = Pathname(__dir__).parent
  VERSION = "2026.08.12.2"
  CANDIDATE = ROOT.join("templates/gracevista-3", VERSION)
  PREDECESSOR = ROOT.join("templates/gracevista-3/2026.08.12.1")
  SOURCE_COMMIT = "bed1d6fbacf475b79562a71624912f8186019318"
  DERIVED_FILES = %w[
    adjusted_text_bounds.json
    base_templete_text_frame_metadata.json
    base_text_bounds.json
    exporter-provenance.json
    inspection.json
  ].freeze

  def test_candidateはAIを再保存しない不変policy_successorである
    manifest = read_json(CANDIDATE.join("manifest.json"))
    provenance = read_json(CANDIDATE.join("provenance.json"))

    assert_equal VERSION, manifest.fetch("version")
    assert_equal VERSION, provenance.fetch("version")
    assert_equal SOURCE_COMMIT, manifest.fetch("sourceCommit")
    assert_equal SOURCE_COMMIT, provenance.dig("generator", "sourceCommit")
    assert_equal sha256(PREDECESSOR.join("base_templete.ai")),
      sha256(CANDIDATE.join("base_templete.ai"))
    assert_equal false, provenance.dig("conversion", "sourceSaved")
    assert_equal 0,
      provenance.dig("conversion", "candidateSaveCountForThisVersion")
    assert_equal false, provenance.dig("conversion", "databaseSchemaChanged")
    assert_equal false, manifest.fetch("releaseReady")
    assert_equal false, manifest.fetch("activationPerformed")
    assert_equal "LOCAL_GATE_PENDING", manifest.fetch("releaseState")
  end

  def test_life_information_nameは太字と文字サイズを維持して横幅だけを詰める
    policy = read_json(CANDIDATE.join("text_layout_policy.config.json"))
    item = policy.fetch("items").fetch("life_information_name")

    assert_equal false, item.fetch("preserveSourceCharacterTransforms")
    assert_equal 49.3,
      item.dig("sourceCharacterTransform", "horizontalScale")
    assert_equal 49.3, item.dig("sourceStyleOverride", "horizontalScale")
    assert_equal 50,
      item.dig("sourceCharacterTransform", "verticalScale")
    assert_equal 2.343,
      item.dig("sourceCharacterTransform", "baselineShift")
  end

  def test_source_bundleは宣言hashが一致し派生物を含めない
    manifest = read_json(CANDIDATE.join("manifest.json"))
    declared = manifest.fetch("files").merge(manifest.fetch("sidecarFiles"))

    declared.each do |relative_path, expected_sha256|
      path = CANDIDATE.join(relative_path)
      assert path.file?, relative_path
      assert_equal expected_sha256, sha256(path), relative_path
    end
    DERIVED_FILES.each do |relative_path|
      refute CANDIDATE.join(relative_path).exist?, relative_path
    end
  end

  private

  def read_json(path)
    JSON.parse(path.read)
  end

  def sha256(path)
    Digest::SHA256.file(path).hexdigest
  end
end
