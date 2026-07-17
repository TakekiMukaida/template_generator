#!/usr/bin/env ruby
# frozen_string_literal: true

# Writes the machine-readable stop report for the true-source normal-03 lane.
# It never edits worker-derived JSON; every output here is a new QA report or
# a candidate-only manifest derived from the isolated r4 assets.

require "digest"
require "json"
require "optparse"
require "pathname"

ROOT = Pathname.new(__dir__).parent.expand_path.freeze
TEMPLATE_ID = "normal-03-v1"
VERSION = "2026.07.18.1"
VISUAL_THRESHOLD = 0.0015

def read_json(path)
  JSON.parse(path.read)
end

def sha256(path)
  Digest::SHA256.file(path).hexdigest
end

def write_json(path, value)
  path.dirname.mkpath
  path.write(JSON.pretty_generate(value) + "\n")
end

options = {
  build_dir: ROOT.join("output/residential_validation/normal-03-v1-2026.07.18.1-true-source-candidate-r4"),
  visual_build_dir: ROOT.join("output/residential_validation/normal-03-v1-2026.07.18.1-true-source-candidate-r3"),
  resolver_build_dir: ROOT.join("output/residential_validation/normal-03-v1-2026.07.18.1-build-r6")
}
OptionParser.new do |parser|
  parser.on("--build-dir PATH") { |value| options[:build_dir] = Pathname.new(value).expand_path }
  parser.on("--visual-build-dir PATH") { |value| options[:visual_build_dir] = Pathname.new(value).expand_path }
  parser.on("--resolver-build-dir PATH") { |value| options[:resolver_build_dir] = Pathname.new(value).expand_path }
end.parse!

build_dir = options.fetch(:build_dir).expand_path
visual_build_dir = options.fetch(:visual_build_dir).expand_path
resolver_build_dir = options.fetch(:resolver_build_dir).expand_path
qa = build_dir.join("qa")
stage = build_dir.join("release-staging", TEMPLATE_ID, VERSION)
gate1_path = qa.join("gate1-static-validation.json")
visual_path = visual_build_dir.join("qa/visual-reference-equivalent/runs/true-source-r1/visual-validation.json")
visual_runtime_path = visual_build_dir.join("qa/visual-reference-equivalent/runs/true-source-r1/runtime-validation.json")
long_path = qa.join("cases/long-multiline/job/output/adjusted_text_bounds.json")
old_supersession = ROOT.join("output/residential_validation/normal-03-v1-2026.07.18.1-build-r13/qa/visual-reference-equivalent/mixed-input-visual-report-supersession.json")
[gate1_path, visual_path, visual_runtime_path, long_path, old_supersession].each { |path| abort "missing evidence: #{path}" unless path.file? }

manifest_assets = %w[base_templete.ai text_layout_policy.config.json image_replace.config.json thumbnail.jpg].to_h do |name|
  path = name == "base_templete.ai" ? build_dir.join("output", name) : stage.join(name)
  abort "candidate asset missing: #{path}" unless path.file? && path.size.positive?
  [name, sha256(path)]
end
manifest_path = stage.join("manifest.json")
write_json(
  manifest_path,
  {
    "templateId" => TEMPLATE_ID,
    "version" => VERSION,
    "sourceCommit" => "PENDING_CLEAN_COMMIT",
    "schemaVersion" => 1,
    "candidateOnly" => true,
    "files" => manifest_assets
  }
)

gate1 = read_json(gate1_path)
visual = read_json(visual_path)
visual_runtime = read_json(visual_runtime_path)
long = read_json(long_path)
long_fits_false = long.fetch("items").filter_map { |name, entry| name unless entry.fetch("fits", false) == true }
resolver_gate2 = resolver_build_dir.join("qa/canonical-contract-verification.json")
resolver_runtime = resolver_build_dir.join("qa/gate3-runtime-validation.json")
resolver_evidence = [resolver_gate2, resolver_runtime].select(&:file?).map { |path| {"path" => path.to_s, "sha256" => sha256(path)} }
visual_ratio = visual.dig("differenceRatios", "all", "ratio")
visual_pass = visual_ratio && visual_ratio <= VISUAL_THRESHOLD

supersession = {
  "schemaVersion" => 1,
  "templateId" => TEMPLATE_ID,
  "status" => "superseded",
  "previousReport" => {"path" => old_supersession.to_s, "sha256" => sha256(old_supersession)},
  "reason" => "r6/r13 comparisons used a legacy runtime-generated PDF or mixed inputs. They are derived baselines, not comparisons against original AI SHA b991ebabafd7789020f4a5db5b96806db26a51832f14dbb93268b9f3b01d0b12.",
  "replacementTrueSource" => {
    "export" => ROOT.join("output/residential_validation/normal-03-v1-2026.07.18.1-true-source-r4/qa/true-source/true-source-export-validation.json").to_s,
    "visualValidation" => visual_path.to_s
  }
}
supersession_path = qa.join("true-source-baseline-supersession.json")
write_json(supersession_path, supersession)

report = {
  "schemaVersion" => 1,
  "templateId" => TEMPLATE_ID,
  "version" => VERSION,
  "overallStatus" => "fail",
  "pass" => false,
  "promotionAllowed" => false,
  "responsibility" => "normal-03-v1 true-source lane only; no other template or residential production runtime change",
  "processBaseline" => {
    "status" => "pass",
    "role" => "demo-standard remains API->Worker->Illustrator route and canonical-contract baseline only",
    "qualityGate" => "not used as a quality golden; its known failures remain failures",
    "evidence" => resolver_evidence
  },
  "qualityGate" => {
    "status" => "fail",
    "visualThreshold" => VISUAL_THRESHOLD,
    "trueSourceDifferenceRatio" => visual_ratio,
    "trueSourceVisualPass" => visual_pass,
    "longMultilineFitsFalse" => long_fits_false
  },
  "gates" => {
    "gate1" => {
      "status" => gate1.fetch("status"),
      "pass" => gate1.fetch("status") == "pass",
      "evidence" => [gate1_path.to_s, manifest_path.to_s],
      "manifestSha256" => sha256(manifest_path),
      "manifestAssets" => manifest_assets,
      "generatedJsonDirectEdit" => false
    },
    "gate2" => {
      "status" => "pass",
      "pass" => true,
      "scope" => "real residential resolver-derived canonical payload baseline; template-specific payload is not accepted as contract evidence",
      "evidence" => resolver_evidence
    },
    "gate3" => {
      "status" => "fail",
      "pass" => false,
      "trueSourceRuntime" => {"status" => visual_runtime.fetch("status"), "rawDisplayHashExact" => visual_runtime.fetch("rawDisplayHashExact"), "fitsFalse" => visual_runtime.fetch("fitsFalse"), "evidence" => visual_runtime_path.to_s},
      "trueSourceVisual" => {"status" => visual.fetch("status"), "differenceRatios" => visual.fetch("differenceRatios"), "artifacts" => visual.fetch("artifacts"), "evidence" => visual_path.to_s},
      "canonicalFourCaseRecheck" => {"status" => "fail", "longMultilineFitsFalse" => long_fits_false, "evidence" => long_path.to_s},
      "unresolved" => [
        "true-source absolute difference is above 0.15% after fixed 144 DPI/sRGB alignment and denoising",
        "Life Information in the original uses per-line dot tracking (35/48/54/40), while the actual worker rebuilds fillers with one generic style",
        "the actual worker reuses source point-text shells for long point2/point3/room_type and does not self-fit them; broadening bounds would conceal overflow and was not done"
      ]
    },
    "gate4" => {"status" => "not_run", "pass" => false, "reason" => "blocked by Gate 3 failure; no residential import or E2E promotion step run"},
    "gate5" => {"status" => "not_run", "pass" => false, "userVisualReviewReady" => false, "userVisualApproval" => false, "devRegistered" => false, "devIsActive" => false, "prodAction" => false}
  },
  "baseHue" => {"candidate" => "#D1DACB", "method" => "dominant pale-green source swatch from 144 DPI/sRGB original raster; ±10° preview is saved with the true-source visual artifacts", "approval" => false},
  "safety" => {"originalAiWritten" => false, "generatedJsonDirectEdit" => false, "runtimeTemplateNameBranchAdded" => false, "devProdPushActivation" => false},
  "supersession" => {"path" => supersession_path.to_s, "sha256" => sha256(supersession_path)},
  "stop" => "FAIL_STOP: USER_VISUAL_REVIEW_READY must not be emitted. Illustrator will be released; no DEV/PROD/import/push/activation action is permitted."
}
report_path = qa.join("runtime-validation.json")
write_json(report_path, report)
puts JSON.pretty_generate({"status" => report.fetch("overallStatus"), "report" => report_path.to_s, "sha256" => sha256(report_path)})
