# frozen_string_literal: true

require "digest"
require "json"
require "minitest/autorun"
require "pathname"

class Gracevista03V202608092SourceCandidateTest < Minitest::Test
  ROOT = Pathname(__dir__).parent
  VERSION = "2026.08.09.2"
  CANDIDATE = ROOT.join("templates", "gracevista-3", VERSION)
  PREDECESSOR = ROOT.join("templates", "gracevista-3", "2026.08.09.1")
  AI_SHA256 =
    "e2764aa6b586e351433b92b80538e8469b9c49bc89cf2d80c7498a12a9a6783e"
  DERIVED_FILES = %w[
    adjusted_text_bounds.json
    base_templete_text_frame_metadata.json
    base_text_bounds.json
    exporter-provenance.json
    inspection.json
    required_fonts.json
  ].freeze

  def test_candidateは先行versionを上書きしないtemplate_policy_successorである
    manifest = read_json(CANDIDATE.join("manifest.json"))
    provenance = read_json(CANDIDATE.join("provenance.json"))

    assert_equal VERSION, manifest.fetch("version")
    assert_equal VERSION, provenance.fetch("version")
    assert_equal AI_SHA256, sha256(PREDECESSOR.join("base_templete.ai"))
    assert_equal AI_SHA256, sha256(CANDIDATE.join("base_templete.ai"))
    assert_equal "2026.08.09.1",
      provenance.dig("immediatePredecessor", "version")
    assert_equal "template-policy-only-successor",
      provenance.dig("conversion", "mode")
    assert_equal false, manifest.fetch("releaseReady")
    assert_equal false, manifest.fetch("activationPerformed")
    assert_equal "STATIC_PASS_VM_PENDING", manifest.fetch("releaseState")
    assert_equal "STATIC_PASS", provenance.dig("localValidation", "status")
    assert_equal "pass",
      manifest.dig("validation", "actualVmRenovationSummaryFixture")
    assert_equal "pending", manifest.dig("validation", "windowsVmIllustrator")
  end

  def test_renovation_summaryは正規の単一改行だけを除去して一行表示にする
    predecessor = read_json(
      PREDECESSOR.join("text_layout_policy.config.json"),
    )
    candidate = read_json(
      CANDIDATE.join("text_layout_policy.config.json"),
    )
    before_policy = predecessor.dig(
      "items",
      "renovation_summary_inline",
      "displayValueNormalization",
    )
    after_policy = candidate.dig(
      "items",
      "renovation_summary_inline",
      "displayValueNormalization",
    )

    assert_equal "gracevista_renovation_summary_inline_v1",
      before_policy.fetch("rule")
    assert_equal "gracevista_renovation_summary_inline_v2",
      after_policy.fetch("rule")
    assert_equal "$1$2 〈$3$4〉", after_policy.fetch("replacement")
    assert_equal "新規リノベーション物件 〈令和9年1月下旬完了予定〉",
      normalize_renovation_summary(
        "新規リノベーション\n物件\u001f令和9年1月下旬\u001f完了予定",
        after_policy,
      )
    assert_equal "新規リノベーション物件 〈令和9年1月下旬完了予定〉",
      normalize_renovation_summary(
        "新規リノベーション物件\u001f令和9年1月下旬\u001f完了予定",
        after_policy,
      )
    assert_nil normalize_renovation_summary(
      "新規\nリノベーション\n物件\u001f令和9年1月下旬\u001f完了予定",
      after_policy,
    )
    assert_nil normalize_renovation_summary(
      "新規リノベーション\n物件\u001f令和9年1月下旬",
      after_policy,
    )

    expected = Marshal.load(Marshal.dump(predecessor))
    expected["items"]["renovation_summary_inline"][
      "displayValueNormalization"
    ] = after_policy
    assert_equal expected, candidate
  end

  def test_point1の実データfit修正を継承する
    policy = read_json(CANDIDATE.join("text_layout_policy.config.json"))

    assert_equal 6, policy.dig("items", "point1", "minSize")
    assert_equal 9, policy.dig("items", "point2", "minSize")
    assert_equal 9, policy.dig("items", "point3", "minSize")
  end

  def test_source_bundleは宣言hashが一致し派生物を混在させない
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
    refute CANDIDATE.join("evidence").exist?
  end

  private

  def normalize_renovation_summary(raw_value, policy)
    match = Regexp.new(policy.fetch("inputPattern")).match(raw_value)
    return nil unless match && match.begin(0).zero? && match[0] == raw_value

    normalized = "#{match[1]}#{match[2]} 〈#{match[3]}#{match[4]}〉"
    return nil unless Regexp.new(policy.fetch("normalizedPattern")).match?(normalized)

    normalized
  end

  def read_json(path)
    JSON.parse(path.read)
  end

  def sha256(path)
    Digest::SHA256.file(path).hexdigest
  end
end
