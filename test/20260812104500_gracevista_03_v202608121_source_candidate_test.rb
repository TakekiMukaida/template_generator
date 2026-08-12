# frozen_string_literal: true

require "digest"
require "json"
require "minitest/autorun"
require "pathname"

class Gracevista03V202608121SourceCandidateTest < Minitest::Test
  ROOT = Pathname(__dir__).parent
  VERSION = "2026.08.12.1"
  CANDIDATE = ROOT.join("templates/gracevista-3", VERSION)
  PREDECESSOR = ROOT.join("templates/gracevista-3/2026.08.09.2")
  SOURCE_INPUT_SHA256 =
    "8a7c447f794ba68b7d83793703895c96785e11a1d2de181b4495d1a9fbc9fe94"
  DERIVED_FILES = %w[
    adjusted_text_bounds.json
    base_templete_text_frame_metadata.json
    base_text_bounds.json
    exporter-provenance.json
    inspection.json
  ].freeze

  def test_candidateは新しい不変versionとしてsource_identityを持つ
    manifest = read_json(CANDIDATE.join("manifest.json"))
    provenance = read_json(CANDIDATE.join("provenance.json"))

    assert_equal VERSION, manifest.fetch("version")
    assert_equal VERSION, provenance.fetch("version")
    assert_equal "strict-named-contract-v1", manifest.fetch("runtimeProfile")
    assert_equal "strict-named-contract-v1",
      manifest.dig("capabilities", "runtimeProfile")
    assert_equal false, manifest.dig("capabilities", "bandOverride")
    assert_equal false, manifest.dig("capabilities", "qr")
    assert_equal "named-contract-v2", manifest.fetch("exporterProfile")
    assert_equal "b0e87b9622390f308c9b3ceba158e86c4984cf5a",
      manifest.fetch("sourceCommit")
    assert_equal manifest.fetch("sourceCommit"),
      provenance.dig("generator", "sourceCommit")
    assert_equal "5f24908af4e880daa34ef68394162667e2fd3624",
      manifest.fetch("runtimeCommit")
    assert_equal SOURCE_INPUT_SHA256,
      provenance.dig("sourceAssetProvenance", "inputAiSha256")
    refute_equal sha256(PREDECESSOR.join("base_templete.ai")),
      sha256(CANDIDATE.join("base_templete.ai"))
    assert_equal false, manifest.fetch("releaseReady")
    assert_equal false, manifest.fetch("activationPerformed")
    assert_equal "LOCAL_GATE_PENDING", manifest.fetch("releaseState")
  end

  def test_text_policyは視覚評価済みの配置と書体ルールを宣言する
    policy = read_json(CANDIDATE.join("text_layout_policy.config.json"))
    items = policy.fetch("items")

    assert_equal true, policy.dig("defaults", "recoverSourceFrameByContract")
    assert_equal false, policy.dig("defaults", "deferSourceFrameRemoval")
    %w[point1 point2 point3].each do |name|
      assert_equal "selling_points", items.dig(name, "sharedFontGroup")
      assert_equal 7, items.dig(name, "minSize")
      assert_equal false, items.dig(name, "preserveSourceFramePlacement")
      assert_equal true, items.dig(name, "deferSourceFrameRemoval")
      assert_equal "・", items.dig(name, "templateValuePattern", "prefix")
    end
    assert_nil items.dig("life_information_name", "sharedFontGroup")
    assert_nil items.dig("life_information_distance", "sharedFontGroup")
    assert_equal true,
      items.dig("life_information_name", "linkedLineDecoration", "createFromTarget")
    assert_equal 12.3, items.dig("life_information_distance", "maxSize")
    assert_equal true,
      items.dig("life_information_distance", "deferSourceFrameRemoval")
    assert_equal 2, items.dig("room_name", "maxLines")
    assert_equal 15.2,
      items.dig("room_name", "sourceStyleOverride", "baseFontSize")
    assert_equal 16.955,
      items.dig("room_name", "sourceStyleOverride", "leading")
    assert_equal "TextOrientation.VERTICAL",
      items.dig("room_name", "sourceStyleOverride", "orientation")
    assert_equal "$1 〈$3$4〉",
      items.dig(
        "renovation_summary_inline",
        "displayValueNormalization",
        "replacement",
      )
  end

  def test_authoring_reportは再open後のboundsとsource書体を固定する
    report = read_json(
      ROOT.join(
        "work/gracevista-3-#{VERSION}-candidate/evidence/authoring/report.json",
      ),
    )

    assert_equal "pass", report.fetch("status")
    assert_equal true, report.fetch("reopened")
    assert_equal 1, report.fetch("saveCount")
    assert_equal 14, report.fetch("canonicalTextFrameCount")
    assert_equal 130, report.dig("logicalBounds", "point1", "width")
    assert_equal 130, report.dig("logicalBounds", "point2", "width")
    assert_equal 130, report.dig("logicalBounds", "point3", "width")
    assert_equal 112, report.dig("logicalBounds", "life_information_distance", "width")
    assert_equal "GenWanMin2JP-SB",
      report.dig("sourceStyles", "life_information_name", "postScriptName")
    assert_equal "GenWanMin2JP-R",
      report.dig("sourceStyles", "life_information_distance", "postScriptName")
    assert_in_delta 20.305,
      report.dig("sourceStyles", "room_name", "fontSize"),
      0.001
    assert_equal "TextOrientation.VERTICAL",
      report.dig("sourceStyles", "room_name", "orientation")
    assert_equal 0, report.fetch("openDocumentsAfter")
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
