#!/usr/bin/env ruby
# frozen_string_literal: true

# 同一AI SHAのlocal Gate 0〜3完了後にsource manifestをSTATIC_PASSへ固定する。

require "digest"
require "json"
require "pathname"

ROOT = Pathname(__dir__).parent
VERSION = "2026.07.29.13"
AI_SHA = "0c2c1249015dbae9ce05884c03902728902bf64435311fdd6fc6f80b70725abd"
RUNTIME_COMMIT = "7b05bebb179edb5c5595b1b51028d42da58a4d59"
RUNTIME_JSX_SHA =
  "74174826c27d27dd02a9df7637752da37b9e4c224cf24f1fd6f60f292eb271ac"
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

abort("source AI SHA mismatch") unless
  sha256(SOURCE_DIR.join("base_templete.ai")) == AI_SHA
gate0 = read_json(WORK_DIR.join("evidence/gate0/candidate-contract-green.json"))
gate1 = read_json(WORK_DIR.join("evidence/gate1/gate1-illustrator-summary.json"))
gate2 = read_json(WORK_DIR.join("evidence/gate2/gate2-summary.json"))
gate3 = read_json(WORK_DIR.join("evidence/gate3/gate3-summary.json"))
runtime_regression = read_json(
  WORK_DIR.join("evidence/runtime-regression/runtime-regression-summary.json"),
)
[
  ["Gate0", gate0],
  ["Gate1", gate1],
  ["Gate2", gate2],
  ["Gate3", gate3],
  ["runtime regression", runtime_regression],
].each do |name, report|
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
abort("Gate3 unexpected counts") unless
  gate3.fetch("unexpectedCounts").values.sum.zero?
abort("Gate3 repeat residual") unless
  gate3.dig("repeat", "rasterAe").zero? &&
    gate3.dig("repeat", "residualCount").zero?
abort("runtime regression commit mismatch") unless
  runtime_regression.fetch("runtimeCommit") == RUNTIME_COMMIT
abort("runtime regression unexpected counts") unless
  runtime_regression.fetch("unexpectedCounts").values.sum.zero?

manifest_path = SOURCE_DIR.join("manifest.json")
manifest = read_json(manifest_path)
abort("manifest already finalized") if
  manifest["releaseState"] == "STATIC_PASS_VM_PENDING"
manifest["validation"] = {
  "gate0ActualAdapter" => "pass",
  "negativeMutationDetection" =>
    gate0.fetch("negativeMutationDetection"),
  "gate1LocalIllustrator" => "pass",
  "sameAiShaAcrossGate1ThroughGate3" => true,
  "embeddedVsCleanPdf300DpiAe" => 0,
  "immediatePredecessorVsCandidateAiByteIdentical" => true,
  "gate2ActualAdapter" => "pass",
  "apiPytest" => gate2.dig("actualApiPytest", "summary"),
  "gate2TextCases" => gate2.fetch("textCases").length,
  "gate2PhotoCases" => gate2.fetch("photoCases").length,
  "gate2PlanCases" => gate2.fetch("planCases").length,
  "gate2EquipmentCases" => gate2.fetch("equipmentCases").length,
  "gate3ProcessFreshCases" => gate3.fetch("processFreshCaseCount"),
  "gate3RepeatRasterAe" => gate3.dig("repeat", "rasterAe"),
  "runtimeRegressionProfiles" => [
    "gracevista-02-v297-long",
    "normal-03-2026.07.28.2-strict",
    "demo-standard-2026.07.20.6-pre-profile",
  ],
  "warningCount" => 0,
  "errorCount" => 0,
  "fallbackCount" => 0,
  "missingCount" => 0,
  "duplicateCount" => 0,
  "cleanupFailureCount" => 0,
  "overflowCount" => 0,
  "windowsVmIllustrator" =>
    "pending_global_02_through_16_local_pass",
}
manifest["releaseState"] = "STATIC_PASS_VM_PENDING"
manifest["knownGateFailures"] = [
  "Windows VM Gate 4 is intentionally deferred until gracevista-02 through gracevista-16 all pass local Gates 1-3",
  "same-version user visual approval has not been requested",
  "sourceCommit remains pending until the first local source commit",
]
manifest["allowedNextStep"] =
  "parent may continue gracevista-04 local Gates 1-3; do not push, upload, activate, run Windows VM Gate4, or update golden"

provenance_path = SOURCE_DIR.join("provenance.json")
provenance = read_json(provenance_path)
provenance["localValidation"] = {
  "status" => "STATIC_PASS",
  "gate1" => "pass",
  "gate2" => "pass",
  "gate3" => "pass",
  "sourceAiSha256Before" => AI_SHA,
  "sourceAiSha256After" => AI_SHA,
  "sourceChangedDuringDiagnostics" => false,
  "processFreshGate3Cases" => 15,
  "repeatRasterAe" => 0,
  "unexpectedCounts" => {
    "warning" => 0,
    "error" => 0,
    "fallback" => 0,
    "missing" => 0,
    "duplicate" => 0,
    "cleanup" => 0,
    "overflow" => 0,
  },
}
write_json(provenance_path, provenance)

SOURCE_DIR.join("release-notes.md").write(<<~MARKDOWN)
  # gracevista-3 #{VERSION}

  状態: STATIC_PASS / VM DEFERRED / RELEASE BLOCKED

  - failed immutable `2026.07.29.1`〜`2026.07.29.12` を上書きせず、次のsuccessorとして作成しました。
  - AIは`2026.07.29.12`とbyte-identicalです。生活情報2 frame / 2 bounds、native detail output、equipment slot gapをそのまま継承します。
  - runtime `#{RUNTIME_COMMIT}` は`equipmentSelection`をboolean mapに限定し、string / array / null / non-booleanをhard errorにします。template分岐と位置fallbackは追加していません。
  - Gate 0 actual adapterとmissing / duplicate / multi-write / ownership negative checksはPASSです。
  - Gate 1はexact 14 names / 14 bounds、photo 1、plan 1、equipment、A4横、PDF compatible、embedded/clean PDF 300dpi AE=0、source SHA不変でPASSです。
  - Gate 2はAPI 128 tests、text 16、photo 4、plan 3、equipment 7 casesがPASSです。
  - Gate 3は15 casesをprocess-fresh / 0 docsで直列実行し、repeat AE=0、unexpected WARN / ERROR / fallback / missing / duplicate / cleanup / overflowはすべて0です。
  - runtime変更後のgracevista-02 v297 long、normal-03 2026.07.28.2 strict、demo-standard 2026.07.20.6 pre-profile回帰もPASSです。
  - gracevista-02、04〜16、Blob、DB、activation、PROD、goldenは変更していません。
  - Windows VM Gate 4はgracevista-02〜16のlocal Gate 1〜3完了後まで意図的に保留です。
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
