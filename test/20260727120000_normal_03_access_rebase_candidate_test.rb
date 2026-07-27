# frozen_string_literal: true

require "digest"
require "json"
require "minitest/autorun"
require "pathname"

class Normal03AccessRebaseCandidateTest < Minitest::Test
  ROOT = Pathname(__dir__).parent
  PREDECESSOR_VERSION = "2026.07.24.3"
  VERSION = "2026.07.26.5"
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
  ACCESS_POLICY_NAMES = %w[walking_time station_name].freeze
  EXPECTED_UNCHANGED_FILES = %w[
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
    thumbnail.jpg
  ].freeze

  def test_candidateは現行DEV正本からの新しいimmutable_versionである
    manifest = read_json(CANDIDATE.join("manifest.json"))
    provenance = read_json(CANDIDATE.join("provenance.json"))

    assert_equal VERSION, manifest.fetch("version")
    assert_equal PREDECESSOR_VERSION, provenance.fetch("predecessorVersion")
    assert_equal(
      sha256(PREDECESSOR.join("base_templete.ai")),
      provenance.fetch("predecessorAiSha256"),
    )
    assert_equal false, manifest.fetch("releaseEligibility")
    assert_equal false, manifest.fetch("releaseReady")
    assert_equal false, manifest.fetch("activationPerformed")
    assert_equal false, provenance.fetch("commonRuntimeChangedForThisVersion")
  end

  def test_Access以外のsource_sidecarは現行DEV正本とbyte同一である
    EXPECTED_UNCHANGED_FILES.each do |relative_path|
      assert_equal(
        sha256(PREDECESSOR.join(relative_path)),
        sha256(CANDIDATE.join(relative_path)),
        relative_path,
      )
    end
  end

  def test_policyはwalking_timeとstation_name以外を変更しない
    predecessor = read_json(PREDECESSOR.join("text_layout_policy.config.json"))
    candidate = read_json(CANDIDATE.join("text_layout_policy.config.json"))
    predecessor_items = predecessor.fetch("items")
    candidate_items = candidate.fetch("items")

    assert_equal predecessor.except("items"), candidate.except("items")
    assert_equal(
      predecessor_items.except(*ACCESS_POLICY_NAMES),
      candidate_items.except(*ACCESS_POLICY_NAMES),
    )
    walking_time = candidate_items.fetch("walking_time")
    station_name = candidate_items.fetch("station_name")
    assert_equal "BOTTOM", walking_time.fetch("verticalAlign")
    assert_equal true, walking_time.fetch("respectConfiguredAccessVerticalAlign")
    assert_equal false, walking_time.fetch("preserveSourceFramePlacement")
    refute walking_time.key?("templateValuePattern")
    assert_equal "MIDDLE", station_name.fetch("verticalAlign")
    assert_equal true, station_name.fetch("respectConfiguredAccessVerticalAlign")
    assert_equal false, station_name.fetch("preserveSourceFramePlacement")
    assert_equal 9.5, station_name.fetch("minSize")
  end

  def test_AI編集は徒歩枠拡張と駅名枠下端変更を記録する
    access_report = read_json(
      WORK.join("authoring", "access-layout-patch-report.json"),
    )
    station_report = read_json(
      WORK.join("authoring", "station-bound-resize-report.json"),
    )

    assert_equal "pass", access_report.fetch("status")
    assert_equal 1, access_report.fetch("staticWalkSuffixCountBefore")
    assert_equal 0, access_report.fetch("staticWalkSuffixCountAfter")
    assert_in_delta(
      137.7,
      access_report.dig("walkingTimeLogicalBounds", "after", "right"),
      0.002,
    )
    assert_equal "pass", station_report.fetch("status")
    assert_in_delta(-474.111, station_report.dig("before", "top"), 0.002)
    assert_in_delta(-499.0, station_report.dig("before", "bottom"), 0.002)
    assert_in_delta(-474.11, station_report.dig("after", "top"), 0.002)
    assert_in_delta(-501.355, station_report.dig("after", "bottom"), 0.002)
  end

  def test_predecessor_AIは編集前後で不変である
    guard_reports = %w[
      run-access-layout-patch.report.json
      run-station-bound-resize.report.json
    ].map do |relative_path|
      read_json(WORK.join("authoring", relative_path))
    end

    guard_reports.each do |report|
      job = report.fetch("jobs").fetch(0)
      assert_equal "pass", job.fetch("status")
      assert_equal false, job.fetch("inputChanged")
      assert_equal 0, job.fetch("openDocumentsBefore")
      assert_equal 0, job.fetch("openDocumentsAfter")
    end
    assert_equal(
      "708bd07f5248d107d47fc9f1355d2f093d31dfc239716ded9fea16452a2c4738",
      sha256(PREDECESSOR.join("base_templete.ai")),
    )
  end

  def test_derivedはstrict_profileとAccess論理枠を保持する
    adjusted = read_json(DERIVED.join("adjusted_text_bounds.json"))
    by_name = adjusted.fetch("textBounds").to_h do |entry|
      [entry.fetch("name"), entry]
    end
    walking_time = by_name.fetch("walking_time")
    station_name = by_name.fetch("station_name")

    assert_equal "strict-named-contract-v1", adjusted.fetch("runtimeProfile")
    assert_in_delta 137.7, walking_time.dig("bounds", "right"), 0.002
    assert_equal "BOTTOM", walking_time.dig("layoutPolicy", "verticalAlign")
    assert_equal(
      true,
      walking_time.dig(
        "layoutPolicy",
        "respectConfiguredAccessVerticalAlign",
      ),
    )
    assert_in_delta(-501.355, station_name.dig("bounds", "bottom"), 0.002)
    assert_equal "MIDDLE", station_name.dig("layoutPolicy", "verticalAlign")
  end

  def test_徒歩8_10_12_19_99分と駅名3_4_5文字が光学下端Gateを通る
    report = read_json(FIXTURE_REPORT)
    fixtures = report.fetch("fixtures").to_h do |fixture|
      [fixture.fetch("id"), fixture]
    end

    assert_equal "pass", report.fetch("status")
    assert_equal(
      %w[
        walk-10-station-4
        walk-12-station-5
        walk-19-station-4
        walk-8-station-3
        walk-99-station-5
      ],
      fixtures.keys.sort,
    )
    assert_equal [], report.fetch("warnings")
    assert_equal [], report.fetch("errors")
    assert_equal [], report.fetch("fallbacks")
    assert_equal [], report.fetch("overflows")
    assert_equal [], report.fetch("stationOpticalAlignmentFailures")
    fixtures.each do |id, fixture|
      walking_time = fixture.fetch("walkingTime")
      station_name = fixture.fetch("stationName")
      assert_equal true, walking_time.fetch("fits"), id
      assert_equal true, station_name.fetch("fits"), id
      assert_equal 1, walking_time.fetch("staticWalkPrefixCount"), id
      assert_equal 0, walking_time.fetch("staticWalkSuffixCount"), id
      assert_operator(
        walking_time.fetch("numericSuffixBottomDelta").abs,
        :<=,
        0.75,
        id,
      )
    end
    assert_in_delta(
      23.847,
      fixtures.fetch("walk-8-station-3").dig("walkingTime", "fontSize"),
      0.01,
    )
    %w[
      walk-10-station-4
      walk-12-station-5
      walk-19-station-4
      walk-99-station-5
    ].each do |id|
      assert_operator(
        fixtures.fetch(id).dig("walkingTime", "fontSize"),
        :>=,
        17.0,
        id,
      )
    end
  end

  def test_strict監査でデバッグ層可視を検出した失敗候補として固定する
    report = read_json(
      STATIC_EVIDENCE.join("strict-illustrator-audit.json"),
    )

    assert_equal "fail", report.fetch("status")
    assert_includes(
      report.fetch("issues"),
      "text bounds layer must be hidden",
    )
  end

  private

  def read_json(path)
    JSON.parse(path.read)
  end

  def sha256(path)
    Digest::SHA256.file(path).hexdigest
  end
end
