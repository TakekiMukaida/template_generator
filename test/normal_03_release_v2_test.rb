# frozen_string_literal: true

require "json"
require "minitest/autorun"
require "pathname"
require_relative "../scripts/20260718_prepare_normal_03_release_v2"

class Normal03ReleaseV2Test < Minitest::Test
  ROOT = Pathname.new(__dir__).parent.expand_path.freeze
  SOURCE_BUNDLE = Pathname.new(
    "/Users/takekimukaida/Documents/Internship/AITech/auto-flyer/templete_generator/" \
    "templates/normal-03-v1/2026.07.17.1"
  ).freeze
  FAILURE_REPORT = Pathname.new(
    "/Users/takekimukaida/Documents/Internship/AITech/auto-flyer/templete_generator/" \
    "output/residential_validation/normal-03-v1-recheck-20260717-2305/qa/runtime-validation.json"
  ).freeze
  SOURCE_METADATA = Pathname.new(
    "/Users/takekimukaida/Documents/Internship/AITech/auto-flyer/templete_generator/" \
    "output/residential_validation/normal-03-v1-recheck-20260717-2305/base_templete_text_frame_metadata.json"
  ).freeze
  BUILD_DIR = ROOT.join("output/residential_validation/normal-03-v1-2026.07.18.1-build").freeze

  def test_gate1_static_contract_is_exact_and_source_version_is_immutable
    config = Normal03ReleaseV2.validate_configuration!
    source = Normal03ReleaseV2.validate_source_bundle!(SOURCE_BUNDLE)

    assert_equal Normal03ReleaseV2::TARGET_VERSION, config.fetch("patchConfig").fetch("targetVersion")
    assert_equal Normal03ReleaseV2::SOURCE_AI_SHA256, source.fetch("files").fetch("base_templete.ai")
    assert_equal 18, config.fetch("patchConfig").fetch("bounds").length
    assert_equal 18, config.fetch("policy").fetch("items").length
    assert_equal 4, config.fetch("requiredPostScriptNames").length
    assert_equal 4, source.fetch("photoRuleCount")
    assert source.fetch("planLayerPreservedByTextOnlyPatch")
    assert_equal 5, Normal03ReleaseV2::REQUIRED_RELEASE_ASSETS.length

    metadata = JSON.parse(SOURCE_METADATA.read)
    image_names = metadata.fetch("images").map { |image| image.fetch("name") }
    %w[img_living img_kitchen img_bathroom img_powderroom].each { |name| assert_includes image_names, name }
    assert metadata.fetch("otherElements").any? { |item| item.fetch("layerPath", "") == "間取り" }
  end

  def test_property_type_has_a_dedicated_frame_and_does_not_reuse_room_name
    config = Normal03ReleaseV2.validate_configuration!.fetch("patchConfig")
    frames = JSON.parse(SOURCE_METADATA.read).fetch("textFrames")
    source_frame_names = frames.map { |frame| frame.fetch("name") }

    assert_includes source_frame_names, "room_name_two_lines"
    assert_includes source_frame_names, "walk_route"
    refute_includes source_frame_names, "property_type"
    assert_equal "property_type", config.dig("propertyType", "name")
    assert_equal "walk_route", config.dig("propertyType", "styleSourceFrame")
    refute_equal "room_name_two_lines", config.dig("propertyType", "styleSourceFrame")
    assert_equal 7, config.dig("routeSplit", "splitAt")
    assert_equal "RIGHT", config.dig("lifeInformation", "distanceJustification")
    assert_equal "preserve_background", config.dig("station", "fixedLabelMode")
    assert_equal "station_name_suffix", config.dig("station", "fixedLabelName")
    assert_includes config.dig("station", "fixedLabelLayer"), "背景"
    assert_equal "「澄川」", config.dig("station", "contents")
    %w[property_type point2 point3 room_type price].each do |name|
      assert config.fetch("bounds").any? { |bound| bound.fetch("name") == name }
    end
    policy = Normal03ReleaseV2.validate_configuration!.fetch("policy").fetch("items")
    %w[property_type room_type price].each { |name| assert policy.fetch(name).fetch("validateToLogicalBounds") }
    %w[point1 point2 point3].each do |name|
      assert policy.fetch(name).fetch("fitToLogicalBounds")
      assert policy.fetch(name).fetch("validateToLogicalBounds")
      assert policy.fetch(name).fetch("reuseSourceFrame")
      assert policy.fetch(name).fetch("preserveSourceFramePlacement")
      assert policy.fetch(name).fetch("preserveSourceTextRuns")
    end
    %w[room_size walking_time].each do |name|
      assert policy.fetch(name).fetch("preserveSourceTextRuns")
      assert policy.fetch(name).fetch("preserveSourceCharacterTransforms")
    end
    assert_equal ["「"], policy.dig("station_name", "templateValuePattern", "stripInputPrefixes")
    assert_equal ["駅", "」"], policy.dig("station_name", "templateValuePattern", "stripInputSuffixes")
    assert_equal "「", policy.dig("station_name", "templateValuePattern", "prefix")
    assert_equal "」", policy.dig("station_name", "templateValuePattern", "suffix")
    assert policy.dig("point2", "templateValuePattern", "preserveSourceValueStyle")
    assert policy.dig("point3", "templateValuePattern", "preserveSourceValueStyle")
    refute policy.dig("price", "selfFitReplacement")
    assert policy.dig("price", "preserveSourceBaseStyle")
    assert policy.dig("price", "normalizeToSourceFrameWidth")
    refute policy.dig("room_size", "selfFitReplacement")
    assert_equal 4.5, policy.fetch("point2").fetch("minSize")
    assert_equal 4.5, policy.fetch("point3").fetch("minSize")
  end

  def test_gate2_fixtures_are_canonical_resolver_payloads_with_full_line_evidence
    fixtures = Normal03ReleaseV2.validate_fixtures!
    provenance = fixtures.fetch("provenance")

    assert_equal Normal03ReleaseV2::REQUIRED_FIXTURE_CASES.sort, provenance.fetch("cases").keys.sort
    assert_equal Normal03ReleaseV2::API_GOLDEN_SHA256,
      fixtures.fetch("cases").fetch("normal-adream").fetch("payloadSha256")
    Normal03ReleaseV2::REQUIRED_FIXTURE_CASES.each do |name|
      evidence = fixtures.fetch("cases").fetch(name)
      assert_equal 18, evidence.fetch("canonicalKeyCount")
      assert_equal 18, evidence.fetch("lineCounts").length
      assert_match(/resolver-input-#{name}\.json\z/, evidence.fetch("resolverInput"))
    end
    assert_operator fixtures.fetch("cases").fetch("long-multiline").fetch("lineCounts").fetch("detail"), :>=, 1
    assert_includes fixtures.fetch("cases").fetch("empty-values").fetch("emptyCanonicalKeys"), "room_name"
  end

  def test_illustrator_ready_candidate_is_fail_closed
    skip "run the preparation command before this assertion" unless BUILD_DIR.directory?

    candidate = JSON.parse(BUILD_DIR.join("manifest.candidate.json").read)
    report = JSON.parse(BUILD_DIR.join("qa/runtime-validation.json").read)

    assert_equal "ILLUSTRATOR_READY", candidate.fetch("state")
    refute candidate.fetch("promotionAllowed")
    assert_equal "PENDING_ILLUSTRATOR", candidate.dig("finalManifest", "files", "base_templete.ai")
    assert_equal "ILLUSTRATOR_READY", report.fetch("overallStatus")
    refute report.fetch("pass")
    refute report.fetch("promotionAllowed")
    assert_equal "pass", report.dig("processBaseline", "status")
    assert_equal "fail", report.dig("processBaseline", "qualityGate", "status")
    assert_equal "thresholded absolute difference; no difference is black and difference is white",
      report.dig("gates", "gate3", "primaryVisualMethod", "difference")
  end
end
