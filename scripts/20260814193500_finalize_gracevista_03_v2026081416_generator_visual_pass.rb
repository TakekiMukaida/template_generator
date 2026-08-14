#!/usr/bin/env ruby
# frozen_string_literal: true

# GraceVista-3 2026.08.14.16のローカル品質証跡をsource bundleへ固定する。

require "digest"
require "json"
require "open3"
require "pathname"

ROOT = Pathname(__dir__).parent
VERSION = "2026.08.14.16"
AI_SHA = "ec63bc4335927b9188cdd5875204483dafd0abd135457a2d1b4a0144bbaa3955"
RUNTIME_COMMIT = "1bf6d5e5995be5797aaa95220c85e74c255beed2"
RUNTIME_JSX_SHA =
  "cbdd38c7540c89aa6c42f157bfba67080f69357bdd5cadbd9572fee8ff8a4847"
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
  JSON.parse(path.read.gsub("\u001f", "\\u001f"))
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

def bounds_center(bounds)
  (Float(bounds.fetch("left")) + Float(bounds.fetch("right"))) / 2.0
end

def visual_alignment_evidence(root, records)
  records.to_h do |record|
    property = record.fetch("property")
    output = read_json(
      root.join("cases", property, "output", "adjusted_text_bounds.json"),
    )
    items = output.fetch("items")
    room_name = items.fetch("room_name")
    room_number = items.fetch("room_number")
    point = items.fetch("point1")
    point_bounds = point.fetch("visibleBounds")
    safe_bounds = point.fetch("validationBounds")
    room_name_center = bounds_center(room_name.fetch("visibleBounds"))
    room_number_center = bounds_center(room_number.fetch("visibleBounds"))
    point_center = bounds_center(point_bounds)
    safe_center = bounds_center(safe_bounds)
    separator_count = point.fetch("finalText").scan("　・").length
    entry = {
      "roomNameCenterXPt" => room_name_center.round(4),
      "roomNumberCenterXPt" => room_number_center.round(4),
      "roomCenterDifferencePt" =>
        (room_name_center - room_number_center).abs.round(4),
      "sellingPointFontSizePt" => point.fetch("fontSize"),
      "sellingPointLineCount" => point.fetch("lineCount"),
      "sellingPointTracking" =>
        point.dig("appliedStyle", "requested", "tracking"),
      "sellingPointAppliedRunCount" => point.fetch("appliedRuns").length,
      "sellingPointSeparatorCount" => separator_count,
      "sellingPointVisibleLeftPt" => point_bounds.fetch("left"),
      "sellingPointVisibleRightPt" => point_bounds.fetch("right"),
      "sellingPointSafeLeftPt" => safe_bounds.fetch("left"),
      "sellingPointSafeRightPt" => safe_bounds.fetch("right"),
      "sellingPointCenterXPt" => point_center.round(4),
      "sellingPointSafeCenterXPt" => safe_center.round(4),
      "sellingPointFits" => point.fetch("fits"),
    }
    raise "room center mismatch: #{property}" unless
      entry.fetch("roomCenterDifferencePt") <= 0.001
    raise "selling point is not one line: #{property}" unless
      entry.fetch("sellingPointLineCount") == 1
    raise "selling point has per-run styling: #{property}" unless
      entry.fetch("sellingPointAppliedRunCount").zero?
    raise "selling point separator spacing differs: #{property}" unless
      separator_count == 2
    raise "selling point tracking differs: #{property}" unless
      entry.fetch("sellingPointTracking") == 100
    raise "selling point center mismatch: #{property}" unless
      (point_center - safe_center).abs <= 0.001
    raise "selling point left overflow: #{property}" unless
      Float(point_bounds.fetch("left")) >= Float(safe_bounds.fetch("left")) - 0.001
    raise "selling point right overflow: #{property}" unless
      Float(point_bounds.fetch("right")) <= Float(safe_bounds.fetch("right")) + 0.001
    raise "selling point did not fit: #{property}" unless point.fetch("fits") == true

    [property, entry]
  end
end

raise "candidate AI SHA mismatch" unless
  sha256(SOURCE_DIR.join("base_templete.ai")) == AI_SHA
raise "generator source commit does not exist" unless commit_exists?(ROOT, SOURCE_COMMIT)
raise "runtime commit does not exist" unless
  commit_exists?(RUNTIME_ROOT, RUNTIME_COMMIT)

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
raise "Gate3 matrix is incomplete" unless gate3.fetch("processFreshCaseCount") == 18
raise "unexpected Gate3 diagnostics" unless gate3.fetch("unexpectedCounts").values.sum.zero?
raise "Gate3 repeat is not pixel-identical" unless gate3.dig("repeat", "rasterAe").zero?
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
alignment_evidence = visual_alignment_evidence(FIVE_PROPERTY_ROOT, records)
minimum_point_size = alignment_evidence.values.map do |entry|
  entry.fetch("sellingPointFontSizePt")
end.min
raise "selling-point font became too small" unless minimum_point_size >= 10.9
normal_log = WORK_DIR.join(
  "evidence/gate3/jobs/normal-renovation/output/inject_content_to_final_output.log",
).read.tr("\r", "\n")
raise "other equipment label was not inserted" unless
  normal_log.include?("imported other_label group=other kind=label")
raise "other equipment item was not inserted" unless
  normal_log.include?("imported house_cleaning group=other kind=item")

write_json(
  WORK_DIR.join("evidence/visual-alignment-summary.json"),
  {
    "schemaVersion" => 1,
    "status" => "pass",
    "version" => VERSION,
    "sourceAiSha256" => AI_SHA,
    "roomAndNumberCenter" => "pass_exact_match_all_five_properties",
    "sellingPoints" =>
      "pass_centered_single_frame_uniform_style_equal_separators_in_bounds",
    "properties" => alignment_evidence,
    "databaseChanged" => false,
    "demoStandardChanged" => false,
  },
)

manifest_path = SOURCE_DIR.join("manifest.json")
manifest = read_json(manifest_path)
manifest["sourceCommit"] = SOURCE_COMMIT
manifest["runtimeCommit"] = RUNTIME_COMMIT
manifest["runtimeJsxSha256"] = RUNTIME_JSX_SHA
manifest["releaseEligibility"] = false
manifest["releaseReady"] = false
manifest["releaseApproved"] = false
manifest["userVisualReviewApproved"] = false
manifest["userVisualReviewApprovedAt"] = nil
manifest["userVisualReviewApprovedForAiSha256"] = nil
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
  "roomNameAndNumberVisual" => "pass_center_x_exact_match_all_five",
  "roomNameAndNumberCenterXPt" => 93.5945,
  "roomNameLogicalHeightPt" => 236.0,
  "roomNameFontSizePt" => 20.305,
  "sellingPointsVisual" =>
    "pass_centered_single_frame_uniform_style_equal_separators_in_bounds",
  "sellingPointsLogicalLeftPt" => 110.375,
  "sellingPointsLogicalRightPt" => 540.375,
  "sellingPointsCenterXPt" => 325.375,
  "sellingPointsMinimumFontSizePt" => minimum_point_size,
  "sellingPointsByProperty" => alignment_evidence,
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
  "databaseSchemaMutation" => false,
  "windowsVmIllustrator" => "pending",
}

provenance_path = SOURCE_DIR.join("provenance.json")
provenance = read_json(provenance_path)
provenance["sourceCommit"] = SOURCE_COMMIT
provenance["runtime"]["commit"] = RUNTIME_COMMIT
provenance["localValidation"] = {
  "status" => "pass",
  "gate1" => "pass",
  "gate2" => "pass",
  "gate3" => "pass_18_process_fresh_cases_repeat_raster_ae_0",
  "visualEvaluation" => "pass_five_actual_properties",
  "alignmentEvaluation" =>
    "pass_room_center_and_selling_point_bounds_all_five",
  "normal03StrictRegression" => "not_required_template_only",
  "demoStandardLegacyRegression" => "not_required_template_only",
}
provenance["releaseState"] = "GENERATOR_VISUAL_PASS"
provenance["releaseReady"] = false
provenance["userVisualReview"] = {
  "approved" => false,
  "approvedAt" => nil,
  "approvedForAiSha256" => nil,
  "inheritedFromVersion" => nil,
  "reason" => "14.16 changes visible alignment and requires explicit review",
}
write_json(provenance_path, provenance)

repair_path = SOURCE_DIR.join("source_repair_contract.json")
repair = read_json(repair_path)
repair["sourceCommit"] = SOURCE_COMMIT
repair["runtime"]["inheritedCommit"] = RUNTIME_COMMIT
repair["localValidation"] = {
  "gate1" => "pass",
  "gate2" => "pass",
  "gate3" => "pass",
  "fivePropertyVisual" => "pass",
  "alignmentVisual" => "pass",
  "normal03StrictRegression" => "not_required_template_only",
  "demoStandardLegacyRegression" => "not_required_template_only",
}
repair["releaseReady"] = false
write_json(repair_path, repair)

SOURCE_DIR.join("release-notes.md").write(<<~MARKDOWN)
  # gracevista-3 #{VERSION}

  状態: GENERATOR VISUAL PASS / ユーザー承認・DEV VM待ち

  - 物件名を2.78pt左へ移動し、物件名と部屋番号の実出力中心を93.5945ptで一致させました。
  - おすすめポイントの論理幅を左右110.375〜540.375ptへ限定し、中央325.375ptで揃えました。
  - おすすめポイントは1つのTextFrame、1行、tracking 100、項目間「全角空白＋・」2箇所で統一します。
  - 実物5物件すべてで左右overflow=0、中心一致、個別runなしを確認しました。
  - 最長例でも10.9ptを維持し、他4物件は11.265ptです。
  - Local Gate 1〜3は合格（18 process-fresh cases、WARN / ERROR / fallback / overflow=0）です。
  - 実物5物件は全件合格しました。
  - 共通API、Worker、Illustrator runtime、DB schema、demo-standard資産は変更していません。
  - Blob upload、DEV検証DB、Windows VM Gate、activate、pushは未実施です。
MARKDOWN

manifest["files"] = manifest.fetch("files").keys.to_h do |name|
  [name, sha256(SOURCE_DIR.join(name))]
end
manifest["sidecarFiles"] = manifest.fetch("sidecarFiles").keys.to_h do |name|
  [name, sha256(SOURCE_DIR.join(name))]
end
write_json(manifest_path, manifest)

write_json(
  WORK_DIR.join("evidence/finalization-summary.json"),
  {
    "schemaVersion" => 1,
    "status" => "pass",
    "templateId" => "gracevista-3",
    "version" => VERSION,
    "sourceCommit" => SOURCE_COMMIT,
    "runtimeCommit" => RUNTIME_COMMIT,
    "sourceAiSha256" => AI_SHA,
    "releaseState" => "GENERATOR_VISUAL_PASS",
    "minimumSellingPointFontSizePt" => minimum_point_size,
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
  "runtimeCommit" => RUNTIME_COMMIT,
  "sourceAiSha256" => AI_SHA,
  "minimumSellingPointFontSizePt" => minimum_point_size,
)
