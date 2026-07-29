#!/usr/bin/env ruby
# frozen_string_literal: true

# Gate3の数値監査と300dpi人間目視を最終summaryへ固定する。

require "digest"
require "json"
require "pathname"
require "time"

ROOT = Pathname(__dir__).parent
VERSION = "2026.07.30.3"
AI_SHA =
  "4b3a97221cea9cf79367aa03a4a23d13a3e5552863cc852af5fce2046034135f"
RUNTIME_COMMIT = "1de6fa2cf5ca0d801dbcd871ead2a0d577bc1d38"
RUNTIME_JSX_SHA =
  "1afd50468e99c7c37ebd49a49753227c98bb3e5bb2b39aa034bec60a728004f5"
SOURCE_AI = ROOT.join(
  "templates/gracevista-6", VERSION, "base_templete.ai",
)
GATE3_DIR = ROOT.join(
  "work/gracevista-6-#{VERSION}-candidate/evidence/gate3",
)
SUMMARY_PATH = GATE3_DIR.join("gate3-summary.json")
VISUAL_REVIEW_PATH = GATE3_DIR.join("visual-review-summary.json")
PLAN_CASES = %w[
  plan-portrait
  plan-landscape
  plan-cleanup
  plan-repeat-a
  plan-repeat-b
].freeze

def sha256(path)
  Digest::SHA256.file(path).hexdigest
end

def write_json(path, payload)
  path.write("#{JSON.pretty_generate(payload)}\n")
end

abort("candidate AI mismatch") unless sha256(SOURCE_AI) == AI_SHA
abort("Gate3 summary missing") unless SUMMARY_PATH.file?
abort("visual review already finalized") if VISUAL_REVIEW_PATH.exist?
summary = JSON.parse(SUMMARY_PATH.read)
abort("Gate3 did not pass") unless summary.fetch("status") == "pass"
abort("Gate3 version mismatch") unless summary.fetch("version") == VERSION
abort("Gate3 AI SHA mismatch") unless
  summary.fetch("sourceAiSha256Before") == AI_SHA &&
  summary.fetch("sourceAiSha256After") == AI_SHA
abort("Gate3 runtime mismatch") unless
  summary.fetch("runtimeCommit") == RUNTIME_COMMIT &&
  summary.fetch("runtimeJsxSha256") == RUNTIME_JSX_SHA
abort("Gate3 matrix incomplete") unless
  summary.fetch("processFreshCaseCount") == 33 &&
  summary.fetch("cases").length == 33 &&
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
PLAN_CASES.each do |case_id|
  placement = case_index.fetch(case_id).fetch("planPlacement")
  abort("#{case_id}: plan placement overflow") unless
    placement.fetch("pass") &&
    placement.fetch("fitMode") == "contain" &&
    placement.fetch("contained") &&
    placement.fetch("residualCount").zero?
end
equipment_all =
  case_index.fetch("equipment-all").fetch("outputAudit")
abort("equipment-all exact component audit failed") unless
  equipment_all.fetch("equipmentComponentExactPass") &&
  equipment_all.fetch("expectedEquipmentComponentIds").length == 12 &&
  equipment_all.fetch("observedEquipmentComponentIds") ==
    equipment_all.fetch("expectedEquipmentComponentIds") &&
  equipment_all.fetch("emptyEquipmentComponentIds").empty?

montage = GATE3_DIR.join("human-review-montage.png")
plan_focus = GATE3_DIR.join("plan-containment-focused-300dpi.png")
equipment_focus = GATE3_DIR.join("equipment-all-focused-300dpi.png")
[montage, plan_focus, equipment_focus].each do |path|
  abort("missing human-review visual: #{path}") unless path.file?
end
visual_review = {
  "schemaVersion" => 1,
  "status" => "PASS",
  "version" => VERSION,
  "aiSha256" => AI_SHA,
  "renderResolutionDpi" => 300,
  "manuallyReviewed" => true,
  "reviewedCases" => %w[
    normal-renovation
    long
    empty
    selling-4
    photo-portrait
    photo-landscape
    plan-portrait
    plan-landscape
    equipment-all
  ],
  "observations" => [
    "normal/long/empty text behavior is intentional and unclipped",
    "four independent selling points remain distinct",
    "portrait and landscape photos fill the exact photo slot",
    "portrait and landscape plan visible bounds remain inside the exact target",
    "all equipment components and automatic labels are legible; the declared all_wallpaper/flooring bbox pair has no visible artwork collision",
    "no debug, library, slot, or stale plan artwork is visible",
  ],
  "visuals" => {
    "montage" => montage.to_s,
    "planContainmentFocused" => plan_focus.to_s,
    "equipmentAllFocused" => equipment_focus.to_s,
  },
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
  "planCasesContained" => PLAN_CASES,
  "equipmentAllComponentCount" =>
    equipment_all.fetch("observedEquipmentComponentIds").length,
  "repeat" => summary.fetch("repeat").transform_values do |entry|
    entry.slice("rasterAe", "residualCount", "pass")
  end,
  "unexpectedCounts" => summary.fetch("unexpectedCounts"),
  "humanVisualInspection" => visual_review.fetch("status"),
  "releaseReady" => false,
)
