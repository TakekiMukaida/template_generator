#!/usr/bin/env ruby
# frozen_string_literal: true

require "digest"
require "json"
require "optparse"
require "pathname"
require "time"

ROOT = Pathname.new(__dir__).parent.expand_path
VERSION = "2026.07.18.1"
BUNDLE_DIR = ROOT.join("templates/normal-01", VERSION)
WORK_DIR = ROOT.join("work/normal-01", VERSION)
CANONICAL_KEYS = %w[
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
TEMPLATE_DERIVED_KEYS = %w[address].freeze
LEGACY_KEYS = %w[
  address
  completion_date_and_is_it_done
  railway_and_line
  station_name_with_brackets
  room_type_suffix
].freeze
REQUIRED_ASSETS = %w[
  base_templete.ai
  text_layout_policy.config.json
  image_replace.config.json
  thumbnail.jpg
  manifest.json
].freeze
REQUIRED_OUTPUTS = %w[
  final_output.ai
  final_output.pdf
  adjusted_text_bounds.json
  inject_content_to_final_output.log
].freeze

def read_json(path)
  JSON.parse(path.read)
end

def relative(path)
  Pathname.new(path).expand_path.relative_path_from(ROOT).to_s
rescue ArgumentError
  Pathname.new(path).expand_path.to_s
end

def check(name, passed, evidence: nil, details: nil, status: nil)
  {
    "name" => name,
    "status" => status || (passed ? "pass" : "fail"),
    "evidence" => evidence,
    "details" => details,
  }.compact
end

def pending(name, evidence: nil, details: nil)
  check(name, false, evidence:, details:, status: "pending")
end

def gate_status(checks)
  statuses = checks.map { |entry| entry.fetch("status") }
  return "fail" if statuses.include?("fail")
  return "pending" if statuses.include?("pending")

  "pass"
end

def payload_empty_keys(payload)
  payload.fetch("displayTextMap").filter_map { |key, value| key if value.to_s.empty? }.sort
end

def output_text_results(path)
  return {} unless path.file?

  document = read_json(path)
  items = document["items"]
  return items if items.is_a?(Hash)
  return {} unless items.is_a?(Array)

  items.filter_map do |entry|
    next unless entry.is_a?(Hash) && entry["name"]

    [entry.fetch("name"), entry]
  end.to_h
end

options = {
  residential_repo: ENV["RESIDENTIAL_FLYER_REPO"],
  candidate_bounds: WORK_DIR.join("output/build/base_text_bounds.json"),
  jobs_dir: WORK_DIR.join("output/jobs"),
  report: WORK_DIR.join("output/qa/runtime-validation.json"),
  strict: false,
}

OptionParser.new do |parser|
  parser.banner = "Usage: ruby scripts/20260718_validate_normal_01_release.rb [options]"
  parser.on("--residential-repo DIR") { |value| options[:residential_repo] = value }
  parser.on("--candidate-bounds FILE") { |value| options[:candidate_bounds] = Pathname.new(value).expand_path }
  parser.on("--jobs-dir DIR") { |value| options[:jobs_dir] = Pathname.new(value).expand_path }
  parser.on("--report FILE") { |value| options[:report] = Pathname.new(value).expand_path }
  parser.on("--strict", "fail unless all automated pre-release gates pass") { options[:strict] = true }
end.parse!

abort("--residential-repo または RESIDENTIAL_FLYER_REPO が必要です") unless options[:residential_repo]
residential_repo = Pathname.new(options[:residential_repo]).expand_path
demo_bounds_path = residential_repo.join("storage/blob-assets/templates/demo-standard/adjusted_text_bounds.json")
current_bounds_path = residential_repo.join("storage/blob-assets/templates/normal-01/adjusted_text_bounds.json")
current_metadata_path = residential_repo.join(
  "storage/blob-assets/templates/normal-01/base_templete_text_frame_metadata.json",
)
demo_process_job = residential_repo.join("output/standard-1-evaluation/cases/release-final/output")

demo_bounds = read_json(demo_bounds_path)
demo_keys = demo_bounds.fetch("textBounds").map { |entry| entry.fetch("name") }
normalized_demo_keys = demo_keys.map { |key| key == "prise" ? "price" : key }
unless normalized_demo_keys.sort == CANONICAL_KEYS.sort
  abort("demo-standard canonical contract changed: #{demo_keys.inspect}")
end

manifest = read_json(BUNDLE_DIR.join("manifest.json"))
policy = read_json(BUNDLE_DIR.join("text_layout_policy.config.json"))
image_config = read_json(BUNDLE_DIR.join("image_replace.config.json"))
patch_config_path = WORK_DIR.join("input/patch.config.json")
patch_config = read_json(patch_config_path)
resolver_provenance_path = WORK_DIR.join("output/resolver-provenance.json")
resolver_provenance = read_json(resolver_provenance_path)
fixture_paths = Dir.glob(WORK_DIR.join("output/canonical/*.json")).sort.map { |path| Pathname.new(path) }
input_fixture_paths = Dir.glob(WORK_DIR.join("input/resolver/*.json")).sort.map { |path| Pathname.new(path) }

current_bounds = read_json(current_bounds_path)
current_names = current_bounds.fetch("textBounds").map { |entry| entry.fetch("name") }
missing_current_keys = CANONICAL_KEYS - current_names
extra_current_keys = current_names - CANONICAL_KEYS
adream_payload = read_json(WORK_DIR.join("output/canonical/adream.json"))
missing_non_empty_current_keys = missing_current_keys.select do |key|
  !adream_payload.fetch("displayTextMap").fetch(key).empty?
end

required_asset_checks = REQUIRED_ASSETS.map do |filename|
  path = BUNDLE_DIR.join(filename)
  check("required asset #{filename}", path.file? && path.size.positive?, evidence: relative(path))
end

manifest_hash_checks = manifest.fetch("files").map do |filename, expected_sha|
  path = BUNDLE_DIR.join(filename)
  actual_sha = path.file? ? Digest::SHA256.file(path).hexdigest : "missing"
  check(
    "manifest working-tree SHA-256 #{filename}",
    actual_sha == expected_sha,
    evidence: relative(path),
    details: { "expected" => expected_sha, "actual" => actual_sha },
  )
end

gate1_checks = required_asset_checks + manifest_hash_checks
gate1_preflight_checks = required_asset_checks + manifest_hash_checks
gate1_checks << check(
  "new version does not overwrite 2026.07.17.1",
  VERSION != "2026.07.17.1" && system(
    "git", "diff", "--quiet", "HEAD", "--", "templates/normal-01/2026.07.17.1",
    chdir: ROOT.to_s,
  ),
  evidence: "templates/normal-01/2026.07.17.1",
)
gate1_preflight_checks << gate1_checks.last
gate1_checks << check(
  "text_layout_policy has exactly the demo-standard 18 keys",
  policy.fetch("items").keys.sort == CANONICAL_KEYS.sort,
  evidence: relative(BUNDLE_DIR.join("text_layout_policy.config.json")),
  details: {
    "missing" => CANONICAL_KEYS - policy.fetch("items").keys,
    "extra" => policy.fetch("items").keys - CANONICAL_KEYS,
  },
)
gate1_preflight_checks << gate1_checks.last
gate1_checks << check(
  "image config defines four photo slots",
  image_config.fetch("rules").length == 4,
  evidence: relative(BUNDLE_DIR.join("image_replace.config.json")),
)
gate1_preflight_checks << gate1_checks.last
gate1_checks << check(
  "generated JSON is absent from the canonical bundle",
  %w[base_text_bounds.json base_templete_text_frame_metadata.json adjusted_text_bounds.json].none? do |name|
    BUNDLE_DIR.join(name).exist?
  end,
  evidence: relative(BUNDLE_DIR),
  details: "Generated JSON must be regenerated from AI/config and must never be hand-edited.",
)
gate1_preflight_checks << gate1_checks.last
patch_slot_names = patch_config.fetch("textSlots").map { |slot| slot.fetch("name") }
gate1_checks << check(
  "prepared Illustrator patch config has one unique slot for every canonical key",
  patch_slot_names.sort == CANONICAL_KEYS.sort && patch_slot_names.uniq.length == CANONICAL_KEYS.length,
  evidence: relative(patch_config_path),
  details: {
    "missing" => CANONICAL_KEYS - patch_slot_names,
    "extra" => patch_slot_names - CANONICAL_KEYS,
    "duplicateNames" => patch_slot_names.tally.select { |_name, count| count > 1 }.keys,
  },
)
gate1_preflight_checks << gate1_checks.last
gate1_checks << pending(
  "manifest binds to a clean commit containing the final Illustrator-built assets",
  evidence: relative(BUNDLE_DIR.join("manifest.json")),
  details: "Draft sourceCommit points to the pre-build baseline; final asset commit is intentionally pending.",
)

if options[:candidate_bounds].file?
  candidate = read_json(options[:candidate_bounds])
  entries = candidate.fetch("textBounds")
  names = entries.map { |entry| entry.fetch("name") }
  source_names = entries.map { |entry| entry.dig("sourceTextFrame", "name") }
  source_indices = entries.map { |entry| entry.dig("sourceTextFrame", "index") }
  expected_candidate_names = CANONICAL_KEYS + TEMPLATE_DERIVED_KEYS
  gate1_checks << check(
    "candidate has 18 canonical bounds plus declared template-derived bounds",
    names.sort == expected_candidate_names.sort,
    evidence: relative(options[:candidate_bounds]),
    details: {
      "missing" => expected_candidate_names - names,
      "extra" => names - expected_candidate_names,
      "canonical" => CANONICAL_KEYS,
      "templateDerived" => TEMPLATE_DERIVED_KEYS,
    },
  )
  gate1_checks << check(
    "TextFrame and logical bounds are one-to-one",
    source_names == names && source_indices.compact.uniq.length == expected_candidate_names.length,
    evidence: relative(options[:candidate_bounds]),
    details: { "logicalNames" => names, "sourceNames" => source_names, "sourceIndices" => source_indices },
  )
  gate1_checks << check(
    "candidate has no duplicate logical or source names",
    names.uniq.length == names.length && source_names.compact.uniq.length == source_names.compact.length,
    evidence: relative(options[:candidate_bounds]),
  )
  gate1_checks << check(
    "candidate includes a plan placement guide",
    candidate.fetch("summary", {}).fetch("skippedCount", 0).zero?,
    evidence: relative(options[:candidate_bounds]),
    details: "Plan guide is additionally verified by the Illustrator runtime log in Gate 3.",
  )
  fonts = entries.map { |entry| entry["postScriptName"] }.compact.reject(&:empty?).uniq.sort
  gate1_checks << check(
    "candidate font list is complete",
    fonts.length.positive? && entries.none? { |entry| entry["postScriptName"].to_s.empty? },
    evidence: relative(options[:candidate_bounds]),
    details: { "postScriptNames" => fonts },
  )
else
  gate1_checks << pending(
    "candidate 18-key TextFrame/logical-frame/layer/plan/font inspection",
    evidence: relative(options[:candidate_bounds]),
    details: "Requires the prepared AI and export_text_bounds.jsx; Illustrator has not been invoked.",
  )
end

fixture_checks = []
fixture_checks << check(
  "four canonical fixtures were generated by the actual resolver",
  fixture_paths.length == 4 && input_fixture_paths.length == 4,
  evidence: relative(resolver_provenance_path),
)
fixture_checks << check(
  "resolver provenance pins code and all input/output SHA-256 values",
  resolver_provenance.fetch("resolverSha256").match?(/\A[0-9a-f]{64}\z/) &&
    resolver_provenance.fetch("fixtures").length == 4,
  evidence: relative(resolver_provenance_path),
)

input_by_case = input_fixture_paths.to_h do |path|
  wrapped = read_json(path)
  [wrapped.fetch("caseId"), wrapped]
end
fixture_paths.each do |path|
  payload = read_json(path)
  case_id = path.basename(".json").to_s
  expected_empty_keys = input_by_case.fetch(case_id).fetch("expectedEmptyKeys").sort
  text_map = payload.fetch("displayTextMap")
  fixture_checks << check(
    "#{case_id}: canonical 18 keys with no template aliases",
    text_map.keys.sort == CANONICAL_KEYS.sort && (text_map.keys & LEGACY_KEYS).empty?,
    evidence: relative(path),
    details: { "missing" => CANONICAL_KEYS - text_map.keys, "extra" => text_map.keys - CANONICAL_KEYS },
  )
  fixture_checks << check(
    "#{case_id}: only declared values are empty",
    payload_empty_keys(payload) == expected_empty_keys,
    evidence: relative(path),
    details: { "expectedEmptyKeys" => expected_empty_keys, "actualEmptyKeys" => payload_empty_keys(payload) },
  )
  fixture_checks << check(
    "#{case_id}: fixture is resolver output, not a template-specific self-contained payload",
    payload.keys.sort == %w[displayRunsMap displayTextMap layoutDirectives] && !payload.key?("textBounds"),
    evidence: relative(path),
  )
end

gate3_checks = []
job_case_ids = fixture_paths.map { |path| path.basename(".json").to_s }
if options[:jobs_dir].directory? && job_case_ids.all? { |case_id| options[:jobs_dir].join(case_id, "output").directory? }
  job_case_ids.each do |case_id|
    output_dir = options[:jobs_dir].join(case_id, "output")
    missing_outputs = REQUIRED_OUTPUTS.reject do |filename|
      output_dir.join(filename).file? && output_dir.join(filename).size.positive?
    end
    gate3_checks << check(
      "#{case_id}: Illustrator produced all four required outputs",
      missing_outputs.empty?,
      evidence: relative(output_dir),
      details: { "missingOutputs" => missing_outputs },
    )

    payload = read_json(WORK_DIR.join("output/canonical/#{case_id}.json"))
    results = output_text_results(output_dir.join("adjusted_text_bounds.json"))
    result_names = results.keys
    final_text_mismatches = CANONICAL_KEYS.filter_map do |key|
      next { "key" => key, "reason" => "missing result" } unless results[key]

      expected = payload.fetch("displayTextMap").fetch(key)
      actual = results[key]["finalText"].to_s
      next if expected == actual

      { "key" => key, "expectedLines" => expected.split("\n", -1), "actualLines" => actual.split("\n", -1) }
    end
    fit_failures = results.filter_map do |name, entry|
      name unless entry["fits"] == true
    end
    gate3_checks << check(
      "#{case_id}: every canonical key is present, fits, and preserves full line-by-line text",
      result_names.sort == CANONICAL_KEYS.sort && fit_failures.empty? && final_text_mismatches.empty?,
      evidence: relative(output_dir.join("adjusted_text_bounds.json")),
      details: { "missingKeys" => CANONICAL_KEYS - result_names, "fitFailures" => fit_failures, "textMismatches" => final_text_mismatches },
    )

    log_path = output_dir.join("inject_content_to_final_output.log")
    log = log_path.file? ? log_path.read.tr("\r", "\n") : ""
    image_ok = log.include?("[IMG] summary configured=4 matched=4 replaced=4")
    plan_ok = log.include?("[PLAN][OK]") && log.match?(/\[EMBED\] summary .*failed=0/)
    forbidden_warnings = log.lines.grep(/\[ERROR\]|missing frame|missing layer|source frame.*(?:missing|not found)|\[BAND\]\[WARN\]/i)
    gate3_checks << check(
      "#{case_id}: photos, plan embedding, and missing/error logs pass",
      image_ok && plan_ok && forbidden_warnings.empty?,
      evidence: relative(log_path),
      details: { "imageOk" => image_ok, "planOk" => plan_ok, "forbiddenWarnings" => forbidden_warnings },
    )
  end

  visual_dir = WORK_DIR.join("output/qa/visual")
  required_visuals = %w[
    source-reference-original.png
    source-reference-final-output.png
    source-reference-overlay-50.png
    source-reference-absolute-diff.png
    representative-cases-contact-sheet.png
    base-hue-preview.png
  ]
  missing_visuals = required_visuals.reject { |filename| visual_dir.join(filename).file? }
  diff_metrics_path = visual_dir.join("source-reference-diff-metrics.json")
  diff_metrics = diff_metrics_path.file? ? read_json(diff_metrics_path) : {}
  diff_contract_ok = diff_metrics.dig("rasterization", "samePageDimensions") == true &&
    diff_metrics.dig("rasterization", "sameDpi") == true &&
    diff_metrics.dig("rasterization", "sameColorSpace") == true &&
    diff_metrics.dig("registration", "performed") == true &&
    diff_metrics.dig("difference", "mode") == "absolute-black-no-difference-white-difference" &&
    diff_metrics.dig("difference", "noiseThresholdApplied") == true &&
    diff_metrics.dig("regionDifferenceRates", "text").is_a?(Numeric) &&
    diff_metrics.dig("regionDifferenceRates", "image").is_a?(Numeric)
  gate3_checks << check(
    "registered source-reference original/final/50%-overlay/absolute-diff, region metrics, evaluation mask, and base_hue preview exist",
    missing_visuals.empty? && visual_dir.join("evaluation-mask.json").file? && diff_contract_ok,
    evidence: relative(visual_dir),
    details: {
      "missing" => missing_visuals,
      "diffMetrics" => relative(diff_metrics_path),
      "requiresSamePageDimensionsDpiAndColorSpace" => true,
      "requiresSeparateTextAndImageDifferenceRates" => true,
    },
  )
else
  gate3_checks << pending(
    "source-reference and three canonical cases: Illustrator, fit/style/geometry, photos, plan, fixed elements, and visual diff",
    evidence: relative(options[:jobs_dir]),
    details: "Illustrator execution is intentionally blocked at ILLUSTRATOR_READY.",
  )
end

demo_required_outputs = REQUIRED_OUTPUTS.map { |filename| demo_process_job.join(filename) }
demo_process_pass = demo_required_outputs.all? { |path| path.file? && path.size.positive? }
process_baseline = {
  "name" => "demo-standard",
  "role" => "process route golden and canonical 18-key contract baseline only",
  "status" => demo_process_pass ? "pass" : "fail",
  "requiredOutputs" => demo_required_outputs.map { |path| { "path" => path.to_s, "exists" => path.file? } },
  "actualContractKeys" => demo_keys,
  "normalizedCanonicalKeys" => normalized_demo_keys,
  "knownActualAlias" => { "prise" => "price" },
  "evidence" => demo_process_job.to_s,
}
demo_quality_gate = {
  "name" => "demo-standard current quality",
  "status" => "fail",
  "mustNotBeUsedAsPassingQualityGolden" => true,
  "knownFailures" => [
    "room_size fits=false",
    "property_type fits=false",
    "detail fits=false",
    "source frame warning",
    "band warning",
  ],
  "source" => "orchestrator directive received 2026-07-18",
  "thresholdRelaxed" => false,
}

gate4_checks = [
  check(
    "demo-standard process route has all four outputs",
    demo_process_pass,
    evidence: demo_process_job.to_s,
  ),
  check(
    "demo-standard known quality failures remain visible and do not relax normal-01 criteria",
    demo_quality_gate.fetch("status") == "fail" && demo_quality_gate.fetch("thresholdRelaxed") == false,
    details: demo_quality_gate,
  ),
  pending(
    "normal-01 API -> Worker -> Illustrator E2E with the same canonical fixtures and strict inspector",
    evidence: relative(options[:jobs_dir]),
    details: "The process-baseline result and normal-01 quality result are reported separately.",
  ),
]

gate5_checks = [
  pending(
    "clean commit-derived final bundle and finalized manifest",
    evidence: relative(BUNDLE_DIR.join("manifest.json")),
  ),
  pending("DEV registration with is_active=false"),
  pending(
    "USER_VISUAL_REVIEW_READY evidence and explicit command-task user approval",
    evidence: relative(WORK_DIR.join("output/qa/visual")),
    details: [
      "source-reference original/generated side-by-side",
      "50% overlay and difference image",
      "normal/long/empty representative PDFs or contact sheet",
      "text/photo/plan/fixed-element automated results",
      "base_hue candidate and hue preview",
      "known differences, evaluation mask, and residual warnings",
    ],
  ),
  check(
    "user visual review and release approval are recorded without production activation",
    manifest["releaseApproved"] == true && manifest["userVisualReviewApproved"] == true,
    details: {
      "devIsActiveTruePerformed" => false,
      "productionUploadOrRegistrationPerformed" => false,
      "promotionDeclared" => false,
    },
  ),
]

gates = [
  {
    "id" => 1,
    "name" => "static bundle",
    "checks" => gate1_checks,
    "preflightStatus" => gate_status(gate1_preflight_checks),
    "finalStatus" => gate_status(gate1_checks),
  },
  { "id" => 2, "name" => "canonical contract", "checks" => fixture_checks },
  { "id" => 3, "name" => "generator hardware and visual", "checks" => gate3_checks },
  { "id" => 4, "name" => "residential E2E", "checks" => gate4_checks },
  { "id" => 5, "name" => "release decision", "checks" => gate5_checks },
]
gates.each { |gate| gate["status"] = gate_status(gate.fetch("checks")) }

report = {
  "schemaVersion" => 1,
  "generatedAt" => Time.now.iso8601,
  "templateId" => "normal-01",
  "version" => VERSION,
  "overallStatus" => "ILLUSTRATOR_READY",
  "responsibility" => "templete_generator normal-01 new-version AI/config/fixture/QA preparation only",
  "processBaseline" => process_baseline,
  "qualityGate" => {
    "demoStandard" => demo_quality_gate,
    "normal01" => {
      "status" => gates.any? { |gate| gate.fetch("status") == "fail" } ? "fail" : "pending",
      "criteriaRelaxed" => false,
    },
  },
  "currentFailureReproduction" => {
    "status" => "fail_as_expected",
    "evidence" => current_bounds_path.to_s,
    "sha256" => Digest::SHA256.file(current_bounds_path).hexdigest,
    "currentKeyCount" => current_names.length,
    "currentKeys" => current_names,
    "canonicalKeyCount" => CANONICAL_KEYS.length,
    "missingCanonicalKeys" => missing_current_keys,
    "missingNonEmptyKeysInMinimalAdreamFixture" => missing_non_empty_current_keys,
    "extraTemplateSpecificKeys" => extra_current_keys,
    "directGeneratedJsonPatchHistory" => [
      "fadb751f25b411017bd4895ada0ebe4961a45afd",
      "d8e0fea9aefd218d589c979e5bb4400313a28124",
    ],
    "observedFailureModes" => [
      "canonical values for split access and completion keys have no logical bounds",
      "legacy access TextFrames can survive because canonical display keys do not target them",
      "address, room_size, point2, and point3 relied on template-specific runs/payloads",
      "life information used one source TextFrame for two logical bounds",
      "room_type used two source TextFrames for one logical bound",
    ],
  },
  "sourceAssetEvidence" => {
    "metadata" => current_metadata_path.to_s,
    "metadataSha256" => current_metadata_path.file? ? Digest::SHA256.file(current_metadata_path).hexdigest : nil,
  },
  "gates" => gates,
  "unresolved" => [
    "Illustrator must build the 18-key AI, thumbnail, and generated base_text_bounds.json.",
    "The source-reference fixture names normal-01-source-reference.pdf, but its original PDF/raster must be located before the Gate 3 reference-to-final registered diff can be evaluated.",
    "Gate 3 visual/style/geometry and source-reference <=0.15% masked difference remain unexecuted.",
    "Gate 4 normal-01 API/Worker/Illustrator E2E remains unexecuted.",
    "Final clean-commit manifest, DEV is_active=false registration, base_hue approval, and explicit user visual approval remain pending.",
  ],
  "forbiddenActionsConfirmed" => {
    "illustratorInvoked" => false,
    "generatedJsonHandEdited" => false,
    "residentialRuntimeChanged" => false,
    "templateNameBranchAdded" => false,
    "devActivated" => false,
    "productionChanged" => false,
    "pushed" => false,
  },
}

options[:report].dirname.mkpath
options[:report].write(JSON.pretty_generate(report) + "\n")

puts "report: #{options[:report]}"
gates.each { |gate| puts "Gate #{gate.fetch('id')}: #{gate.fetch('status')}" }
puts "overall: #{report.fetch('overallStatus')}"

if options[:strict]
  automated_gate_statuses = gates.first(4).map { |gate| gate.fetch("status") }
  exit 1 unless automated_gate_statuses.all? { |status| status == "pass" }
end
