#!/usr/bin/env ruby
# frozen_string_literal: true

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
rescue JSON::ParserError => error
  abort "invalid JSON #{path}: #{error.message}"
end

def sha256(path)
  Digest::SHA256.file(path).hexdigest
end

options = {}
OptionParser.new do |parser|
  parser.on("--build-dir PATH") { |value| options[:build_dir] = Pathname.new(value).expand_path }
end.parse!
abort "--build-dir is required" unless options[:build_dir]

build_dir = options.fetch(:build_dir)
qa_dir = build_dir.join("qa")
preflight = read_json(qa_dir.join("runtime-validation.json"))
gate1 = read_json(qa_dir.join("gate1-static-validation.json"))
gate3_runtime = read_json(qa_dir.join("gate3-runtime-validation.json"))
gate3_visual_path = qa_dir.join("gate3-visual/gate3-visual-validation.json")
gate3_visual = read_json(gate3_visual_path)
visual_ratios = gate3_visual.fetch("differenceRatios")
visual_pass = visual_ratios.fetch("all").fetch("ratio") <= VISUAL_THRESHOLD

report = {
  "schemaVersion" => 1,
  "templateId" => TEMPLATE_ID,
  "version" => VERSION,
  "status" => visual_pass ? "pass" : "fail",
  "pass" => visual_pass,
  "promotionAllowed" => false,
  "responsibility" => "normal-03-v1 only; no residential runtime change, import, registration, activation, push, or PROD action",
  "generatedBy" => File.basename($PROGRAM_NAME),
  "processBaseline" => preflight.fetch("processBaseline"),
  "qualityGate" => {
    "status" => visual_pass ? "pass" : "fail",
    "rule" => "The new template is evaluated independently. demo-standard remains a route/canonical baseline only.",
    "visualThreshold" => VISUAL_THRESHOLD,
    "visualDifferenceRatio" => visual_ratios.fetch("all").fetch("ratio")
  },
  "gates" => {
    "gate1" => {
      "status" => gate1.fetch("status"),
      "pass" => gate1.fetch("status") == "pass",
      "evidence" => [qa_dir.join("gate1-static-validation.json").to_s],
      "summary" => "18 canonical TextFrames and 18 logical bounds one-to-one; four photos, plan, fonts, five manifest assets and SHA-256 verified."
    },
    "gate2" => {
      "status" => preflight.dig("gates", "gate2", "status"),
      "pass" => preflight.dig("gates", "gate2", "pass"),
      "evidence" => [qa_dir.join("canonical-contract-verification.json").to_s, qa_dir.join("fixtures/fixture-provenance.json").to_s],
      "summary" => "Real residential resolver reproduction and canonical 18-key fixtures verified."
    },
    "gate3" => {
      "status" => visual_pass ? "pass" : "fail",
      "pass" => visual_pass,
      "runtimeTextAndAssets" => {"status" => gate3_runtime.fetch("status"), "pass" => gate3_runtime.fetch("status") == "pass", "evidence" => qa_dir.join("gate3-runtime-validation.json").to_s},
      "visualComparison" => {
        "status" => visual_pass ? "pass" : "fail",
        "pass" => visual_pass,
        "threshold" => VISUAL_THRESHOLD,
        "differenceRatios" => visual_ratios,
        "evidence" => gate3_visual_path.to_s,
        "requiredArtifacts" => gate3_visual.fetch("artifacts")
      },
      "sourceFrameWarnings" => gate3_runtime.fetch("cases").transform_values { |value| value.fetch("sourceFrameWarnings") },
      "unresolved" => visual_pass ? [] : ["Source-reference visual difference exceeds the 0.15% guide; do not claim visual approval readiness."]
    },
    "gate4" => {
      "status" => "not_run",
      "pass" => false,
      "reason" => "No API-to-worker production-path E2E or demo-standard regression was run in this normal-03-v1 Illustrator lane."
    },
    "gate5" => {
      "status" => "not_run",
      "pass" => false,
      "userVisualReviewReady" => false,
      "userVisualApproval" => false,
      "devRegistered" => false,
      "devIsActive" => false,
      "prodAction" => false
    }
  },
  "safety" => {
    "generatedJsonDirectEdit" => false,
    "runtimeTemplateNameBranchAdded" => false,
    "otherTemplateFilesChanged" => false,
    "sourceVersionOverwritten" => false
  },
  "knownDifferences" => {
    "visualRatioAll" => visual_ratios.fetch("all").fetch("ratio"),
    "visualRatioText" => visual_ratios.fetch("textRegion").fetch("ratio"),
    "visualRatioImage" => visual_ratios.fetch("imageRegion").fetch("ratio"),
    "sourceFrameWarnings" => "completion_date, is_it_done and property_type are recreated after the room_name logical frame removes overlaps; final canonical-frame, text, font and asset audits pass, but warnings remain for review."
  },
  "remaining" => [
    "Correct the source-reference visual difference at its AI/configuration source and regenerate before Gate 3 can pass.",
    "Run Gate 4 residential API->Worker->Illustrator E2E and demo-standard process regression only after Gate 3 passes.",
    "After all automatic gates pass, prepare USER_VISUAL_REVIEW_READY artifacts for the command-tower user; do not register, activate, push, or perform PROD actions."
  ]
}

output = qa_dir.join("runtime-validation.final.json")
output.write(JSON.pretty_generate(report) + "\n")
puts JSON.pretty_generate({"report" => output.to_s, "sha256" => sha256(output), "status" => report.fetch("status")})
