#!/usr/bin/env ruby
# frozen_string_literal: true

# gracevista-3 2026.08.08.1のlocal Gate完了結果をsource bundleへ固定する。

require "digest"
require "json"
require "pathname"

ROOT = Pathname(__dir__).parent
VERSION = "2026.08.08.1"
AI_SHA = "e2764aa6b586e351433b92b80538e8469b9c49bc89cf2d80c7498a12a9a6783e"
RUNTIME_COMMIT = "9f9f7fb8c70b0dad42f0f76d0e24f9006d6b91f7"
RUNTIME_JSX_SHA = "cdda47442f9076e38bb553db4513c5b2523a7db55526ac752e8112865cbaac02"
SOURCE_DIR = ROOT.join("templates/gracevista-3", VERSION)
WORK_DIR = ROOT.join("work/gracevista-3-#{VERSION}-candidate")

def sha256(path)
  Digest::SHA256.file(path).hexdigest
end

def read_json(path)
  JSON.parse(path.read)
end

def write_json(path, payload)
  path.write("#{JSON.pretty_generate(payload)}\n")
end

abort("source AI SHA mismatch") unless sha256(SOURCE_DIR.join("base_templete.ai")) == AI_SHA
gate1 = read_json(WORK_DIR.join("evidence/gate1/gate1-illustrator-summary.json"))
gate2 = read_json(WORK_DIR.join("evidence/gate2/gate2-summary.json"))
gate3 = read_json(WORK_DIR.join("evidence/gate3/gate3-summary.json"))
api_regression = read_json(WORK_DIR.join("evidence/api-boundary-regression/summary.json"))
{
  "Gate1" => gate1,
  "Gate2" => gate2,
  "Gate3" => gate3,
  "API boundary artifact regression" => api_regression,
}.each do |name, report|
  abort("#{name} is not pass") unless report.fetch("status") == "pass"
end
abort("Gate1 source SHA mismatch") unless
  gate1.fetch("sourceAiSha256Before") == AI_SHA &&
    gate1.fetch("sourceAiSha256After") == AI_SHA
abort("Gate3 source SHA mismatch") unless
  gate3.fetch("sourceAiSha256Before") == AI_SHA &&
    gate3.fetch("sourceAiSha256After") == AI_SHA
abort("Gate3 runtime SHA mismatch") unless gate3.fetch("runtimeJsxSha256") == RUNTIME_JSX_SHA
abort("Gate3 unexpected counts") unless gate3.fetch("unexpectedCounts").values.sum.zero?
abort("Gate3 repeat mismatch") unless
  gate3.dig("repeat", "rasterAe").zero? && gate3.dig("repeat", "residualCount").zero?
abort("API regression commit mismatch") unless
  api_regression.fetch("afterRuntimeCommit") == RUNTIME_COMMIT
abort("API regression visual mismatch") unless
  api_regression.fetch("cases").sum { |entry| entry.fetch("outputAiRasterAe") }.zero? &&
    api_regression.fetch("cases").sum { |entry| entry.fetch("outputPdfRasterAe") }.zero?

manifest_path = SOURCE_DIR.join("manifest.json")
manifest = read_json(manifest_path)
abort("manifest runtime commit mismatch") unless manifest.fetch("runtimeCommit") == RUNTIME_COMMIT
abort("manifest source commit must remain pending") unless manifest["sourceCommit"].nil?
manifest["runtimeJsxSha256"] = RUNTIME_JSX_SHA
manifest["validation"] = {
  "gate1LocalIllustrator" => "pass",
  "sameAiShaAcrossGate1ThroughGate3" => true,
  "embeddedVsCleanPdf300DpiAe" => 0,
  "gate2ActualAdapter" => "pass",
  "apiPytest" => gate2.dig("actualApiPytest", "summary"),
  "apiEquipmentSelectionValidation" => "pass",
  "gate2TextCases" => gate2.fetch("textCases").length,
  "gate2PhotoCases" => gate2.fetch("photoCases").length,
  "gate2PlanCases" => gate2.fetch("planCases").length,
  "gate2EquipmentCases" => gate2.fetch("equipmentCases").length,
  "gate3ProcessFreshCases" => gate3.fetch("processFreshCaseCount"),
  "gate3RepeatRasterAe" => gate3.dig("repeat", "rasterAe"),
  "apiBoundaryArtifactRegressionCases" => api_regression.fetch("cases").length,
  "apiBoundaryOutputAiRasterAeTotal" => 0,
  "apiBoundaryOutputPdfRasterAeTotal" => 0,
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
  "apiBoundaryArtifactRegression" => "pass",
  "sourceAiSha256Before" => AI_SHA,
  "sourceAiSha256After" => AI_SHA,
  "sourceChangedDuringDiagnostics" => false,
  "processFreshGate3Cases" => gate3.fetch("processFreshCaseCount"),
  "repeatRasterAe" => gate3.dig("repeat", "rasterAe"),
  "apiBoundaryArtifactRegressionCases" => api_regression.fetch("cases").length,
  "unexpectedCounts" => gate3.fetch("unexpectedCounts"),
}
provenance["releaseState"] = "STATIC_PASS_VM_PENDING"
write_json(provenance_path, provenance)

SOURCE_DIR.join("release-notes.md").write(<<~MARKDOWN)
  # gracevista-3 #{VERSION}

  状態: STATIC_PASS / VM PENDING / RELEASE BLOCKED

  - `2026.07.29.13`を上書きせず、設備10件対応のsuccessorとして作成しました。
  - current DEV equipment masterの`pipe_update`をtemplate-local libraryへ埋め込みました。
  - 新規交換7件では70%の既存generic compact variantとexact 7-slot layoutを使います。
  - 共通APIは設備選択をstrict boolean mapとして検証し、不正なDB値もジョブ生成前に拒否します。
  - WorkerとIllustrator runtimeは変更していません。runtime JSX SHAは`#{RUNTIME_JSX_SHA}`です。
  - Gate 1はsource SHA不変、Gate 2はAPI 125件を含めPASS、Gate 3は14 process-fresh casesとrepeat AE=0でPASSしました。
  - API変更前後11成功ケースは入力JSON byte同一、時刻除外後の出力JSON・ログ同一、AI/PDF各300dpi AE合計0です。
  - DEV Windows VM、normal-03 strict、gracevista-01 strict、demo-standard legacy回帰とユーザー目視承認は未実施です。
  - Blob、DB、activation、PROD、golden、既存テンプレートは変更していません。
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
)
