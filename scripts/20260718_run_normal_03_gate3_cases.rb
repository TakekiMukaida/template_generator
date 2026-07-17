#!/usr/bin/env ruby
# frozen_string_literal: true

require "digest"
require "fileutils"
require "json"
require "open3"
require "optparse"
require "pathname"
require_relative "../lib/residential_flyer_local"

ROOT = Pathname.new(__dir__).parent.expand_path.freeze
TEMPLATE_ID = "normal-03-v1"
VERSION = "2026.07.18.1"
CASE_NAMES = %w[source-reference normal-adream long-multiline empty-values].freeze
REQUIRED_OUTPUTS = ResidentialFlyerLocal::REQUIRED_OUTPUT_FILENAMES.freeze
REQUIRED_FONTS = %w[
  KinutaMaruMaruGCSrStdN-R KozGoPr6N-Medium KozGoPro-Regular SourceHanSansJP-Normal
].freeze
REQUIRED_NAMES = %w[
  property_version property_type is_it_done completion_date price room_size room_type
  life_information_distance life_information_name walking_time station_name line railway
  detail point3 point2 point1 room_name
].freeze
REQUIRED_PHOTOS = %w[img_living img_kitchen img_bathroom img_powderroom].freeze

class Gate3CaseError < StandardError; end

def sha256(path)
  Digest::SHA256.file(path).hexdigest
end

def read_json(path)
  JSON.parse(path.read)
rescue JSON::ParserError => error
  raise Gate3CaseError, "invalid JSON #{path}: #{error.message}"
end

def write_json(path, value)
  path.dirname.mkpath
  path.write(JSON.pretty_generate(value) + "\n")
end

def assert!(condition, message)
  raise Gate3CaseError, message unless condition
end

def escape_apple_script(value)
  value.to_s.gsub("\\", "\\\\").gsub('"', '\\"')
end

def run_illustrator_audit!(jsx_path, config_path)
  script = <<~APPLESCRIPT
    with timeout of 600 seconds
      tell application id "com.adobe.illustrator" to do javascript (POSIX file "#{escape_apple_script(jsx_path)}") with arguments {"#{escape_apple_script(config_path)}"}
    end timeout
  APPLESCRIPT
  stdout, stderr, status = Open3.capture3("osascript", "-e", script)
  return stdout if status.success?

  raise Gate3CaseError, "Illustrator read-only audit failed:\n#{[stdout, stderr].reject(&:empty?).join("\n")}"
end

def normalized_lines(value)
  value.to_s.gsub("\r\n", "\n").gsub("\r", "\n")
end

def strip_configured_affixes(value, prefixes, suffixes)
  output = value.to_s.strip
  loop do
    before = output
    Array(prefixes).each do |prefix|
      output = output.delete_prefix(prefix.to_s).strip unless prefix.to_s.empty?
    end
    Array(suffixes).each do |suffix|
      output = output.delete_suffix(suffix.to_s).strip unless suffix.to_s.empty?
    end
    break if output == before
  end
  output
end

def expected_final_text(name, value, policy)
  output = normalized_lines(value)
  transformations = []
  if output.empty?
    return {"value" => "", "transformations" => transformations, "comparison" => "exact"}
  end
  pattern = policy["templateValuePattern"]
  if pattern.is_a?(Hash)
    if pattern["numericOnly"]
      numeric = output.scan(/[0-9０-９]+/).join
      output = numeric
      transformations << "templateValuePattern.numericOnly"
    else
      output = strip_configured_affixes(
        output,
        pattern["stripInputPrefixes"],
        pattern["stripInputSuffixes"]
      )
      transformations << "templateValuePattern.stripInputAffixes" if
        pattern["stripInputPrefixes"] || pattern["stripInputSuffixes"]
    end
    prefix = pattern.fetch("prefix", "")
    suffix = pattern.fetch("suffix", "")
    output = "#{prefix}#{output}#{suffix}"
    transformations << "templateValuePattern.prefixSuffix" unless prefix.empty? && suffix.empty?
  end
  comparison = "exact"
  if name == "life_information_distance"
    comparison = "stripLeadingDotFillersPerLine"
    transformations << "lifeInformation.dotLeaderFillers"
  end
  {"value" => output, "transformations" => transformations, "comparison" => comparison}
end

def canonical_text_matches?(expected, actual, comparison)
  return actual == expected unless comparison == "stripLeadingDotFillersPerLine"

  actual.split("\n", -1).map { |line| line.sub(/\A・+/, "") } == expected.split("\n", -1)
end

def audit_final_output!(case_name, job_dir, required_names)
  qa_dir = job_dir.join("qa")
  ai = job_dir.join("output/final_output.ai")
  ai_audit_config = qa_dir.join("final-ai-audit.config.json")
  style_audit_config = qa_dir.join("final-text-style-audit.config.json")
  ai_audit_path = qa_dir.join("final-ai-audit.json")
  style_audit_path = qa_dir.join("final-text-style-audit.json")
  write_json(
    ai_audit_config,
    {
      "inputAi" => ai.to_s,
      "outputJson" => ai_audit_path.to_s,
      "requiredCanonicalNames" => required_names,
      "requiredPostScriptNames" => REQUIRED_FONTS,
      "requiredLayers" => ["テキスト", "背景", "間取り"],
      "targetLayer" => "__text_bounds_debug__",
      "requireLogicalBounds" => false,
      "requiredPhotoNames" => REQUIRED_PHOTOS,
      "planLayer" => "間取り"
    }
  )
  write_json(
    style_audit_config,
    {
      "documents" => [{"label" => case_name, "inputAi" => ai.to_s}],
      "names" => required_names,
      "outputJson" => style_audit_path.to_s
    }
  )
  run_illustrator_audit!(ROOT.join("scripts/20260718_audit_normal_03_release_v2.jsx"), ai_audit_config)
  run_illustrator_audit!(ROOT.join("scripts/audit_text_character_styles.jsx"), style_audit_config)
  [read_json(ai_audit_path), read_json(style_audit_path), ai_audit_path, style_audit_path]
end

def validate_style_audit!(case_name, style_audit, expected_final, required_names)
  documents = style_audit.fetch("documents")
  assert!(documents.length == 1, "#{case_name}: expected exactly one final text-style audit document")
  frames = documents.first.fetch("frames")
  frame_map = frames.to_h { |frame| [frame.fetch("name"), frame] }
  missing = required_names - frame_map.keys
  duplicates = frames.group_by { |frame| frame.fetch("name") }.select { |_name, values| values.length != 1 }.keys
  assert!(missing.empty? && duplicates.empty?, "#{case_name}: final AI canonical TextFrame mismatch missing=#{missing.join(',')} duplicates=#{duplicates.join(',')}")
  mismatches = required_names.filter_map do |name|
    actual = normalized_lines(frame_map.fetch(name).fetch("contents"))
    expected = expected_final.fetch(name).fetch("value")
    next if canonical_text_matches?(expected, actual, expected_final.fetch(name).fetch("comparison"))

    "#{name}: expected=#{expected.inspect} actual=#{actual.inspect} comparison=#{expected_final.fetch(name).fetch('comparison')}"
  end
  assert!(mismatches.empty?, "#{case_name}: final AI text mismatch:\n#{mismatches.join("\n")}")
  metric_issues = frames.flat_map do |frame|
    characters = frame.fetch("characters")
    [
      ("#{frame.fetch('name')}: no characters" if !expected_final.fetch(frame.fetch("name")).fetch("value").empty? && characters.empty?),
      *characters.filter_map do |character|
        next if character.fetch("postScriptName").to_s != "" && character.fetch("fontSize").to_f.positive? &&
          character.fetch("horizontalScale").to_f.positive? && character.fetch("verticalScale").to_f.positive?

        "#{frame.fetch('name')}[#{character.fetch('index')}]: incomplete font/scale metric"
      end
    ].compact
  end
  assert!(metric_issues.empty?, "#{case_name}: font/scale metric issues:\n#{metric_issues.join("\n")}")
  {"frameCount" => frames.length, "fontMetricIssues" => metric_issues}
end

def snapshot_runtime!(residential_root, destination)
  source_jsx = residential_root.join("packages/backend/illustrator/dist/inject_content_to_final_output.jsx")
  source_config = residential_root.join("packages/backend/illustrator/deploy/inject_content_to_final_output.config.json")
  [source_jsx, source_config].each { |path| assert!(path.file?, "runtime source missing: #{path}") }
  destination.mkpath
  FileUtils.cp(source_jsx, destination.join("inject_content_to_final_output.jsx"))
  config = read_json(source_config)
  # The Gate 3 fixtures have no replacement assets. Keep the source AI's four
  # photos and plan, but exercise the actual worker JSX for all canonical text.
  %w[bandReplace qrReplace planReplace].each do |key|
    config[key] ||= {}
    config[key]["enabled"] = false
  end
  write_json(destination.join("inject_content_to_final_output.config.json"), config)
  provenance = {
    "sourceRuntime" => {
      "jsx" => {"path" => source_jsx.to_s, "sha256" => sha256(source_jsx)},
      "config" => {"path" => source_config.to_s, "sha256" => sha256(source_config)}
    },
    "stagedRuntime" => {
      "jsxSha256" => sha256(destination.join("inject_content_to_final_output.jsx")),
      "configSha256" => sha256(destination.join("inject_content_to_final_output.config.json"))
    },
    "nonTextReplacementPolicy" => "band/qr/plan replacement disabled because fixtures intentionally preserve source fixed assets; text injection uses the unmodified residential worker JSX."
  }
  write_json(destination.join("provenance.json"), provenance)
  provenance
end

def prepare_job!(job_dir, template_ai, template_bounds, fixture, runtime_dir)
  assert!(!job_dir.exist?, "job directory already exists: #{job_dir}")
  input = job_dir.join("input")
  input.mkpath
  FileUtils.cp(template_ai, input.join("base_templete.ai"))
  FileUtils.cp(template_bounds, input.join("adjusted_text_bounds.template.json"))
  write_json(input.join("image_replace.config.json"), {"rules" => []})
  write_json(input.join("required_fonts.json"), {"postScriptNames" => REQUIRED_FONTS})
  FileUtils.cp(fixture, input.join("property_input.json"))
  runner = ResidentialFlyerLocal::Runner.new(
    job_dir: job_dir,
    runtime_dir: runtime_dir,
    property_json: input.join("property_input.json"),
    required_fonts_json: input.join("required_fonts.json"),
    timeout_seconds: 600,
    check_fonts: true
  )
  outputs = runner.run!
  [runner, outputs]
end

def inspect_case!(case_name, job_dir, fixture, policy_items)
  expected_input = read_json(fixture).fetch("displayTextMap")
  assert!(expected_input.keys.sort == REQUIRED_NAMES.sort, "#{case_name}: canonical fixture is not exactly the standard 18 keys")
  expected_final = expected_input.to_h do |name, value|
    [name, expected_final_text(name, value, policy_items.fetch(name, {}))]
  end
  output = job_dir.join("output")
  missing_outputs = REQUIRED_OUTPUTS.reject { |name| output.join(name).file? && output.join(name).size.positive? }
  assert!(missing_outputs.empty?, "#{case_name}: missing output artifacts: #{missing_outputs.join(', ')}")
  adjusted = read_json(output.join("adjusted_text_bounds.json"))
  results = adjusted.fetch("items")
  missing_results = REQUIRED_NAMES.reject { |key| results.key?(key) }
  assert!(missing_results.empty?, "#{case_name}: injection results missing: #{missing_results.join(', ')}")
  actual_final = results.to_h do |name, entry|
    [name, normalized_lines(entry.fetch("finalText", ""))]
  end
  text_mismatches = REQUIRED_NAMES.filter_map do |name|
    expected = expected_final.fetch(name).fetch("value")
    actual = actual_final.fetch(name)
    next if canonical_text_matches?(expected, actual, expected_final.fetch(name).fetch("comparison"))

    "#{name}: expected=#{expected.inspect} actual=#{actual.inspect} comparison=#{expected_final.fetch(name).fetch('comparison')}"
  end
  assert!(text_mismatches.empty?, "#{case_name}: final text differs from canonical payload after declared generic normalization:\n#{text_mismatches.join("\n")}")
  log = output.join("inject_content_to_final_output.log").read.tr("\r", "\n")
  errors = log.lines.grep(/(?:^\[ERROR\]|^ERROR:|\[MISSING\])/i)
  source_frame_warnings = log.lines.grep(/\[WARN\].*source frame not found/i)
  assert!(errors.empty?, "#{case_name}: missing/error log entries:\n#{errors.join}")
  failed_fits = results.filter_map do |name, entry|
    name unless entry.is_a?(Hash) && entry.fetch("fits", false) == true
  end
  assert!(failed_fits.empty?, "#{case_name}: fits=false for #{failed_fits.join(', ')}")
  final_text_frame_names = REQUIRED_NAMES.select { |name| !expected_final.fetch(name).fetch("value").empty? }
  ai_audit, style_audit, ai_audit_path, style_audit_path = audit_final_output!(case_name, job_dir, final_text_frame_names)
  assert!(ai_audit.fetch("status") == "pass", "#{case_name}: final AI asset audit failed")
  style_metrics = validate_style_audit!(case_name, style_audit, expected_final, final_text_frame_names)
  {
    "status" => "pass",
    "fixture" => fixture.to_s,
    "fixtureSha256" => sha256(fixture),
    "outputs" => REQUIRED_OUTPUTS.to_h { |name| [name, {"path" => output.join(name).to_s, "sha256" => sha256(output.join(name))}] },
    "canonicalInputTextByKeyAndLine" => expected_input.transform_values { |value| normalized_lines(value).split("\n", -1) },
    "expectedFinalTextByKeyAndLine" => expected_final.transform_values { |value| value.fetch("value").split("\n", -1) },
    "actualFinalTextByKeyAndLine" => actual_final.transform_values { |value| value.split("\n", -1) },
    "declaredGenericNormalizations" => expected_final.transform_values { |value| value.fetch("transformations") },
    "canonicalTextPreserved" => true,
    "fitsFalse" => failed_fits,
    "missingErrorLogLines" => errors,
    "sourceFrameWarnings" => source_frame_warnings,
    "sourceFrameWarningDisposition" => "reported for review; final AI canonical-frame and final-text audits are the pass/fail authority",
    "photoPolicy" => "source four photo frames preserved; no replacement assets supplied",
    "planPolicy" => "source plan preserved; plan replacement disabled",
    "finalAiAudit" => {"path" => ai_audit_path.to_s, "sha256" => sha256(ai_audit_path), "summary" => ai_audit},
    "finalTextStyleAudit" => {"path" => style_audit_path.to_s, "sha256" => sha256(style_audit_path), "summary" => style_metrics}
  }
end

options = {
  build_dir: ROOT.join("output/residential_validation/#{TEMPLATE_ID}-#{VERSION}-build"),
  residential_root: Pathname.new("/Users/takekimukaida/Documents/Internship/AITech/auto-flyer/residential-flyer"),
  resume: false,
  template_ai: nil,
  template_bounds: nil,
  policy_path: nil,
  fixture_dir: nil,
  case_names: CASE_NAMES
}
OptionParser.new do |parser|
  parser.on("--build-dir PATH") { |value| options[:build_dir] = Pathname.new(value).expand_path }
  parser.on("--residential-root PATH") { |value| options[:residential_root] = Pathname.new(value).expand_path }
  parser.on("--resume") { options[:resume] = true }
  parser.on("--template-ai PATH") { |value| options[:template_ai] = Pathname.new(value).expand_path }
  parser.on("--template-bounds PATH") { |value| options[:template_bounds] = Pathname.new(value).expand_path }
  parser.on("--policy-path PATH") { |value| options[:policy_path] = Pathname.new(value).expand_path }
  parser.on("--fixture-dir PATH") { |value| options[:fixture_dir] = Pathname.new(value).expand_path }
  parser.on("--case-names NAMES") { |value| options[:case_names] = value.split(",").reject(&:empty?) }
end.parse!

begin
  build_dir = Pathname.new(options.fetch(:build_dir)).expand_path
  residential_root = Pathname.new(options.fetch(:residential_root)).expand_path
  template_ai = options.fetch(:template_ai) || ROOT.join("templates", TEMPLATE_ID, VERSION, "base_templete.ai")
  policy_path = options.fetch(:policy_path) || ROOT.join("templates", TEMPLATE_ID, VERSION, "text_layout_policy.config.json")
  policy_items = read_json(policy_path).fetch("items")
  template_bounds = options.fetch(:template_bounds) || build_dir.join("qa/base_text_bounds.json")
  fixture_dir = options.fetch(:fixture_dir) || build_dir.join("qa/fixtures")
  assert!(template_ai.file?, "final Gate 1 AI is missing: #{template_ai}")
  assert!(template_bounds.file?, "derived text bounds are missing: #{template_bounds}")
  runtime_dir = build_dir.join("qa/runtime")
  runtime_provenance = if options.fetch(:resume)
    assert!(runtime_dir.join("provenance.json").file?, "cannot resume without the existing runtime provenance")
    read_json(runtime_dir.join("provenance.json"))
  else
    assert!(!runtime_dir.exist?, "runtime snapshot already exists: #{runtime_dir}; use --resume to re-audit existing outputs")
    snapshot_runtime!(residential_root, runtime_dir)
  end

  cases = {}
  options.fetch(:case_names).each do |case_name|
    fixture = fixture_dir.join("canonical-#{case_name}.json")
    assert!(fixture.file?, "fixture missing: #{fixture}")
    job_dir = build_dir.join("qa/cases", case_name, "job")
    prepare_job!(job_dir, template_ai, template_bounds, fixture, runtime_dir) unless job_dir.exist?
    cases[case_name] = inspect_case!(case_name, job_dir, fixture, policy_items)
  end

  report = {
    "schemaVersion" => 1,
    "templateId" => TEMPLATE_ID,
    "version" => VERSION,
    "status" => "pass",
    "gate" => "gate3_runtime_text_and_assets",
    "runtimeProvenance" => runtime_provenance,
    "cases" => cases,
    "canonicalPayloadOnly" => true,
    "templateSpecificPayloadUsed" => false,
    "generatedJsonDirectEdit" => false
  }
  write_json(build_dir.join("qa/gate3-runtime-validation.json"), report)
  puts JSON.pretty_generate(report)
rescue Gate3CaseError, ResidentialFlyerLocal::Error => error
  warn "normal-03-v1 Gate 3 runtime case validation failed: #{error.message}"
  exit 1
end
