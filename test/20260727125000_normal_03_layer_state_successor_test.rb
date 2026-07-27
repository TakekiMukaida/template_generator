# frozen_string_literal: true

require "digest"
require "json"
require "minitest/autorun"
require "pathname"

class Normal03LayerStateSuccessorTest < Minitest::Test
  ROOT = Pathname(__dir__).parent
  PREDECESSOR_VERSION = "2026.07.26.5"
  VERSION = "2026.07.26.6"
  PREDECESSOR = ROOT.join("templates", "normal-03", PREDECESSOR_VERSION)
  CANDIDATE = ROOT.join("templates", "normal-03", VERSION)
  WORK = ROOT.join("work", "normal-03-#{VERSION}-candidate")
  DERIVED = WORK.join("derived")
  FIXTURE_REPORT = WORK.join(
    "evidence",
    "access-layout",
    "fixture-report-station-outline-r3.json",
  )
  STATIC_EVIDENCE = WORK.join("evidence", "local-static")
  VISUAL_REPORT = WORK.join(
    "evidence",
    "layer-state-visual-comparison",
    "report.json",
  )
  UNCHANGED_SIDECARS = %w[
    canonical_render_contract.json
    equipment-audit.config.json
    equipment-color-audit.config.json
    equipment-fixtures.config.json
    equipment_slot_contract.json
    export-clean-pdf.config.json
    fixed_raster_contract.json
    fixed_text_clearance_contract.json
    gate1.config.json
    image_layer_contract.json
    image_replace.config.json
    point-background-audit.config.json
    property-version-audit.config.json
    property_version_slot_contract.json
    strict-audit.config.json
    text_layout_policy.config.json
    thumbnail.jpg
  ].freeze
  RUNTIME_IDENTITY = {
    "runtimeCommit" => "28f3895fe27e70ae117e91972b9e1ae0efa56ae6",
    "workerBundleSha256" =>
      "04a41be194b1902ce8ee75980a468a7b120d99294b96dfa42c4ea70e2ba89226",
    "illustratorJsxSha256" =>
      "ba51d5f34124b75e822fc4ecc5b05a6f569297fc4b7adcde97ec89c81fff38d8",
    "runnerComSha256" =>
      "0722f1479b3d86e3b87a4bfc17118e5123fe227eec5518613ed3d918cbc0f05a",
  }.freeze

  def test_candidateは失敗候補を上書きしないimmutable_successorである
    manifest = read_json(CANDIDATE.join("manifest.json"))
    provenance = read_json(CANDIDATE.join("provenance.json"))

    assert_equal VERSION, manifest.fetch("version")
    assert_equal PREDECESSOR_VERSION, provenance.fetch("predecessorVersion")
    assert_equal(
      sha256(PREDECESSOR.join("base_templete.ai")),
      provenance.fetch("predecessorAiSha256"),
    )
    assert_equal false, manifest.fetch("activationPerformed")
    assert_equal false, provenance.fetch("commonRuntimeChangedForThisVersion")
    refute_equal(
      sha256(PREDECESSOR.join("base_templete.ai")),
      sha256(CANDIDATE.join("base_templete.ai")),
    )
  end

  def test_AI以外の正本契約は失敗候補とbyte同一である
    UNCHANGED_SIDECARS.each do |relative_path|
      assert_equal(
        sha256(PREDECESSOR.join(relative_path)),
        sha256(CANDIDATE.join(relative_path)),
        relative_path,
      )
    end
  end

  def test_authoring_layerだけを正本状態へ復元する
    report = read_json(
      WORK.join("authoring", "restore-layer-state-report.json"),
    )
    guard = read_json(
      WORK.join("authoring", "run-restore-layer-state.report.json"),
    )

    assert_equal "pass", report.fetch("status")
    assert report.fetch("hiddenLayers").all? do |layer|
      layer["visible"] == false && layer["printable"] == false
    end
    assert report.fetch("outputLayers").all? do |layer|
      layer["visible"] == true &&
        layer["printable"] == true &&
        layer["pageItemCount"].zero? &&
        layer["childLayerCount"].zero?
    end
    job = guard.fetch("jobs").fetch(0)
    assert_equal "pass", guard.fetch("status")
    assert_equal "pass", job.fetch("status")
    assert_equal false, job.fetch("inputChanged")
    assert_equal 0, job.fetch("openDocumentsBefore")
    assert_equal 0, job.fetch("openDocumentsAfter")
  end

  def test_derivedとfixtureはAccess契約を保持する
    adjusted = read_json(DERIVED.join("adjusted_text_bounds.json"))
    fixtures = read_json(FIXTURE_REPORT)

    assert_equal "strict-named-contract-v1", adjusted.fetch("runtimeProfile")
    assert_equal "pass", fixtures.fetch("status")
    assert_equal [], fixtures.fetch("warnings")
    assert_equal [], fixtures.fetch("errors")
    assert_equal [], fixtures.fetch("fallbacks")
    assert_equal [], fixtures.fetch("overflows")
    assert_equal [], fixtures.fetch("stationOpticalAlignmentFailures")
  end

  def test_正本AIの6静的Illustrator監査が通る
    %w[
      equipment-color-audit.json
      equipment-contract-audit.json
      gate1-static-illustrator-audit.json
      point-background-audit.json
      property-version-library-audit.json
      strict-illustrator-audit.json
    ].each do |relative_path|
      report = read_json(STATIC_EVIDENCE.join(relative_path))
      assert_equal "pass", report.fetch("status"), relative_path
      assert_equal [], report.fetch("issues", []), relative_path
    end
    guard = read_json(STATIC_EVIDENCE.join("guarded-run-report.json"))
    assert_equal "pass", guard.fetch("status")
    assert guard.fetch("jobs").all? do |job|
      job["status"] == "pass" &&
        job["openDocumentsBefore"] == 0 &&
        job["openDocumentsAfter"] == 0 &&
        job["sourceSha256Before"] == job["sourceSha256After"] &&
        job["inputChanged"] == false
    end
  end

  def test_レイヤー状態復元前後の300dpi出力は画素差0である
    report = read_json(VISUAL_REPORT)

    assert_equal "pass", report.fetch("status")
    assert_equal 14, report.fetch("comparisons").length
    assert report.fetch("comparisons").all? do |comparison|
      comparison["absoluteErrorPixels"].zero?
    end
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
