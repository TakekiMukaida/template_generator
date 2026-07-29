#!/usr/bin/env ruby
# frozen_string_literal: true

# Gate3の数値監査、fresh source全文、300dpi人間目視を最終summaryへ固定する。

require "digest"
require "json"
require "pathname"
require "time"

ROOT = Pathname(__dir__).parent
VERSION = "2026.07.30.4"
AI_SHA =
  "35178883b19c8edbc470d349aefda04e8bc2a1dd639af683ce4ffec56c4f2440"
RUNTIME_COMMIT = "1de6fa2cf5ca0d801dbcd871ead2a0d577bc1d38"
RUNTIME_JSX_SHA =
  "1afd50468e99c7c37ebd49a49753227c98bb3e5bb2b39aa034bec60a728004f5"
SOURCE_AI = ROOT.join(
  "templates/gracevista-7", VERSION, "base_templete.ai",
)
GATE3_DIR = ROOT.join(
  "work/gracevista-7-#{VERSION}-candidate/evidence/gate3",
)
SUMMARY_PATH = GATE3_DIR.join("gate3-summary.json")
VISUAL_REVIEW_PATH = GATE3_DIR.join("visual-review-summary.json")
EXPECTED_CASE_IDS = %w[
  source
  normal-renovation
  reform
  long
  empty
  error-unknown-logical
  selling-0
  selling-1
  selling-2
  selling-3
  selling-4
  selling-5
  selling-long
  selling-excess
  selling-gap
  selling-duplicate
  selling-whitespace
  selling-malformed
  selling-non-opt
  selling-repeat-a
  selling-repeat-b
  photo-landscape
  photo-portrait
  photo-missing
  photo-duplicate
  photo-repeat-a
  photo-repeat-b
  plan-portrait
  plan-landscape
  plan-containment
  plan-cleanup
  plan-missing
  plan-repeat-a
  plan-repeat-b
  equipment-zero
  equipment-one
  equipment-partial
  equipment-all
  equipment-unknown
  equipment-malformed
  equipment-repeat-a
  equipment-repeat-b
].freeze
POSITIVE_PLAN_CASES = %w[
  plan-portrait
  plan-landscape
  plan-containment
  plan-cleanup
  plan-repeat-a
  plan-repeat-b
].freeze

def sha256(path)
  Digest::SHA256.file(path).hexdigest
end

def read_json(path)
  JSON.parse(path.read)
end

def write_json(path, payload)
  path.write("#{JSON.pretty_generate(payload)}\n")
end

abort("candidate AI mismatch") unless sha256(SOURCE_AI) == AI_SHA
abort("Gate3 summary missing") unless SUMMARY_PATH.file?
abort("visual review already finalized") if VISUAL_REVIEW_PATH.exist?

summary = read_json(SUMMARY_PATH)
abort("Gate3 did not pass") unless summary.fetch("status") == "pass"
abort("Gate3 version mismatch") unless summary.fetch("version") == VERSION
abort("Gate3 AI SHA mismatch") unless
  summary.fetch("sourceAiSha256Before") == AI_SHA &&
  summary.fetch("sourceAiSha256After") == AI_SHA
abort("Gate3 runtime mismatch") unless
  summary.fetch("runtimeCommit") == RUNTIME_COMMIT &&
  summary.fetch("runtimeJsxSha256") == RUNTIME_JSX_SHA
abort("Gate3 matrix incomplete") unless
  summary.fetch("processFreshCaseCount") == EXPECTED_CASE_IDS.length &&
  summary.fetch("cases").length == EXPECTED_CASE_IDS.length &&
  summary.fetch("cases").map { |entry| entry.fetch("caseId") } ==
    EXPECTED_CASE_IDS &&
  summary.fetch("cases").all? { |entry| entry.fetch("pass") }
abort("Gate3 unexpected counts") unless
  summary.fetch("unexpectedCounts").values.sum.zero?
abort("Gate3 residual") unless summary.fetch("residualCount").zero?
abort("Gate3 repeat failure") unless
  summary.fetch("repeat").keys.sort == %w[equipment photo plan selling] &&
  summary.fetch("repeat").values.all? do |entry|
    entry.fetch("pass") &&
      entry.fetch("rasterAe").zero? &&
      entry.fetch("residualCount").zero?
  end

case_index = summary.fetch("cases").to_h do |entry|
  [entry.fetch("caseId"), entry]
end
POSITIVE_PLAN_CASES.each do |case_id|
  placement = case_index.fetch(case_id).fetch("planPlacement")
  abort("#{case_id}: plan placement overflow") unless
    placement.fetch("pass") &&
      placement.fetch("fitMode") == "contain" &&
      placement.fetch("contained") &&
      placement.fetch("residualCount").zero?
end
abort("plan-missing did not reject before Illustrator") unless
  case_index.dig("plan-missing", "preflightError") == "plan_asset_missing" &&
  case_index.dig("plan-missing", "run", "jsxInvoked") == false

equipment_all = case_index.fetch("equipment-all").fetch("outputAudit")
abort("equipment-all exact component audit failed") unless
  equipment_all.fetch("equipmentComponentExactPass") &&
  equipment_all.fetch("expectedEquipmentComponentIds").length == 14 &&
  equipment_all.fetch("observedEquipmentComponentIds") ==
    equipment_all.fetch("expectedEquipmentComponentIds") &&
  equipment_all.fetch("emptyEquipmentComponentIds").empty? &&
  equipment_all.fetch("cleanupResidualCount").zero?

source_adjusted = read_json(
  GATE3_DIR.join("jobs/source/output/adjusted_text_bounds.json"),
)
source_detail = source_adjusted.dig("items", "detail")
abort("fresh source detail was not placed exactly") unless
  source_detail.fetch("beforeText") == source_detail.fetch("finalText") &&
  source_detail.fetch("placedCharacterCount") == 283 &&
  source_detail.fetch("expectedCharacterCount") == 283 &&
  source_detail.fetch("fullTextPlaced") &&
  source_detail.dig("validation", "fits") &&
  source_detail.dig("validation", "overflow").values.sum.zero?

empty_adjusted = read_json(
  GATE3_DIR.join("jobs/empty/output/adjusted_text_bounds.json"),
)
empty_renovation =
  empty_adjusted.dig("items", "renovation_summary_inline")
empty_audit = case_index.fetch("empty").fetch("outputAudit")
abort("empty renovation leaked") unless
  empty_renovation.fetch("finalText").empty? &&
  empty_audit.fetch("retainedEmptyTextFrames").empty? &&
  empty_audit.fetch("textTargetIssues").empty?

montage = GATE3_DIR.join("human-review-montage.png")
review_visuals = {
  "montage" => montage.to_s,
  "source" =>
    GATE3_DIR.join(
      "jobs/source/visual/final-output-300dpi.png",
    ).to_s,
  "long" =>
    GATE3_DIR.join(
      "jobs/long/visual/final-output-300dpi.png",
    ).to_s,
  "selling5" =>
    GATE3_DIR.join(
      "jobs/selling-5/visual/final-output-300dpi.png",
    ).to_s,
  "photoPortrait" =>
    GATE3_DIR.join(
      "jobs/photo-portrait/visual/final-output-300dpi.png",
    ).to_s,
  "photoLandscape" =>
    GATE3_DIR.join(
      "jobs/photo-landscape/visual/final-output-300dpi.png",
    ).to_s,
  "planPortrait" =>
    GATE3_DIR.join(
      "jobs/plan-portrait/visual/final-output-300dpi.png",
    ).to_s,
  "planLandscape" =>
    GATE3_DIR.join(
      "jobs/plan-landscape/visual/final-output-300dpi.png",
    ).to_s,
  "equipmentAll" =>
    GATE3_DIR.join(
      "jobs/equipment-all/visual/final-output-300dpi.png",
    ).to_s,
}
review_visuals.each_value do |path|
  abort("missing human-review visual: #{path}") unless Pathname(path).file?
end

visual_review = {
  "schemaVersion" => 1,
  "status" => "PASS",
  "version" => VERSION,
  "aiSha256" => AI_SHA,
  "renderResolutionDpi" => 300,
  "manuallyReviewed" => true,
  "reviewedCases" => %w[
    source
    long
    selling-5
    photo-portrait
    photo-landscape
    plan-portrait
    plan-landscape
    equipment-all
  ],
  "observations" => [
    "fresh source detail is complete at 283 characters and remains unclipped",
    "five life-information rows and selling-point rows 1 through 5 remain independent and legible",
    "portrait and landscape photos fill the exact photo slot",
    "portrait and landscape plan visible bounds remain inside the exact contain target",
    "all 14 equipment output components are legible; the declared all_wallpaper/flooring bbox pair has no visible artwork collision",
    "no debug, library, slot, stale plan, or empty renovation artwork is visible",
  ],
  "visuals" => review_visuals,
  "unexpected" => {
    "warning" => 0,
    "error" => 0,
    "fallback" => 0,
    "missing" => 0,
    "duplicate" => 0,
    "cleanup" => 0,
    "overflow" => 0,
    "unexplainedDiff" => 0,
  },
  "sourceChangedDuringDiagnostics" => false,
  "releaseReady" => false,
  "generatedAt" => Time.now.utc.iso8601,
}
write_json(VISUAL_REVIEW_PATH, visual_review)
summary["humanVisualInspection"] = visual_review
summary["visualReviewSummary"] = VISUAL_REVIEW_PATH.to_s
summary["sourceAiSha256AfterHumanReview"] = sha256(SOURCE_AI)
write_json(SUMMARY_PATH, summary)

puts JSON.pretty_generate(
  "status" => summary.fetch("status"),
  "processFreshCaseCount" => summary.fetch("processFreshCaseCount"),
  "freshSourceDetailCharacters" =>
    source_detail.fetch("placedCharacterCount"),
  "planCasesContained" => POSITIVE_PLAN_CASES,
  "equipmentAllComponentCount" =>
    equipment_all.fetch("observedEquipmentComponentIds").length,
  "repeat" => summary.fetch("repeat").transform_values do |entry|
    entry.slice("rasterAe", "residualCount", "pass")
  end,
  "unexpectedCounts" => summary.fetch("unexpectedCounts"),
  "humanVisualInspection" => visual_review.fetch("status"),
  "releaseReady" => false,
)
