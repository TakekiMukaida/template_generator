# frozen_string_literal: true

require "digest"
require "json"
require "minitest/autorun"
require "pathname"

class Gracevista01StrictProfileCandidateTest < Minitest::Test
  ROOT = Pathname(__dir__).parent
  VERSION = "2026.07.22.3"
  CANDIDATE = ROOT.join("templates", "gracevista-01", VERSION)
  DERIVED = ROOT.join(
    "work",
    "gracevista-01-#{VERSION}-candidate",
    "derived",
  )
  PREDECESSOR_BUNDLE = ROOT.parent.join(
    "residential-flyer",
    "storage",
    "blob-assets",
    "templates",
    "gracevista-01",
    "2026.07.22.2",
  )
  STRICT_PROFILE = "strict-named-contract-v1"
  LOCAL_EVIDENCE = ROOT.join(
    "work",
    "gracevista-01-#{VERSION}-candidate",
    "evidence",
    "local-strict",
  )
  RUNTIME_IDENTITY = {
    "runtimeCommit" => "28f3895fe27e70ae117e91972b9e1ae0efa56ae6",
    "workerBundleSha256" =>
      "04a41be194b1902ce8ee75980a468a7b120d99294b96dfa42c4ea70e2ba89226",
    "illustratorJsxSha256" =>
      "ba51d5f34124b75e822fc4ecc5b05a6f569297fc4b7adcde97ec89c81fff38d8",
    "runnerComSha256" =>
      "0722f1479b3d86e3b87a4bfc17118e5123fe227eec5518613ed3d918cbc0f05a",
  }.freeze

  def test_candidateは旧正本のAIをbyte同一で再利用する
    manifest = read_json(CANDIDATE.join("manifest.json"))
    provenance = read_json(CANDIDATE.join("provenance.json"))
    candidate_sha = sha256(CANDIDATE.join("base_templete.ai"))
    predecessor_sha = sha256(PREDECESSOR_BUNDLE.join("base_templete.ai"))

    assert_equal VERSION, manifest.fetch("version")
    assert_equal "2026.07.22.2", provenance.fetch("predecessorVersion")
    assert_equal predecessor_sha, candidate_sha
    assert_equal predecessor_sha, provenance.fetch("predecessorAiSha256")
    assert_equal false, provenance.fetch("commonRuntimeChangedForThisVersion")
  end

  def test_source_manifestとpolicyがstrict_profileを明示する
    manifest = read_json(CANDIDATE.join("manifest.json"))
    policy = read_json(CANDIDATE.join("text_layout_policy.config.json"))

    assert_equal STRICT_PROFILE, manifest.dig("capabilities", "runtimeProfile")
    assert_equal STRICT_PROFILE, policy.fetch("runtimeProfile")
  end

  def test_template固有builderがderived_payloadへstrict_profileを固定する
    adjusted = read_json(DERIVED.join("adjusted_text_bounds.json"))
    provenance = read_json(DERIVED.join("exporter-provenance.json"))

    assert_equal STRICT_PROFILE, adjusted.fetch("runtimeProfile")
    assert_equal "named-contract-v2", provenance.fetch("exporterProfile")
    assert_equal(
      sha256(CANDIDATE.join("base_templete.ai")),
      provenance.fetch("sourceAiSha256"),
    )
  end

  def test_AI以外の既存source資産はprofile宣言を除いて同一である
    %w[
      canonical_render_contract.json
      equipment_slot_contract.json
      image_replace.config.json
      thumbnail.jpg
    ].each do |relative_path|
      assert_equal(
        sha256(PREDECESSOR_BUNDLE.join(relative_path)),
        sha256(CANDIDATE.join(relative_path)),
        relative_path,
      )
    end
    predecessor_fonts = read_json(
      PREDECESSOR_BUNDLE.join("qa", "required_fonts.json"),
    )
    candidate_fonts = read_json(CANDIDATE.join("qa", "required_fonts.json"))
    assert_equal VERSION, candidate_fonts.fetch("version")
    assert_equal(
      predecessor_fonts.except("version"),
      candidate_fonts.except("version"),
    )
  end

  def test_同一入力local_runtimeがstrict_Gateと300dpi同一性を満たす
    report = read_json(LOCAL_EVIDENCE.join("report.json"))
    adjusted = read_json(
      LOCAL_EVIDENCE.join(
        "candidate",
        "output",
        "adjusted_text_bounds.json",
      ),
    )

    assert_equal "pass", report.fetch("status")
    assert_equal STRICT_PROFILE, report.fetch("runtimeProfile")
    assert adjusted.fetch("items").values.all? do |item|
      item.fetch("fits") == true
    end
    assert_equal [], report.fetch("warnings")
    assert_equal [], report.fetch("errors")
    assert_equal [], report.fetch("fallbacks")
    assert_equal [], report.fetch("overflows")
    assert_equal ["detail"], report.fetch("changedItems")
    assert_equal(
      %w[lineCount validation],
      report.fetch("changedFields").fetch("detail"),
    )
    assert_equal true, report.fetch("visualDiffWithinAllowedRegion")
    assert_operator report.fetch("absoluteErrorPixels"), :>, 0
  end

  def test_共有runtimeは変更せず実体のcommitとSHAを固定する
    manifest = read_json(CANDIDATE.join("manifest.json"))

    RUNTIME_IDENTITY.each do |key, value|
      assert_equal value, manifest.fetch(key), key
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
