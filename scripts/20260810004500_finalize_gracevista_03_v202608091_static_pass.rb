#!/usr/bin/env ruby
# frozen_string_literal: true

# gracevista-3 2026.08.09.1のlocal Gateと実データfixture結果をsource bundleへ固定する。

require "digest"
require "json"
require "pathname"

ROOT = Pathname(__dir__).parent
VERSION = "2026.08.09.1"
AI_SHA = "e2764aa6b586e351433b92b80538e8469b9c49bc89cf2d80c7498a12a9a6783e"
RUNTIME_COMMIT = "9f9f7fb8c70b0dad42f0f76d0e24f9006d6b91f7"
RUNTIME_JSX_SHA = "cdda47442f9076e38bb553db4513c5b2523a7db55526ac752e8112865cbaac02"
SOURCE_DIR = ROOT.join("templates/gracevista-3", VERSION)
WORK_DIR = ROOT.join("work/gracevista-3-#{VERSION}-candidate")
PREDECESSOR_WORK_DIR = ROOT.join(
  "work/gracevista-3-2026.08.08.1-candidate",
)

def sha256(path)
  Digest::SHA256.file(path).hexdigest
end

def read_json(path)
  JSON.parse(path.read.gsub("\u001f", "\\u001f"))
end

def write_json(path, payload)
  path.write("#{JSON.pretty_generate(payload)}\n")
end

abort("source AI SHA mismatch") unless
  sha256(SOURCE_DIR.join("base_templete.ai")) == AI_SHA
gate1 = read_json(WORK_DIR.join("evidence/gate1/gate1-illustrator-summary.json"))
gate2 = read_json(WORK_DIR.join("evidence/gate2/gate2-summary.json"))
gate3 = read_json(WORK_DIR.join("evidence/gate3/gate3-summary.json"))
predecessor_regression = read_json(
  WORK_DIR.join("evidence/predecessor-regression/summary.json"),
)
api_regression = read_json(
  PREDECESSOR_WORK_DIR.join("evidence/api-boundary-regression/summary.json"),
)
{
  "Gate1" => gate1,
  "Gate2" => gate2,
  "Gate3" => gate3,
  "predecessor regression" => predecessor_regression,
  "inherited API boundary regression" => api_regression,
}.each do |name, report|
  abort("#{name} is not pass") unless report.fetch("status") == "pass"
end
abort("Gate1 source SHA mismatch") unless
  gate1.fetch("sourceAiSha256Before") == AI_SHA &&
    gate1.fetch("sourceAiSha256After") == AI_SHA
abort("Gate3 source SHA mismatch") unless
  gate3.fetch("sourceAiSha256Before") == AI_SHA &&
    gate3.fetch("sourceAiSha256After") == AI_SHA
abort("Gate3 runtime SHA mismatch") unless
  gate3.fetch("runtimeJsxSha256") == RUNTIME_JSX_SHA
abort("Gate3 case count mismatch") unless
  gate3.fetch("processFreshCaseCount") == 15
abort("Gate3 unexpected counts") unless
  gate3.fetch("unexpectedCounts").values.sum.zero?
abort("Gate3 repeat mismatch") unless
  gate3.dig("repeat", "rasterAe").zero? &&
    gate3.dig("repeat", "residualCount").zero?
abort("predecessor visual mismatch") unless
  predecessor_regression.fetch("cases").sum { |entry|
    entry.fetch("outputAiRasterAe")
  }.zero? &&
    predecessor_regression.fetch("cases").sum { |entry|
      entry.fetch("outputPdfRasterAe")
    }.zero?

vm_point1 = read_json(
  WORK_DIR.join(
    "evidence/gate3/jobs/vm-point1/output/adjusted_text_bounds.json",
  ),
).fetch("items").fetch("point1")
abort("actual VM point1 text mismatch") unless
  vm_point1.fetch("finalText") == "7階部分眺望良好"
abort("actual VM point1 did not fit") unless
  vm_point1.fetch("fits") == true &&
    vm_point1.fetch("lineCount") == 1 &&
    vm_point1.fetch("fontSize").between?(6, 9)
abort("actual VM point1 overflow") unless
  vm_point1.dig("validation", "overflow").values.all?(&:zero?)

manifest_path = SOURCE_DIR.join("manifest.json")
manifest = read_json(manifest_path)
abort("manifest runtime commit mismatch") unless
  manifest.fetch("runtimeCommit") == RUNTIME_COMMIT
abort("manifest source commit must remain pending") unless
  manifest["sourceCommit"].nil?
manifest["runtimeJsxSha256"] = RUNTIME_JSX_SHA
manifest["validation"] = {
  "gate1LocalIllustrator" => "pass",
  "sameAiShaAcrossGate1ThroughGate3" => true,
  "gate2ActualAdapter" => "pass",
  "apiPytest" => gate2.dig("actualApiPytest", "summary"),
  "apiEquipmentSelectionValidation" => "pass",
  "gate2TextCases" => gate2.fetch("textCases").length,
  "gate2PhotoCases" => gate2.fetch("photoCases").length,
  "gate2PlanCases" => gate2.fetch("planCases").length,
  "gate2EquipmentCases" => gate2.fetch("equipmentCases").length,
  "gate3ProcessFreshCases" => gate3.fetch("processFreshCaseCount"),
  "gate3RepeatRasterAe" => gate3.dig("repeat", "rasterAe"),
  "actualVmPoint1Fixture" => "pass",
  "actualVmPoint1Text" => vm_point1.fetch("finalText"),
  "actualVmPoint1FontSize" => vm_point1.fetch("fontSize"),
  "actualVmPoint1Fits" => vm_point1.fetch("fits"),
  "actualVmPoint1OverflowTotal" =>
    vm_point1.dig("validation", "overflow").values.sum,
  "predecessorRegressionCases" => predecessor_regression.fetch("commonCaseCount"),
  "predecessorOutputAiRasterAeTotal" => 0,
  "predecessorOutputPdfRasterAeTotal" => 0,
  "apiBoundaryArtifactRegressionInheritedFrom" => "2026.08.08.1",
  "apiBoundaryArtifactRegressionCases" => api_regression.fetch("cases").length,
  "warningCount" => 0,
  "errorCount" => 0,
  "fallbackCount" => 0,
  "missingCount" => 0,
  "duplicateCount" => 0,
  "cleanupFailureCount" => 0,
  "overflowCount" => 0,
  "windowsVmIllustrator" => "pending",
  "normal03StrictRegression" => "pending_dev_gate",
  "gracevista01StrictRegression" => "pending_dev_gate",
  "demoStandardLegacyRegression" => "pending_dev_gate",
}
manifest["releaseState"] = "STATIC_PASS_VM_PENDING"
manifest["knownGateFailures"] = [
  "DEV Windows VM Gate and strict/legacy regression have not run for this release unit",
  "same-version user visual approval has not been requested",
  "sourceCommit remains pending until the first local source commit",
]
manifest["allowedNextStep"] =
  "commit the source bundle, stage it inactive in DEV, and run VM plus strict/legacy regression; do not activate, push, or update golden"

provenance_path = SOURCE_DIR.join("provenance.json")
provenance = read_json(provenance_path)
provenance["localValidation"] = {
  "status" => "STATIC_PASS",
  "gate1" => "pass",
  "gate2" => "pass",
  "gate3" => "pass",
  "actualVmPoint1Fixture" => "pass",
  "predecessorRegression" => "pass",
  "inheritedApiBoundaryArtifactRegression" => "pass",
  "sourceAiSha256Before" => AI_SHA,
  "sourceAiSha256After" => AI_SHA,
  "sourceChangedDuringDiagnostics" => false,
  "processFreshGate3Cases" => gate3.fetch("processFreshCaseCount"),
  "repeatRasterAe" => gate3.dig("repeat", "rasterAe"),
  "actualVmPoint1" => {
    "text" => vm_point1.fetch("finalText"),
    "fontSize" => vm_point1.fetch("fontSize"),
    "fits" => vm_point1.fetch("fits"),
    "lineCount" => vm_point1.fetch("lineCount"),
    "overflow" => vm_point1.dig("validation", "overflow"),
  },
  "predecessorRegressionCases" => predecessor_regression.fetch("commonCaseCount"),
  "predecessorAiRasterAeTotal" => 0,
  "predecessorPdfRasterAeTotal" => 0,
  "unexpectedCounts" => gate3.fetch("unexpectedCounts"),
}
provenance["releaseState"] = "STATIC_PASS_VM_PENDING"
write_json(provenance_path, provenance)

SOURCE_DIR.join("release-notes.md").write(<<~MARKDOWN)
  # gracevista-3 #{VERSION}

  状態: STATIC_PASS / VM PENDING / RELEASE BLOCKED

  - `2026.08.08.1`を上書きせず、DEV VMの正規データで判明した`point1`のfit不足を修正するsuccessorとして作成しました。
  - 対象文字列は「7階部分眺望良好」で、不正入力ではありません。
  - `point1.minSize`のみ9ptから6ptへ変更し、AI SHAは先行versionと同一の`#{AI_SHA}`です。
  - 実データfixtureは8.4pt・1行・`fits=true`・overflow 0でPASSしました。
  - Gate 1はsource SHA不変、Gate 2はAPI 125件を含めPASS、Gate 3は15 process-fresh casesとrepeat AE=0でPASSしました。
  - 先行versionとの共通14ケースは、許可したpolicy/証跡メタデータ差以外のJSON・ログが同一で、AI/PDFの300dpi AE合計0です。
  - 共通API、Worker、Illustrator runtime、他テンプレートは変更していません。
  - DEV Windows VM、normal-03 strict、gracevista-01 strict、demo-standard legacy回帰とユーザー目視承認は未実施です。
  - このversionのBlob、DB、activation、PROD、goldenは変更していません。
MARKDOWN

manifest["sidecarFiles"] = %w[
  canonical_render_contract.json
  image_layer_contract.json
  fixed_equipment_layer_contract.json
  equipment_slot_contract.json
  gate1.config.json
  provenance.json
  release-notes.md
  source_repair_contract.json
].to_h { |name| [name, sha256(SOURCE_DIR.join(name))] }
write_json(manifest_path, manifest)
puts JSON.pretty_generate(
  "status" => manifest.fetch("releaseState"),
  "sourceAiSha256" => sha256(SOURCE_DIR.join("base_templete.ai")),
  "runtimeCommit" => manifest.fetch("runtimeCommit"),
  "runtimeJsxSha256" => manifest.fetch("runtimeJsxSha256"),
  "actualVmPoint1FontSize" => manifest.dig(
    "validation",
    "actualVmPoint1FontSize",
  ),
)
