#!/usr/bin/env ruby
# frozen_string_literal: true

# gracevista-3 2026.08.13.2のlocal Gateと視覚評価をsource bundleへ固定する。

require "digest"
require "json"
require "pathname"

ROOT = Pathname(__dir__).parent
VERSION = "2026.08.13.2"
AI_SHA = "37d2662f1416c9ac461a56b608bfebe1e4af08c36d16fd9a5541cd7cf91f4f12"
RUNTIME_COMMIT = "9f9f7fb8c70b0dad42f0f76d0e24f9006d6b91f7"
RUNTIME_JSX_SHA =
  "cdda47442f9076e38bb553db4513c5b2523a7db55526ac752e8112865cbaac02"
SOURCE_DIR = ROOT.join("templates", "gracevista-3", VERSION)
WORK_DIR = ROOT.join("work", "gracevista-3-#{VERSION}-candidate")
NORMAL_OUTPUT = WORK_DIR.join(
  "evidence",
  "gate3",
  "jobs",
  "normal-renovation",
  "output",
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

def output_item(payload, name)
  payload.fetch("items").fetch(name)
end

def overflow_total(item)
  item.dig("validation", "overflow").values.sum
end

source_ai = SOURCE_DIR.join("base_templete.ai")
abort("source AI SHA mismatch") unless sha256(source_ai) == AI_SHA

gate1 = read_json(WORK_DIR.join("evidence/gate1/gate1-illustrator-summary.json"))
gate2 = read_json(WORK_DIR.join("evidence/gate2/gate2-summary.json"))
gate3 = read_json(WORK_DIR.join("evidence/gate3/gate3-summary.json"))
visual = read_json(
  WORK_DIR.join("evidence/visual-comparison/evaluation.json"),
)
{
  "Gate1" => gate1,
  "Gate2" => gate2,
  "Gate3" => gate3,
  "visual evaluation" => visual,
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
  gate3.fetch("processFreshCaseCount") == 16
abort("Gate3 unexpected counts") unless
  gate3.fetch("unexpectedCounts").values.sum.zero?
abort("Gate3 repeat mismatch") unless
  gate3.dig("repeat", "rasterAe").zero? &&
    gate3.dig("repeat", "residualCount").zero?

normal = read_json(NORMAL_OUTPUT.join("adjusted_text_bounds.json"))
room_name = output_item(normal, "room_name")
renovation = output_item(normal, "renovation_summary_inline")
points = %w[point1 point2 point3].map { |name| output_item(normal, name) }
life_name = output_item(normal, "life_information_name")
life_distance = output_item(normal, "life_information_distance")
equipment_log = NORMAL_OUTPUT.join("inject_content_to_final_output.log").read

abort("room_name did not fit") unless
  room_name.fetch("fits") && overflow_total(room_name).zero?
abort("renovation summary mismatch") unless
  renovation.fetch("finalText") ==
    "新規リノベーション 〈令和8年3月10日完了〉" &&
    renovation.fetch("lineCount") == 1 &&
    renovation.fetch("fits") &&
    overflow_total(renovation).zero?
abort("selling-points font size mismatch") unless
  points.map { |item| item.fetch("fontSize") }.uniq == [11.265]
abort("selling-points prefix mismatch") unless
  points.all? { |item| item.fetch("finalText").start_with?("・") }
abort("selling-points fit mismatch") unless
  points.all? { |item| item.fetch("fits") && overflow_total(item).zero? }

life_name_style = life_name.dig("appliedStyle", "requested")
life_distance_style = life_distance.dig("appliedStyle", "requested")
abort("life-information name font mismatch") unless
  life_name_style.fetch("postScriptName") == "GenWanMin2JP-SB"
abort("life-information distance font mismatch") unless
  life_distance_style.fetch("postScriptName") == "GenWanMin2JP-R"
abort("life-information rhythm mismatch") unless
  life_name_style.fetch("leading") == 22.672 &&
    life_distance_style.fetch("leading") == 22.672 &&
    life_name.fetch("fontSize") == life_distance.fetch("fontSize")
abort("life-information fit mismatch") unless
  [life_name, life_distance].all? do |item|
    item.fetch("fits") && overflow_total(item).zero?
  end

equipment_imported = equipment_log.gsub("\r", "\n").lines.count do |line|
  line.include?("[EQUIP][EMBEDDED][OK] group=")
end
abort("equipment output mismatch") unless
  equipment_imported == 7 &&
    equipment_log.include?("[EQUIP] done engine=embedded imported=7 skipped=0")

manifest_path = SOURCE_DIR.join("manifest.json")
manifest = read_json(manifest_path)
abort("manifest runtime commit mismatch") unless
  manifest.fetch("runtimeCommit") == RUNTIME_COMMIT
manifest["runtimeJsxSha256"] = RUNTIME_JSX_SHA
manifest["validation"] = {
  "gate1LocalIllustrator" => "pass",
  "sameAiShaAcrossGate1ThroughGate3" => true,
  "gate2ActualAdapter" => "pass",
  "apiPytest" => gate2.dig("actualApiPytest", "summary"),
  "gate3ProcessFreshCases" => gate3.fetch("processFreshCaseCount"),
  "gate3RepeatRasterAe" => gate3.dig("repeat", "rasterAe"),
  "roomNameFixture" => "pass",
  "roomNameFontSize" => room_name.fetch("fontSize"),
  "renovationSummaryFixture" => "pass",
  "renovationSummaryText" => renovation.fetch("finalText"),
  "renovationSummaryFontSize" => renovation.fetch("fontSize"),
  "sellingPointsVisual" => "pass",
  "sellingPointsFontSizes" => points.map { |item| item.fetch("fontSize") },
  "sellingPointsFits" => points.map { |item| item.fetch("fits") },
  "sellingPointsOverflowTotal" => points.sum { |item| overflow_total(item) },
  "lifeInformationVisual" => "pass",
  "lifeInformationNameFont" => life_name_style.fetch("postScriptName"),
  "lifeInformationDistanceFont" =>
    life_distance_style.fetch("postScriptName"),
  "lifeInformationLeading" => life_name_style.fetch("leading"),
  "equipmentVisual" => "pass",
  "equipmentImportedComponents" => equipment_imported,
  "warningCount" => 0,
  "errorCount" => 0,
  "fallbackCount" => 0,
  "missingCount" => 0,
  "duplicateCount" => 0,
  "cleanupFailureCount" => 0,
  "overflowCount" => 0,
  "windowsVmIllustrator" => "pending",
  "normal03StrictRegression" => "not_required_template_local_change",
  "gracevista01StrictRegression" => "not_required_template_local_change",
  "demoStandardLegacyRegression" => "not_required_template_local_change",
}
manifest["releaseState"] = "STATIC_PASS_VM_PENDING"
manifest["knownGateFailures"] = [
  "DEV Windows VM Gate and same-version user visual approval have not run",
  "sourceCommit remains pending until the first local source commit",
]
manifest["allowedNextStep"] =
  "commit the source bundle, then stage it inactive in DEV and run the Windows VM Gate; do not activate, push, or update golden"

provenance_path = SOURCE_DIR.join("provenance.json")
provenance = read_json(provenance_path)
provenance["generator"]["sourceCommit"] = nil
provenance["localValidation"] = {
  "status" => "STATIC_PASS",
  "gate1" => "pass",
  "gate2" => "pass",
  "gate3" => "pass",
  "visualEvaluation" => "pass",
  "sourceAiSha256Before" => AI_SHA,
  "sourceAiSha256After" => AI_SHA,
  "sourceChangedDuringDiagnostics" => false,
  "processFreshGate3Cases" => gate3.fetch("processFreshCaseCount"),
  "repeatRasterAe" => gate3.dig("repeat", "rasterAe"),
  "sellingPoints" => points.map do |item|
    {
      "text" => item.fetch("finalText"),
      "fontSize" => item.fetch("fontSize"),
      "fits" => item.fetch("fits"),
      "overflow" => item.dig("validation", "overflow"),
    }
  end,
  "lifeInformation" => {
    "nameFont" => life_name_style.fetch("postScriptName"),
    "distanceFont" => life_distance_style.fetch("postScriptName"),
    "leading" => life_name_style.fetch("leading"),
  },
  "equipmentImportedComponents" => equipment_imported,
  "unexpectedCounts" => gate3.fetch("unexpectedCounts"),
}
provenance["releaseState"] = "STATIC_PASS_VM_PENDING"
write_json(provenance_path, provenance)

SOURCE_DIR.join("release-notes.md").write(<<~MARKDOWN)
  # gracevista-3 #{VERSION}

  状態: STATIC_PASS / VM PENDING / RELEASE BLOCKED

  - 写真下の「南東向き」等を表示する`point1`〜`point3`は、元GraceVistaの枠幅を維持して中央配置し、11.265ptへ統一しました。
  - 各おすすめポイントは先頭の中黒をテンプレート側で保証し、1行・`fits=true`・overflow 0でPASSしました。
  - 物件名は元のGraceVista AIと同じ縦組み位置を維持し、正規の2行入力を許容します。
  - リノベーション帯は元デザインに合わせて「物件」を省き、11.803pt・1行でPASSしました。
  - Life Informationは施設名をSB、距離をRのまま維持し、22.672ptの共通行送りで揃えました。
  - 通常ケースでは選択設備7点を埋込ライブラリから表示し、欠落・重なりはありません。
  - Gate 1はsource SHA不変、Gate 2はactual adapter/API 144件を含めPASS、Gate 3は16 process-fresh casesとrepeat AE=0でPASSしました。
  - 共通API、Worker、Illustrator runtime、DB、`demo-standard`は変更していません。
  - DEV Windows VM、同一versionのユーザー目視承認、アップロード、DB参照変更、activate、pushは未実施です。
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

puts JSON.pretty_generate(
  "status" => manifest.fetch("releaseState"),
  "sourceAiSha256" => sha256(source_ai),
  "gate3ProcessFreshCases" => gate3.fetch("processFreshCaseCount"),
  "sellingPointsFontSizes" =>
    points.map { |item| item.fetch("fontSize") },
  "equipmentImportedComponents" => equipment_imported,
)
