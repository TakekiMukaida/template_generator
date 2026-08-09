# frozen_string_literal: true

require "digest"
require "json"
require "minitest/autorun"
require "pathname"

class Gracevista03V202608091SourceCandidateTest < Minitest::Test
  ROOT = Pathname(__dir__).parent
  VERSION = "2026.08.09.1"
  CANDIDATE = ROOT.join("templates", "gracevista-3", VERSION)
  PREDECESSOR = ROOT.join("templates", "gracevista-3", "2026.08.08.1")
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

  def test_candidateは先行versionを上書きしないlayout_policy_successorである
    manifest = read_json(CANDIDATE.join("manifest.json"))
    provenance = read_json(CANDIDATE.join("provenance.json"))

    assert_equal VERSION, manifest.fetch("version")
    assert_equal VERSION, provenance.fetch("version")
    assert_equal AI_SHA256, sha256(PREDECESSOR.join("base_templete.ai"))
    assert_equal AI_SHA256, sha256(CANDIDATE.join("base_templete.ai"))
    assert_equal "2026.08.08.1",
      provenance.dig("immediatePredecessor", "version")
    assert_equal "layout-policy-only-successor",
      provenance.dig("conversion", "mode")
    assert_equal false, manifest.fetch("releaseReady")
    assert_equal false, manifest.fetch("activationPerformed")
    assert_equal "STATIC_PASS_VM_PENDING", manifest.fetch("releaseState")
    assert_equal "STATIC_PASS", provenance.dig("localValidation", "status")
    assert_equal "pass", manifest.dig("validation", "actualVmPoint1Fixture")
    assert_equal 8.4, manifest.dig("validation", "actualVmPoint1FontSize")
    assert_equal true, manifest.dig("validation", "actualVmPoint1Fits")
    assert_equal "pending", manifest.dig("validation", "windowsVmIllustrator")
  end

  def test_point1だけ実データが収まるminimum_sizeにする
    predecessor = read_json(
      PREDECESSOR.join("text_layout_policy.config.json"),
    )
    candidate = read_json(
      CANDIDATE.join("text_layout_policy.config.json"),
    )

    assert_equal 9, predecessor.dig("items", "point1", "minSize")
    assert_equal 6, candidate.dig("items", "point1", "minSize")
    assert_equal 9, candidate.dig("items", "point2", "minSize")
    assert_equal 9, candidate.dig("items", "point3", "minSize")

    expected = Marshal.load(Marshal.dump(predecessor))
    expected["items"]["point1"]["minSize"] = 6
    assert_equal expected, candidate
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

  def read_json(path)
    JSON.parse(path.read)
  end

  def sha256(path)
    Digest::SHA256.file(path).hexdigest
  end
end
