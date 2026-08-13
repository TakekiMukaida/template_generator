#!/usr/bin/env ruby
# frozen_string_literal: true

# GraceVista-3 2026.08.14.11のローカル品質証跡をsource bundleへ固定する。

require "digest"
require "json"
require "open3"
require "pathname"

ROOT = Pathname(__dir__).parent
VERSION = "2026.08.14.11"
AI_SHA = "f52434c566e618ca7eda9634b06efe8cff14658b084622fb07845ccb6e88a1b2"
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
FIVE_PROPERTY_ROOT = RUNTIME_ROOT.join(
  "output/qa/gracevista-3-#{VERSION}-five-properties",
)
EXPECTED_ROOM_NAMES = [
  "アドリーム石切山手",
  "エクレール小松島",
  "チサンマンション一乗寺",
  "保谷ハウス",
  "高品ハイツ１号棟",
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

def selling_point_sizes(five_property_root, records)
  records.to_h do |record|
    property = record.fetch("property")
    log_path = five_property_root.join(
      "cases", property, "output", "inject_content_to_final_output.log",
    )
    match = log_path.read.tr("\r", "\n").match(
      /^\[OK\] injected point1 size=([0-9.]+) lines=1 .* result=pass /,
    )
    raise "selling-point size evidence is missing: #{property}" unless match

    [property, Float(match[1])]
  end
end

raise "candidate AI SHA mismatch" unless
  sha256(SOURCE_DIR.join("base_templete.ai")) == AI_SHA
raise "generator source commit does not exist" unless commit_exists?(ROOT, SOURCE_COMMIT)
raise "API commit does not exist" unless commit_exists?(RUNTIME_ROOT, API_COMMIT)

gate1 = read_json(WORK_DIR.join("evidence/gate1/gate1-illustrator-summary.json"))
gate2 = read_json(WORK_DIR.join("evidence/gate2/gate2-summary.json"))
gate3 = read_json(WORK_DIR.join("evidence/gate3/gate3-summary.json"))
five_properties = read_json(FIVE_PROPERTY_ROOT.join("five-property-summary.json"))
{
  "Gate1" => gate1,
  "Gate2" => gate2,
  "Gate3" => gate3,
  "five-property visual" => five_properties,
}.each do |name, report|
  raise "#{name} did not pass" unless report.fetch("status") == "pass"
end
raise "Gate1 source AI mismatch" unless
  gate1.fetch("sourceAiSha256Before") == AI_SHA &&
  gate1.fetch("sourceAiSha256After") == AI_SHA
raise "Gate3 source AI mismatch" unless gate3.fetch("sourceAiSha256After") == AI_SHA
raise "Gate3 matrix is incomplete" unless gate3.fetch("processFreshCaseCount") == 19
raise "unexpected Gate3 diagnostics" unless gate3.fetch("unexpectedCounts").values.sum.zero?
raise "five-property matrix is incomplete" unless five_properties.fetch("caseCount") == 5
records = five_properties.fetch("records")
raise "five-property diagnostics remain" unless records.all? do |record|
  record.fetch("diagnostics").empty? && record.fetch("failedItems").empty?
end
raise "building names are not one unbroken column" unless
  records.map { |record| record.fetch("roomName") }.sort == EXPECTED_ROOM_NAMES.sort &&
  records.none? { |record| record.fetch("roomName").match?(/[\r\n]/) }
raise "room numbers are not kanji" unless records.all? do |record|
  record.fetch("roomNumber").match?(/\A[○一二三四五六七八九]+号室\z/)
end
point_sizes = selling_point_sizes(FIVE_PROPERTY_ROOT, records)
raise "selling-point font became too small" unless point_sizes.values.min >= 11.1
normal_log = WORK_DIR.join(
  "evidence/gate3/jobs/normal-renovation/output/inject_content_to_final_output.log",
).read.tr("\r", "\n")
raise "other equipment label was not inserted" unless
  normal_log.include?("group=other component=other_label slot=other.label")
raise "other equipment item was not inserted" unless
  normal_log.include?("group=other component=house_cleaning slot=other.item.01")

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
  "explicit user visual approval for version #{VERSION}",
  "immutable Blob upload and read-back",
  "inactive DEV validation record and Windows VM Gate 4",
  "DEV public record activation",
]
manifest["allowedNextStep"] =
  "obtain user visual approval, then upload this exact bundle and run inactive DEV Gate 4; do not activate or push"
manifest["validation"] = {
  "gate1LocalIllustrator" => "pass",
  "sameAiShaAcrossGate1ThroughGate3" => true,
  "gate1TextTargetCount" => 14,
  "gate2ActualAdapter" => "pass",
  "apiPytestFocused" => gate2.dig("actualApiPytest", "summary"),
  "gate3ProcessFreshCases" => gate3.fetch("processFreshCaseCount"),
  "gate3RepeatRasterAe" => gate3.dig("repeat", "rasterAe"),
  "fivePropertyVisual" => "pass",
  "fivePropertyCaseCount" => five_properties.fetch("caseCount"),
  "roomNameAndNumberVisual" => "pass_single_column_kanji_room_number",
  "roomNameLogicalHeightPt" => 236.0,
  "roomNameFontSizePt" => 20.305,
  "completionLogicalTopPt" => -26.812,
  "completionRuntimeTopPt" => -27.187,
  "sellingPointsVisual" => "pass_single_line",
  "sellingPointsFontSizePtByProperty" => point_sizes,
  "equipmentOtherVisual" => "pass_full_height_like_new_replace",
  "lifeInformationVisual" => "pass_0_to_6_rows",
  "warningCount" => 0,
  "errorCount" => 0,
  "fallbackCount" => 0,
  "missingCount" => 0,
  "duplicateCount" => 0,
  "cleanupFailureCount" => 0,
  "overflowCount" => 0,
  "normal03StrictRegression" => "not_required_template_only",
  "demoStandardLegacyRegression" => "not_required_template_only",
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
  "gate3" => "pass_19_process_fresh_cases_repeat_raster_ae_0",
  "visualEvaluation" => "pass_five_actual_properties",
  "normal03StrictRegression" => "not_required_template_only",
  "demoStandardLegacyRegression" => "not_required_template_only",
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
  "normal03StrictRegression" => "not_required_template_only",
  "demoStandardLegacyRegression" => "not_required_template_only",
}
repair["releaseReady"] = false
write_json(repair_path, repair)

SOURCE_DIR.join("release-notes.md").write(<<~MARKDOWN)
  # gracevista-3 #{VERSION}

  状態: GENERATOR VISUAL PASS / ユーザー承認・DEV VM待ち

  - 物件名は高さ236ptの縦1列とし、元AIの20.305ptを維持しました。
  - 横線の上を物件名、下を漢数字の部屋番号として維持します。
  - 完了予定日は長文対応を保ったまま、元AIの高さへ3.25pt上げました。
  - おすすめポイント3項目は元AIと同じ横一続きの1行へ結合し、11.265ptを基準にしました。
  - 実物5物件では4件が11.265pt、最長の高品ハイツが11.1ptです。
  - 設備「その他」は「新規貼替」と同じ全高のラベル帯・中央配置にしました。
  - Local Gate 1〜3は合格（19 process-fresh cases、WARN / ERROR / fallback / overflow=0）です。
  - 実物5物件は全件合格しました。
  - 共通API、Worker、Illustrator runtime、DB schema、demo-standard資産は変更していません。
  - Blob upload、DEV検証DB、Windows VM Gate、activate、pushは未実施です。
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
  "minimumSellingPointFontSizePt" => point_sizes.values.min,
)
