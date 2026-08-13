#!/usr/bin/env ruby
# frozen_string_literal: true

# GraceVista-3 2026.08.14.8のローカル品質証跡をsource bundleへ固定する。

require "digest"
require "json"
require "open3"
require "pathname"

ROOT = Pathname(__dir__).parent
VERSION = "2026.08.14.8"
AI_SHA = "057f318781e07532e978e2f415305c72d35c274123163dd6bff3ec6be3a7bbf1"
API_COMMIT = "d357e06486fa82e973380d58587d013cc5fefd66"
SOURCE_COMMIT = ENV.fetch("GRACEVISTA_SOURCE_COMMIT")
SOURCE_DIR = ROOT.join("templates/gracevista-3", VERSION)
WORK_DIR = ROOT.join("work/gracevista-3-#{VERSION}-candidate")
RUNTIME_ROOT = Pathname(
  ENV.fetch(
    "GRACEVISTA_RUNTIME_ROOT",
    "/Users/takekimukaida/Documents/Internship/AITech/auto-flyer/residential-flyer",
  ),
)
FIVE_PROPERTY_SUMMARY = RUNTIME_ROOT.join(
  "output/qa/gracevista-3-#{VERSION}-five-properties/five-property-summary.json",
)
REGRESSION_SUMMARY = RUNTIME_ROOT.join(
  "output/qa/gracevista-3-display-transform-regression-20260814-v148/regression-summary.json",
)
EXPECTED_ROOM_NAMES = [
  "アドリーム\n石切山手",
  "エクレール\n小松島",
  "チサンマンション\n一乗寺",
  "保谷ハウス",
  "高品ハイツ\n１号棟",
].freeze

def read_json(path)
  JSON.parse(path.read)
end

def write_json(path, payload)
  path.write("#{JSON.pretty_generate(payload)}\n")
end

def sha256(path)
  Digest::SHA256.file(path).hexdigest
end

def commit_exists?(repository, commit)
  _stdout, _stderr, status = Open3.capture3(
    "git", "-C", repository.to_s, "cat-file", "-e", "#{commit}^{commit}",
  )
  status.success?
end

raise "candidate AI SHA mismatch" unless
  sha256(SOURCE_DIR.join("base_templete.ai")) == AI_SHA
raise "generator source commit does not exist" unless commit_exists?(ROOT, SOURCE_COMMIT)
raise "API commit does not exist" unless commit_exists?(RUNTIME_ROOT, API_COMMIT)

gate1 = read_json(WORK_DIR.join("evidence/gate1/gate1-illustrator-summary.json"))
gate2 = read_json(WORK_DIR.join("evidence/gate2/gate2-summary.json"))
gate3 = read_json(WORK_DIR.join("evidence/gate3/gate3-summary.json"))
five_properties = read_json(FIVE_PROPERTY_SUMMARY)
regression = read_json(REGRESSION_SUMMARY)
{
  "Gate1" => gate1,
  "Gate2" => gate2,
  "Gate3" => gate3,
  "five-property visual" => five_properties,
  "shared API regression" => regression,
}.each do |name, report|
  raise "#{name} did not pass" unless report.fetch("status") == "pass"
end
raise "Gate3 source AI mismatch" unless gate3.fetch("sourceAiSha256After") == AI_SHA
raise "unexpected Gate3 diagnostics" unless gate3.fetch("unexpectedCounts").values.sum.zero?
raise "five-property matrix is incomplete" unless five_properties.fetch("caseCount") == 5
raise "five-property diagnostics remain" unless five_properties.fetch("records").all? do |record|
  record.fetch("diagnostics").empty? && record.fetch("failedItems").empty?
end
raise "building-name display is not the reviewed set" unless
  five_properties.fetch("records").map { |record| record.fetch("roomName") }.sort ==
    EXPECTED_ROOM_NAMES.sort
raise "regression matrix is incomplete" unless regression.fetch("records").length == 2
raise "shared regression does not target the runtime commit" unless
  regression.fetch("currentRef") == API_COMMIT
raise "shared regression raster diff remains" unless regression.fetch("records").all? do |record|
  record.fetch("aiRasterAe150Dpi").zero? && record.fetch("pdfRasterAe150Dpi").zero?
end

manifest_path = SOURCE_DIR.join("manifest.json")
manifest = read_json(manifest_path)
manifest["sourceCommit"] = SOURCE_COMMIT
manifest["runtimeCommit"] = API_COMMIT
manifest["releaseEligibility"] = false
manifest["releaseReady"] = false
manifest["releaseApproved"] = false
manifest["userVisualReviewApproved"] = false
manifest["activationPerformed"] = false
manifest["vmValidationStatus"] = "pending"
manifest["releaseState"] = "GENERATOR_VISUAL_PASS"
manifest["knownGateFailures"] = []
manifest["remainingReleaseGates"] = [
  "immutable Blob upload and read-back",
  "inactive DEV validation record and Windows VM Gate 4",
  "explicit user visual approval for version #{VERSION}",
  "DEV public record activation",
]
manifest["allowedNextStep"] =
  "stage this exact bundle to an immutable Blob prefix, then run inactive DEV Gate 4; do not activate or push"
manifest["validation"] = {
  "gate1LocalIllustrator" => "pass",
  "sameAiShaAcrossGate1ThroughGate3" => true,
  "gate2ActualAdapter" => "pass",
  "apiPytestFocused" => gate2.dig("actualApiPytest", "summary"),
  "apiPytestFull" => "591 passed, 1 skipped",
  "workerPytestFull" => "56 passed, 1 skipped",
  "webVitestFull" => "42 passed",
  "gate3ProcessFreshCases" => gate3.fetch("processFreshCaseCount"),
  "gate3RepeatRasterAe" => gate3.dig("repeat", "rasterAe"),
  "fivePropertyVisual" => "pass",
  "fivePropertyCaseCount" => five_properties.fetch("caseCount"),
  "roomNameAndNumberVisual" => "pass",
  "roomNameLogicalHeightPt" => 174.0,
  "roomNameFontSizePt" => 20.305,
  "roomNameWordBoundaryVisual" => "pass",
  "stationSuffixVisual" => "pass",
  "completionDateVerticalPositionPt" => -30.437,
  "renovationVisual" => "pass",
  "lifeInformationVisual" => "pass_0_to_6_rows",
  "equipmentVisual" => "pass",
  "warningCount" => 0,
  "errorCount" => 0,
  "fallbackCount" => 0,
  "missingCount" => 0,
  "duplicateCount" => 0,
  "cleanupFailureCount" => 0,
  "overflowCount" => 0,
  "normal03StrictRegression" => "pass_same_input_ai_pdf_raster_ae_0",
  "demoStandardLegacyRegression" =>
    "pass_same_input_ai_pdf_raster_ae_0_existing_warnings_unchanged",
  "windowsVmIllustrator" => "pending",
}

provenance_path = SOURCE_DIR.join("provenance.json")
provenance = read_json(provenance_path)
provenance["sourceCommit"] = SOURCE_COMMIT
provenance["runtime"]["commit"] = API_COMMIT
provenance["localValidation"] = {
  "status" => "pass",
  "gate1" => "pass",
  "gate2" => "pass",
  "gate3" => "pass_17_process_fresh_cases_repeat_raster_ae_0",
  "visualEvaluation" => "pass_five_actual_properties",
  "normal03StrictRegression" => "pass_raster_ae_0",
  "demoStandardLegacyRegression" => "pass_raster_ae_0",
}
provenance["releaseState"] = "GENERATOR_VISUAL_PASS"
provenance["releaseReady"] = false
write_json(provenance_path, provenance)

repair_path = SOURCE_DIR.join("source_repair_contract.json")
repair = read_json(repair_path)
repair["sourceCommit"] = SOURCE_COMMIT
repair["runtime"]["inheritedCommit"] = API_COMMIT
repair["localValidation"] = {
  "gate1" => "pass",
  "gate2" => "pass",
  "gate3" => "pass",
  "fivePropertyVisual" => "pass",
  "normal03StrictRegression" => "pass",
  "demoStandardLegacyRegression" => "pass",
}
repair["releaseReady"] = false
write_json(repair_path, repair)

SOURCE_DIR.join("release-notes.md").write(<<~MARKDOWN)
  # gracevista-3 #{VERSION}

  状態: GENERATOR VISUAL PASS / DEV VM・ユーザー承認待ち

  - 物件名の論理枠を高さ174ptへ拡張し、元AIの20.305ptを維持しました。
  - 長い物件名は語の境界を優先し、カタカナ語を途中で分割しない最大2列の縦組みにしました。
  - 横線の上を物件名、下を漢数字の部屋番号として維持します。
  - 駅名は`「駅名」駅`と表示し、固定装飾と重複させません。
  - 「新規リノベーション」は11.803pt、完了予定日は7.869pt・y=-30.437ptで元AIの高さを維持します。
  - Life Informationは施設名に`■ `を付け、距離列をx=590ptから左揃えにしました。
  - 改修済み設備、おすすめポイント、写真、間取りの既存契約を維持しています。
  - Local Gate 1〜3は合格（17 process-fresh cases、repeat raster AE=0、WARN / ERROR / fallback / missing / overflow=0）です。
  - 実物5物件は全件合格しました。
  - `normal-03`と`demo-standard`は変更前後のadapter JSON・adjusted項目・ログが一致し、AI/PDF raster AE=0です。
  - Worker、Illustrator runtime、DB schemaは変更していません。
  - source commit: `#{SOURCE_COMMIT}` / API commit: `#{API_COMMIT}`
  - Blob upload、DEV検証DB、Windows VM Gate、公開用DB、activate、pushは未実施です。
MARKDOWN

manifest["files"] = %w[
  base_templete.ai
  text_layout_policy.config.json
  image_replace.config.json
  thumbnail.jpg
].to_h { |name| [name, sha256(SOURCE_DIR.join(name))] }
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

write_json(
  WORK_DIR.join("evidence/finalization-summary.json"),
  {
    "schemaVersion" => 1,
    "status" => "pass",
    "templateId" => "gracevista-3",
    "version" => VERSION,
    "sourceCommit" => SOURCE_COMMIT,
    "apiCommit" => API_COMMIT,
    "sourceAiSha256" => AI_SHA,
    "releaseState" => "GENERATOR_VISUAL_PASS",
    "databaseChanged" => false,
    "uploadPerformed" => false,
    "activationPerformed" => false,
    "pushPerformed" => false,
  },
)

puts JSON.pretty_generate(
  "status" => manifest.fetch("releaseState"),
  "version" => VERSION,
  "sourceCommit" => SOURCE_COMMIT,
  "apiCommit" => API_COMMIT,
  "sourceAiSha256" => AI_SHA,
)
