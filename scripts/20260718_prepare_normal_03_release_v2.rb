#!/usr/bin/env ruby
# frozen_string_literal: true

require "digest"
require "fileutils"
require "json"
require "optparse"
require "pathname"

module Normal03ReleaseV2
  ROOT = Pathname.new(__dir__).parent.expand_path.freeze
  TEMPLATE_ID = "normal-03-v1"
  SOURCE_VERSION = "2026.07.17.1"
  TARGET_VERSION = "2026.07.18.1"
  SOURCE_AI_SHA256 = "d2818b52a89d7a60beaa38af4c906dee4aa8f0173cc45442c8b81636d0932beb"
  API_GOLDEN_SHA256 = "53a0539945e26734398ba33d44af44f02e9256d5e3053963b79610eaf673579e"
  REQUIRED_CANONICAL_NAMES = %w[
    property_version
    property_type
    is_it_done
    completion_date
    price
    room_size
    room_type
    life_information_distance
    life_information_name
    walking_time
    station_name
    line
    railway
    detail
    point3
    point2
    point1
    room_name
  ].freeze
  PROHIBITED_COMBINED_NAMES = %w[
    completion_date_and_is_it_done
    station_name_with_brackets
    line_and_railway
  ].freeze
  REQUIRED_RELEASE_ASSETS = %w[
    base_templete.ai
    text_layout_policy.config.json
    image_replace.config.json
    thumbnail.jpg
    manifest.json
  ].freeze
  REQUIRED_FIXTURE_CASES = %w[
    source-reference
    normal-adream
    long-multiline
    empty-values
  ].freeze
  CONFIG_DIR = ROOT.join("config", TEMPLATE_ID, TARGET_VERSION).freeze
  FIXTURE_DIR = ROOT.join("test/fixtures", TEMPLATE_ID, TARGET_VERSION).freeze
  PATCH_SCRIPT = ROOT.join("scripts/20260718_patch_normal_03_release_v2.jsx").freeze
  DEFAULT_BUILD_DIR = ROOT.join("output/residential_validation", "#{TEMPLATE_ID}-#{TARGET_VERSION}-build").freeze

  class Error < StandardError; end

  module_function

  def parse_json(path)
    document = JSON.parse(path.read)
    raise Error, "JSON root must be an object: #{path}" unless document.is_a?(Hash)

    document
  rescue JSON::ParserError => error
    raise Error, "invalid JSON #{path}: #{error.message}"
  end

  def sha256(path)
    Digest::SHA256.file(path).hexdigest
  end

  def lfs_pointer?(path)
    path.size < 1024 && path.read(200).start_with?("version https://git-lfs.github.com/spec/v1")
  end

  def assert(condition, message)
    raise Error, message unless condition
  end

  def assert_exact_names(actual, label)
    actual_strings = actual.map(&:to_s)
    assert(actual_strings.length == actual_strings.uniq.length, "#{label} contains duplicate names")
    assert(
      actual_strings.sort == REQUIRED_CANONICAL_NAMES.sort,
      "#{label} must contain exactly the canonical 18 keys; " \
        "missing=#{REQUIRED_CANONICAL_NAMES - actual_strings} extra=#{actual_strings - REQUIRED_CANONICAL_NAMES}"
    )
    assert(
      (actual_strings & PROHIBITED_COMBINED_NAMES).empty?,
      "#{label} contains prohibited combined keys"
    )
  end

  def validate_configuration!
    patch_config_path = CONFIG_DIR.join("illustrator_patch.config.json")
    policy_path = CONFIG_DIR.join("text_layout_policy.config.json")
    [patch_config_path, policy_path, PATCH_SCRIPT].each do |path|
      assert(path.file?, "required source is missing: #{path}")
    end

    patch_config = parse_json(patch_config_path)
    policy = parse_json(policy_path)
    assert(patch_config.fetch("templateId") == TEMPLATE_ID, "patch config templateId mismatch")
    assert(patch_config.fetch("sourceVersion") == SOURCE_VERSION, "patch config sourceVersion mismatch")
    assert(patch_config.fetch("targetVersion") == TARGET_VERSION, "patch config targetVersion mismatch")
    assert(patch_config.fetch("sourceAiSha256") == SOURCE_AI_SHA256, "patch config source AI hash mismatch")
    assert(patch_config.dig("routeSplit", "splitAt") == 7, "札幌市営地下鉄/南北線 must split at 7")
    assert_exact_names(patch_config.fetch("requiredCanonicalNames"), "requiredCanonicalNames")
    assert_exact_names(patch_config.fetch("bounds").map { |entry| entry.fetch("name") }, "logical bounds")
    assert_exact_names(policy.fetch("items").keys, "layout policy items")
    assert(patch_config.fetch("bounds").length == 18, "logical bounds count must be 18")
    assert(policy.fetch("items").length == 18, "layout policy item count must be 18")
    font_names = patch_config.fetch("requiredPostScriptNames")
    assert(font_names.length == 4 && font_names.uniq.length == 4, "exactly four unique required fonts are required")
    assert(font_names.all? { |name| name.is_a?(String) && !name.empty? }, "font names must be non-empty strings")
    assert(patch_config.fetch("textLayer") == "テキスト", "text layer contract mismatch")
    assert(patch_config.fetch("targetLayer") == "__text_bounds_debug__", "logical-bounds layer contract mismatch")
    assert(
      patch_config.dig("propertyType", "name") == "property_type",
      "property_type must have its own TextFrame"
    )
    assert(
      patch_config.dig("propertyType", "styleSourceFrame") != "room_name_two_lines",
      "property_type must not reuse the room_name TextFrame"
    )
    assert(
      patch_config.dig("propertyType", "expectedNestedGroupCount") == 2 &&
      patch_config.dig("propertyType", "outerGroupIndex") == 0,
      "property_type outline hierarchy contract mismatch"
    )

    source_text = PATCH_SCRIPT.read
    assert(!source_text.include?("adjusted_text_bounds.json"), "patch JSX must not edit generated bounds JSON")
    assert(!source_text.include?("base_text_bounds.json"), "patch JSX must not edit generated bounds JSON")
    assert(source_text.include?("validateCanonicalFrames"), "patch JSX must validate canonical TextFrames")
    assert(source_text.include?("resetLogicalBounds"), "patch JSX must rebuild logical bounds from config")

    {
      "patchConfig" => patch_config,
      "policy" => policy,
      "requiredPostScriptNames" => font_names,
      "files" => {
        patch_config_path.relative_path_from(ROOT).to_s => sha256(patch_config_path),
        policy_path.relative_path_from(ROOT).to_s => sha256(policy_path),
        PATCH_SCRIPT.relative_path_from(ROOT).to_s => sha256(PATCH_SCRIPT)
      }
    }
  end

  def validate_fixtures!
    provenance_path = FIXTURE_DIR.join("fixture-provenance.json")
    assert(provenance_path.file?, "fixture provenance is missing: #{provenance_path}")
    provenance = parse_json(provenance_path)
    assert_exact_names(provenance.fetch("canonicalKeys"), "fixture canonicalKeys")
    cases = provenance.fetch("cases")
    assert(cases.keys.sort == REQUIRED_FIXTURE_CASES.sort, "fixture case set mismatch")

    evidence = {}
    cases.each do |case_name, entry|
      payload_path = FIXTURE_DIR.join(entry.fetch("payloadPath"))
      input_path = FIXTURE_DIR.join(entry.fetch("inputPath"))
      assert(payload_path.file?, "fixture payload missing: #{payload_path}")
      assert(input_path.file?, "resolver input missing: #{input_path}")
      assert(sha256(payload_path) == entry.fetch("payloadSha256"), "payload hash mismatch: #{case_name}")
      assert(sha256(input_path) == entry.fetch("inputSha256"), "resolver input hash mismatch: #{case_name}")
      payload = parse_json(payload_path)
      display_map = payload.fetch("displayTextMap")
      assert(display_map.is_a?(Hash), "displayTextMap must be an object: #{case_name}")
      assert_exact_names(display_map.keys, "#{case_name} displayTextMap")
      assert(display_map.values.all? { |value| value.is_a?(String) }, "all canonical values must be strings")
      if case_name != "empty-values"
        assert(display_map.values.none?(&:empty?), "unexpected empty canonical value: #{case_name}")
      end
      recorded_empty = entry.fetch("emptyCanonicalKeys")
      actual_empty = display_map.filter_map { |key, value| key if value.empty? }
      assert(actual_empty == recorded_empty, "empty-key evidence mismatch: #{case_name}")
      evidence[case_name] = {
        "payload" => payload_path.relative_path_from(ROOT).to_s,
        "payloadSha256" => sha256(payload_path),
        "resolverInput" => input_path.relative_path_from(ROOT).to_s,
        "resolverInputSha256" => sha256(input_path),
        "canonicalKeyCount" => display_map.length,
        "emptyCanonicalKeys" => actual_empty,
        "lineCounts" => display_map.transform_values { |value| value.split("\n", -1).length }
      }
    end
    assert(
      evidence.fetch("normal-adream").fetch("payloadSha256") == API_GOLDEN_SHA256,
      "normal-adream fixture must be byte-identical to the API resolver golden"
    )

    {"provenance" => provenance, "cases" => evidence}
  end

  def verify_resolver_reproduction!(resolver_output_dir, fixtures)
    resolver_output_dir = Pathname.new(resolver_output_dir).expand_path
    assert(resolver_output_dir.directory?, "resolver reproduction directory is missing: #{resolver_output_dir}")
    expected_provenance = fixtures.fetch("provenance")
    actual_provenance_path = resolver_output_dir.join("fixture-provenance.json")
    assert(actual_provenance_path.file?, "resolver reproduction provenance is missing")
    actual_provenance = parse_json(actual_provenance_path)
    assert(
      actual_provenance.fetch("canonicalKeys") == expected_provenance.fetch("canonicalKeys"),
      "resolver reproduction canonical keys mismatch"
    )
    %w[residentialRepositoryCommit resolver testBuilder].each do |key|
      assert(
        actual_provenance.fetch(key) == expected_provenance.fetch(key),
        "resolver reproduction provenance mismatch: #{key}"
      )
    end

    comparisons = {}
    REQUIRED_FIXTURE_CASES.each do |case_name|
      expected = expected_provenance.fetch("cases").fetch(case_name)
      actual = actual_provenance.fetch("cases").fetch(case_name)
      %w[inputSha256 payloadSha256 displayTextMapSha256 emptyCanonicalKeys].each do |key|
        assert(actual.fetch(key) == expected.fetch(key), "resolver reproduction mismatch: #{case_name}.#{key}")
      end
      %w[inputPath payloadPath].each do |key|
        expected_path = FIXTURE_DIR.join(expected.fetch(key))
        actual_path = resolver_output_dir.join(actual.fetch(key))
        assert(actual_path.file?, "resolver reproduction output is missing: #{actual_path}")
        assert(sha256(actual_path) == sha256(expected_path), "resolver reproduction bytes differ: #{case_name}.#{key}")
      end
      comparisons[case_name] = {
        "status" => "pass",
        "inputSha256" => actual.fetch("inputSha256"),
        "payloadSha256" => actual.fetch("payloadSha256"),
        "lineHashVerified" => actual.fetch("displayTextLineSha256") == expected.fetch("displayTextLineSha256")
      }
    end
    {"status" => "pass", "generatedDirectory" => resolver_output_dir.to_s, "cases" => comparisons}
  end

  def validate_source_bundle!(source_bundle)
    manifest_path = source_bundle.join("manifest.json")
    assert(manifest_path.file?, "source manifest is missing: #{manifest_path}")
    manifest = parse_json(manifest_path)
    assert(manifest.fetch("templateId") == TEMPLATE_ID, "source templateId mismatch")
    assert(manifest.fetch("version") == SOURCE_VERSION, "source version mismatch")
    manifest_files = manifest.fetch("files")
    %w[base_templete.ai text_layout_policy.config.json image_replace.config.json thumbnail.jpg].each do |name|
      path = source_bundle.join(name)
      assert(path.file?, "source bundle asset is missing: #{path}")
      assert(!lfs_pointer?(path), "source asset is an unresolved Git LFS pointer: #{path}")
      actual = sha256(path)
      assert(actual == manifest_files.fetch(name), "source bundle hash mismatch: #{name}")
    end
    assert(sha256(source_bundle.join("base_templete.ai")) == SOURCE_AI_SHA256, "source AI hash mismatch")
    image_config = parse_json(source_bundle.join("image_replace.config.json"))
    photo_rules = image_config.fetch("rules")
    assert(photo_rules.length == 4, "source bundle must retain four photo rules")
    assert(
      photo_rules.map { |rule| rule.fetch("match") }.sort == [
        "(?:^|/)img_bathroom(?:/|$)",
        "(?:^|/)img_kitchen(?:/|$)",
        "(?:^|/)img_living(?:/|$)",
        "(?:^|/)img_powderroom(?:/|$)"
      ].sort,
      "source bundle photo rule set mismatch"
    )

    {
      "manifest" => manifest,
      "manifestSha256" => sha256(manifest_path),
      "files" => manifest_files.transform_keys(&:to_s),
      "bundlePath" => source_bundle.to_s,
      "photoRuleCount" => photo_rules.length,
      "planLayerPreservedByTextOnlyPatch" => true
    }
  end

  def validate_failure_report!(failure_report)
    assert(failure_report.file?, "failure report is missing: #{failure_report}")
    document = parse_json(failure_report)
    assert(document.fetch("status") == "fail", "failure source must remain a failing report")
    {
      "path" => failure_report.to_s,
      "sha256" => sha256(failure_report),
      "status" => document.fetch("status")
    }
  end

  def escape_apple_script(value)
    value.to_s.gsub("\\", "\\\\").gsub('"', '\\"')
  end

  def apple_script(jsx_path, config_path)
    <<~APPLESCRIPT
      with timeout of 600 seconds
        tell application id "com.adobe.illustrator" to do javascript (POSIX file "#{escape_apple_script(jsx_path)}") with arguments {"#{escape_apple_script(config_path)}"}
      end timeout
    APPLESCRIPT
  end

  def collect_process_baseline(demo_job)
    required = %w[
      output/final_output.ai
      output/final_output.pdf
      output/adjusted_text_bounds.json
      output/inject_content_to_final_output.log
    ]
    artifacts = required.to_h do |relative|
      path = demo_job.join(relative)
      [
        relative,
        {
          "path" => path.to_s,
          "exists" => path.file?,
          "bytes" => path.file? ? path.size : 0,
          "sha256" => path.file? ? sha256(path) : nil
        }
      ]
    end
    route_pass = artifacts.values.all? { |entry| entry.fetch("exists") && entry.fetch("bytes").positive? }
    {
      "role" => "process_golden_and_canonical_contract_baseline_only",
      "status" => route_pass ? "pass" : "fail",
      "routeGolden" => route_pass,
      "artifacts" => artifacts,
      "qualityGate" => {
        "status" => "fail",
        "knownFailures" => %w[room_size property_type detail],
        "knownWarnings" => ["source frame WARN", "band WARN"],
        "rule" => "Known demo-standard quality failures must remain visible and must not relax thresholds."
      }
    }
  end

  def build_report(build_dir:, source:, failure:, fixture:, fixture_reproduction:, config:, process_baseline:)
    report_path = build_dir.join("qa/runtime-validation.json")
    illustrator_command = "osascript #{build_dir.join('run-illustrator.applescript')}"
    common_pending = "Illustrator has intentionally not been executed."
    {
      "schemaVersion" => 1,
      "templateId" => TEMPLATE_ID,
      "sourceVersion" => SOURCE_VERSION,
      "targetVersion" => TARGET_VERSION,
      "overallStatus" => "ILLUSTRATOR_READY",
      "pass" => false,
      "promotionAllowed" => false,
      "responsibility" => "normal-03-v1 only; prepare the reproducible new-version build and stop before Illustrator",
      "failureSource" => failure,
      "sourceBundle" => source,
      "preflight" => {
        "status" => "pass",
        "sourceVersionImmutable" => true,
        "canonicalKeyCount" => REQUIRED_CANONICAL_NAMES.length,
        "canonicalKeys" => REQUIRED_CANONICAL_NAMES,
        "fixtureCases" => fixture.fetch("cases"),
        "resolverReproduction" => fixture_reproduction,
        "configurationSha256" => config.fetch("files"),
        "requiredPostScriptNames" => config.fetch("requiredPostScriptNames"),
        "photoRuleCount" => source.fetch("photoRuleCount"),
        "planLayerPreservedByTextOnlyPatch" => source.fetch("planLayerPreservedByTextOnlyPatch"),
        "generatedJsonDirectEdit" => false,
        "runtimeTemplateNameBranchAdded" => false
      },
      "fixesPrepared" => [
        "replace the property_type outline with a dedicated property_type TextFrame",
        "split completion_date/is_it_done and railway/line into canonical TextFrames",
        "split Life Information name/distance into one-to-one source TextFrames",
        "split room_type from its linked suffix and normalize suffix scale",
        "expand logical fit bounds and declare policy for property_type, point2, point3, room_type and price",
        "preserve the four photo frames, plan frame and static property_version artwork"
      ],
      "processBaseline" => process_baseline,
      "qualityGate" => {
        "status" => "not_run",
        "pass" => false,
        "template" => "normal-03-v1@#{TARGET_VERSION}",
        "rule" => "The new template must pass independently; demo-standard quality failures are not accepted."
      },
      "gates" => {
        "gate1" => {
          "name" => "static_bundle_preflight",
          "status" => "pass",
          "pass" => true,
          "scope" => "immutable source bundle, target patch specification, candidate manifest and required asset declarations",
          "evidence" => ["manifest.candidate.json", "input/base_templete.ai", "runtime/20260718_patch_normal_03_release_v2.jsx"],
          "postIllustratorFullBundle" => {
            "status" => "not_run",
            "pass" => false,
            "reason" => "The new AI SHA-256, derived metadata and final manifest cannot exist before Illustrator creates the new AI."
          },
          "unresolved" => [common_pending, "new AI and derived metadata are not available"]
        },
        "gate2" => {
          "name" => "canonical_contract",
          "status" => "pass",
          "pass" => true,
          "scope" => "real residential resolver payloads, exact 18 canonical keys and per-key/per-line final resolver strings",
          "evidence" => [
            "qa/fixtures/fixture-provenance.json",
            "qa/canonical-contract-verification.json",
            "qa/resolver-reproduction/fixture-provenance.json"
          ],
          "unresolved" => ["post-injection strings remain a Gate 3/4 check after Illustrator"]
        },
        "gate3" => {
          "name" => "generator_visual",
          "status" => "not_run",
          "pass" => false,
          "cases" => REQUIRED_FIXTURE_CASES,
          "primaryVisualMethod" => {
            "rasterConditions" => "source and final PDF use identical page dimensions, DPI and color space",
            "alignment" => "register source and final raster before comparison",
            "difference" => "thresholded absolute difference; no difference is black and difference is white",
            "requiredArtifacts" => [
              "source raster",
              "final-output raster",
              "50-percent overlay",
              "black-white absolute-difference image"
            ],
            "metrics" => [
              "threshold excludes antialiasing and compression noise",
              "text-region difference ratio",
              "image-region difference ratio"
            ],
            "roleOfFrameBoundsFits" => "supplementary only"
          },
          "evidence" => [],
          "unresolved" => [
            common_pending,
            "font/size/scale/baseline/coordinates and all fits remain unmeasured",
            "source-reference aligned black-white difference remains unmeasured"
          ]
        },
        "gate4" => {
          "name" => "residential_e2e",
          "status" => "not_run",
          "pass" => false,
          "processBaselineStatus" => process_baseline.fetch("status"),
          "qualityRegressionStatus" => "not_run",
          "evidence" => [],
          "unresolved" => [common_pending, "API->Worker->Illustrator->four-artifact route has not run"]
        },
        "gate5" => {
          "name" => "release_decision",
          "status" => "not_run",
          "pass" => false,
          "userVisualApproval" => false,
          "baseHueApproval" => false,
          "devRegistered" => false,
          "devIsActive" => false,
          "prodAction" => false,
          "unresolved" => [
            "clean-commit bundle is not available",
            "automatic gates are not complete",
            "USER_VISUAL_REVIEW_READY evidence has not been produced",
            "command-tower user has not explicitly approved"
          ]
        }
      },
      "illustrator" => {
        "status" => "ILLUSTRATOR_READY",
        "executed" => false,
        "command" => illustrator_command,
        "expectedDurationMinutes" => "2-4",
        "stopRequired" => true
      },
      "remaining" => [
        "run the prepared Illustrator patch command under command-tower coordination",
        "derive rather than hand-edit base_text_bounds/metadata",
        "run all four canonical cases and inspect text metrics, photos, plan, fixed elements and logs",
        "rasterize source-reference and final PDF under identical conditions, then save source/final/50-percent-overlay/black-white-diff and separate text/image difference ratios",
        "run demo-standard process regression separately from quality checks",
        "run residential API->Worker->Illustrator E2E",
        "prepare USER_VISUAL_REVIEW_READY artifacts and await the command-tower user's explicit approval"
      ]
    }.tap do |document|
      report_path.dirname.mkpath
      report_path.write(JSON.pretty_generate(document) + "\n")
    end
  end

  def prepare!(source_bundle:, failure_report:, demo_job:, resolver_output_dir:, build_dir: DEFAULT_BUILD_DIR)
    source_bundle = Pathname.new(source_bundle).expand_path
    failure_report = Pathname.new(failure_report).expand_path
    demo_job = Pathname.new(demo_job).expand_path
    resolver_output_dir = Pathname.new(resolver_output_dir).expand_path
    build_dir = Pathname.new(build_dir).expand_path
    assert(!build_dir.exist?, "build directory already exists; choose a fresh isolated path: #{build_dir}")

    configuration = validate_configuration!
    fixtures = validate_fixtures!
    fixture_reproduction = verify_resolver_reproduction!(resolver_output_dir, fixtures)
    source = validate_source_bundle!(source_bundle)
    failure = validate_failure_report!(failure_report)
    process_baseline = collect_process_baseline(demo_job)
    assert(process_baseline.fetch("status") == "pass", "demo-standard process baseline artifacts are incomplete")

    input_dir = build_dir.join("input")
    output_dir = build_dir.join("output")
    runtime_dir = build_dir.join("runtime")
    qa_dir = build_dir.join("qa")
    release_dir = build_dir.join("release-staging", TEMPLATE_ID, TARGET_VERSION)
    [input_dir, output_dir, runtime_dir, qa_dir, release_dir].each(&:mkpath)

    FileUtils.cp(source_bundle.join("base_templete.ai"), input_dir.join("base_templete.ai"))
    FileUtils.cp(CONFIG_DIR.join("illustrator_patch.config.json"), input_dir)
    FileUtils.cp(PATCH_SCRIPT, runtime_dir)
    FileUtils.cp(CONFIG_DIR.join("text_layout_policy.config.json"), release_dir)
    FileUtils.cp(source_bundle.join("image_replace.config.json"), release_dir)
    FileUtils.cp(source_bundle.join("thumbnail.jpg"), release_dir)
    FileUtils.cp_r(FIXTURE_DIR, qa_dir.join("fixtures"))
    FileUtils.cp_r(resolver_output_dir, qa_dir.join("resolver-reproduction"))
    qa_dir.join("canonical-contract-verification.json").write(
      JSON.pretty_generate(fixture_reproduction) + "\n"
    )
    FileUtils.cp(failure_report, qa_dir.join("failure-runtime-validation.json"))

    config_path = input_dir.join("illustrator_patch.config.json")
    staged_config = parse_json(config_path)
    staged_config["inputAi"] = "./base_templete.ai"
    staged_config["outputAi"] = "../output/base_templete.ai"
    staged_config["reportJson"] = "../qa/illustrator-patch-report.json"
    config_path.write(JSON.pretty_generate(staged_config) + "\n")

    apple_script_path = build_dir.join("run-illustrator.applescript")
    apple_script_path.write(
      apple_script(runtime_dir.join(PATCH_SCRIPT.basename), config_path)
    )

    candidate = {
      "schemaVersion" => 1,
      "state" => "ILLUSTRATOR_READY",
      "promotionAllowed" => false,
      "requiredAssets" => REQUIRED_RELEASE_ASSETS,
      "finalManifest" => {
        "templateId" => TEMPLATE_ID,
        "version" => TARGET_VERSION,
        "sourceCommit" => "PENDING_CLEAN_COMMIT",
        "schemaVersion" => 1,
        "files" => {
          "base_templete.ai" => "PENDING_ILLUSTRATOR",
          "text_layout_policy.config.json" => sha256(release_dir.join("text_layout_policy.config.json")),
          "image_replace.config.json" => sha256(release_dir.join("image_replace.config.json")),
          "thumbnail.jpg" => sha256(release_dir.join("thumbnail.jpg"))
        }
      },
      "source" => source
    }
    build_dir.join("manifest.candidate.json").write(JSON.pretty_generate(candidate) + "\n")
    release_dir.join("manifest.candidate.json").write(JSON.pretty_generate(candidate) + "\n")

    report = build_report(
      build_dir:,
      source:,
      failure: failure.merge("copiedEvidence" => "qa/failure-runtime-validation.json"),
      fixture: fixtures,
      fixture_reproduction:,
      config: configuration,
      process_baseline:
    )

    # Re-read the immutable source after all staging writes. A mismatch indicates
    # that preparation escaped the isolated target directory.
    after = validate_source_bundle!(source_bundle)
    assert(after.fetch("files") == source.fetch("files"), "source version changed during preparation")
    assert(sha256(input_dir.join("base_templete.ai")) == SOURCE_AI_SHA256, "staged source AI hash mismatch")

    {
      "buildDir" => build_dir.to_s,
      "report" => build_dir.join("qa/runtime-validation.json").to_s,
      "manifest" => build_dir.join("manifest.candidate.json").to_s,
      "illustratorCommand" => report.dig("illustrator", "command"),
      "expectedDurationMinutes" => report.dig("illustrator", "expectedDurationMinutes")
    }
  end
end

if $PROGRAM_NAME == __FILE__
  options = {
    build_dir: Normal03ReleaseV2::DEFAULT_BUILD_DIR
  }
  parser = OptionParser.new do |command|
    command.banner = "Usage: #{File.basename($PROGRAM_NAME)} --source-bundle PATH --failure-report PATH --demo-job PATH --resolver-output-dir PATH"
    command.on("--source-bundle PATH") { |value| options[:source_bundle] = Pathname.new(value) }
    command.on("--failure-report PATH") { |value| options[:failure_report] = Pathname.new(value) }
    command.on("--demo-job PATH") { |value| options[:demo_job] = Pathname.new(value) }
    command.on("--resolver-output-dir PATH") { |value| options[:resolver_output_dir] = Pathname.new(value) }
    command.on("--build-dir PATH") { |value| options[:build_dir] = Pathname.new(value) }
  end
  parser.parse!
  missing = %i[source_bundle failure_report demo_job resolver_output_dir].reject { |key| options[key] }
  abort("missing options: #{missing.join(', ')}\n#{parser}") unless missing.empty?

  begin
    puts JSON.pretty_generate(Normal03ReleaseV2.prepare!(**options))
  rescue Normal03ReleaseV2::Error => error
    warn "normal-03-v1 preparation failed: #{error.message}"
    exit 1
  end
end
