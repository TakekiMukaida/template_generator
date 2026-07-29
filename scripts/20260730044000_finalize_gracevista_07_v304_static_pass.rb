#!/usr/bin/env ruby
# frozen_string_literal: true

# Gate1〜3と300dpi目視を再検証し、v304 source bundleをSTATIC_PASSへ固定する。

require "digest"
require "json"
require "pathname"
require "time"

ROOT = Pathname(__dir__).parent
VERSION = "2026.07.30.4"
SOURCE_DIR = ROOT.join("templates/gracevista-7", VERSION)
WORK_DIR = ROOT.join("work/gracevista-7-#{VERSION}-candidate")
PREDECESSOR_DIR = Pathname(
  "/Users/takekimukaida/Documents/Internship/AITech/auto-flyer/" \
  "templete_generator/work/uncommitted-template-source-archive-20260729/" \
  "templates/gracevista-7/2026.07.23.1",
)
AI_SHA =
  "35178883b19c8edbc470d349aefda04e8bc2a1dd639af683ce4ffec56c4f2440"
PREDECESSOR_SHA =
  "14aa03d5928485472c236e45c9b4766a5404d555e93664f481e8e45200e00332"
RUNTIME_COMMIT = "1de6fa2cf5ca0d801dbcd871ead2a0d577bc1d38"
RUNTIME_JSX_SHA =
  "1afd50468e99c7c37ebd49a49753227c98bb3e5bb2b39aa034bec60a728004f5"
GENERATOR_BRANCH = "codex/gracevista-07-20260730-v301"
EXPECTED_OVERLAP_PAIRS = [%w[all_wallpaper flooring]].freeze
FAILED_VERSIONS = [
  {
    "version" => "2026.07.30.1",
    "aiSha256" =>
      "27d78f62427822164e04c344d75143e427fa93dd10579961e25249042ca6c0f2",
    "reason" =>
      "actual derived renovation summary retained join newlines and failed " \
      "the one-line point-text self-fit contract",
  },
  {
    "version" => "2026.07.30.2",
    "aiSha256" =>
      "434169316408c52a579cec12b24e901bc71effe3686bed8034ab407c18784173",
    "reason" =>
      "U+001F normalized the rendered value but the raw control character " \
      "made the actual Illustrator result JSON invalid",
  },
  {
    "version" => "2026.07.30.3",
    "aiSha256" =>
      "c42cd18b06f12090540f5aae37e143a7c2f95c7377e899b2a2c613122bd5dbbf",
    "reason" =>
      "empty input left the source renovation frame in the 背景 layer; " \
      "the process-fresh output audit rejected the retained shell",
  },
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

def assert_zero_counts(name, counts)
  abort("#{name} has nonzero counts: #{counts}") unless counts.values.sum.zero?
end

def source_bundle_hash(source_dir)
  records = source_dir.children.select(&:file?).reject do |path|
    path.basename.to_s == "manifest.json"
  end.sort_by { |path| path.basename.to_s }.map do |path|
    "#{path.basename}\u0000#{Digest::SHA256.file(path).hexdigest}\n"
  end
  Digest::SHA256.hexdigest(records.join)
end

branch = `git -C #{ROOT} branch --show-current`.strip
abort("unexpected generator branch: #{branch}") unless branch == GENERATOR_BRANCH
abort("candidate AI SHA mismatch") unless
  sha256(SOURCE_DIR.join("base_templete.ai")) == AI_SHA
abort("predecessor AI SHA mismatch") unless
  sha256(PREDECESSOR_DIR.join("base_templete.ai")) == PREDECESSOR_SHA

manifest_path = SOURCE_DIR.join("manifest.json")
manifest = read_json(manifest_path)
abort("manifest already finalized") unless
  manifest.fetch("releaseState") == "LOCAL_GATE_IN_PROGRESS_VM_PROHIBITED"
abort("manifest source commit already set") unless manifest["sourceCommit"].nil?
abort("manifest runtime mismatch") unless
  manifest.fetch("runtimeCommit") == RUNTIME_COMMIT &&
  manifest.fetch("runtimeJsxSha256") == RUNTIME_JSX_SHA
abort("pre-final source bundle hash mismatch") unless
  manifest.fetch("sourceBundleHash") == source_bundle_hash(SOURCE_DIR)
manifest.fetch("files").merge(manifest.fetch("sidecarFiles")).each do |name, expected|
  abort("source bundle file hash mismatch: #{name}") unless
    sha256(SOURCE_DIR.join(name)) == expected
end
%w[
  adjusted_text_bounds.json
  base_templete_text_frame_metadata.json
  base_text_bounds.json
  exporter-provenance.json
  inspection.json
  required_fonts.json
  evidence
].each do |name|
  abort("derived artifact leaked into source bundle: #{name}") if
    SOURCE_DIR.join(name).exist?
end

gate1 = read_json(WORK_DIR.join("evidence/gate1/gate1-final-summary.json"))
gate2 = read_json(WORK_DIR.join("evidence/gate2/gate2-summary.json"))
gate3 = read_json(WORK_DIR.join("evidence/gate3/gate3-summary.json"))
visual_review = read_json(
  WORK_DIR.join("evidence/gate3/visual-review-summary.json"),
)
abort("Gate1 failed or changed AI") unless
  gate1.fetch("status") == "pass" &&
  gate1.fetch("version") == VERSION &&
  gate1.fetch("aiSha256") == AI_SHA &&
  gate1.fetch("physicalTargetCount") == 17 &&
  gate1.fetch("missingTargetCount").zero? &&
  gate1.fetch("duplicateTargetCount").zero? &&
  gate1.fetch("nestedTargetCount").zero? &&
  gate1.fetch("missingOwnershipCount").zero? &&
  gate1.fetch("multiWriteCount").zero? &&
  gate1.fetch("ownerlessTargets").empty? &&
  gate1.fetch("multiWriteTargets").empty? &&
  gate1.fetch("fixedTextTargets").sort ==
    %w[life_information_bullets_fixed selling_point_bullets_fixed] &&
  gate1.dig("additionalSellingPoints", "capability") ==
    "additional_selling_points_v1" &&
  gate1.dig("additionalSellingPoints", "maxPointCount") == 5 &&
  gate1.dig("artboard", "count") == 1 &&
  gate1.dig("artboard", "a4Landscape") &&
  gate1.dig("artboard", "pdfCompatible") &&
  gate1.fetch("photoSlotCount") == 1 &&
  gate1.fetch("planGuideCount") == 1 &&
  gate1.dig("equipment", "libraryLeafCount") == 14 &&
  gate1.dig("equipment", "namedSlotCount") == 30 &&
  gate1.dig("equipment", "outputEmpty") &&
  gate1.fetch("unresolvedCharacterCount").zero? &&
  gate1.dig("visuals", "unexpectedAbsoluteErrorPixels").zero? &&
  gate1.dig("visuals", "embeddedCleanAbsoluteErrorPixels").zero? &&
  gate1.dig("visuals", "humanVisualInspection") == "pass" &&
  gate1.fetch("sourceChangedDuringDiagnostics") == false
assert_zero_counts(
  "Gate1",
  gate1.slice(
    "warningCount",
    "errorCount",
    "fallbackCount",
    "cleanupErrorCount",
    "overflowCount",
  ),
)

abort("Gate2 failed or changed AI") unless
  gate2.fetch("status") == "pass" &&
  gate2.fetch("version") == VERSION &&
  gate2.fetch("sourceAiSha256Before") == AI_SHA &&
  gate2.fetch("sourceAiSha256After") == AI_SHA &&
  gate2.fetch("runtimeCommit") == RUNTIME_COMMIT &&
  gate2.fetch("runtimeJsxSha256") == RUNTIME_JSX_SHA &&
  gate2.dig("actualApiPytest", "status") == "pass" &&
  gate2.dig("actualApiPytest", "warningCount").zero? &&
  gate2.dig("actualApiPytest", "errorCount").zero? &&
  gate2.fetch("adapterResults").length == 8 &&
  gate2.fetch("renovationResults").length == 2 &&
  gate2.fetch("sellingPointResolverResults").length == 16 &&
  gate2.fetch("declarationResults").length == 6 &&
  gate2.fetch("filterResults").length == 1 &&
  gate2.fetch("photoResults").length == 5 &&
  gate2.fetch("planResults").length == 6 &&
  gate2.fetch("equipmentResults").length == 7 &&
  gate2.fetch("nonOptInAdditionalSellingPointLeakage").empty? &&
  gate2.dig("equipmentOverlapDeclaration", "status") == "pass" &&
  gate2.dig("equipmentOverlapDeclaration", "strictOptInPairs") ==
    EXPECTED_OVERLAP_PAIRS &&
  gate2.dig("equipmentOverlapDeclaration", "nonOptInLeakage").empty? &&
  gate2.fetch("sourceChangedDuringDiagnostics") == false
%w[
  adapterResults
  renovationResults
  sellingPointResolverResults
  declarationResults
  filterResults
  photoResults
  planResults
  equipmentResults
].each do |key|
  abort("Gate2 #{key} case failure") unless
    gate2.fetch(key).all? { |entry| entry.fetch("pass") }
end
assert_zero_counts(
  "Gate2",
  {
    "warning" => gate2.fetch("warningCount"),
    "error" => gate2.fetch("errorCount"),
    "fallback" => gate2.fetch("fallbackCount"),
    "missing" => gate2.fetch("missingCount"),
    "duplicate" => gate2.fetch("duplicateCount"),
    "cleanup" => gate2.fetch("cleanupCount"),
    "overflow" => gate2.fetch("overflowCount"),
  },
)

abort("Gate3 failed or changed AI") unless
  gate3.fetch("status") == "pass" &&
  gate3.fetch("version") == VERSION &&
  gate3.fetch("sourceAiSha256Before") == AI_SHA &&
  gate3.fetch("sourceAiSha256After") == AI_SHA &&
  gate3.fetch("sourceAiSha256AfterHumanReview") == AI_SHA &&
  gate3.fetch("runtimeCommit") == RUNTIME_COMMIT &&
  gate3.fetch("runtimeJsxSha256") == RUNTIME_JSX_SHA &&
  gate3.fetch("processFreshCaseCount") == 42 &&
  gate3.fetch("cases").length == 42 &&
  gate3.fetch("cases").all? { |entry| entry.fetch("pass") } &&
  gate3.fetch("residualCount").zero? &&
  gate3.fetch("sourceChangedDuringDiagnostics") == false
assert_zero_counts("Gate3", gate3.fetch("unexpectedCounts"))
gate3.fetch("repeat").each do |name, entry|
  abort("Gate3 #{name} repeat failed") unless
    entry.fetch("pass") &&
    entry.fetch("rasterAe").zero? &&
    entry.fetch("residualCount").zero?
end
case_index = gate3.fetch("cases").to_h do |entry|
  [entry.fetch("caseId"), entry]
end
POSITIVE_PLAN_CASES.each do |case_id|
  placement = case_index.fetch(case_id).fetch("planPlacement")
  abort("Gate3 #{case_id} containment failed") unless
    placement.fetch("pass") &&
    placement.fetch("fitMode") == "contain" &&
    placement.fetch("contained") &&
    placement.fetch("residualCount").zero?
end
abort("Gate3 fresh source detail mismatch") unless
  begin
    detail = read_json(
      WORK_DIR.join(
        "evidence/gate3/jobs/source/output/adjusted_text_bounds.json",
      ),
    ).dig("items", "detail")
    detail.fetch("beforeText") == detail.fetch("finalText") &&
      detail.fetch("placedCharacterCount") == 283 &&
      detail.fetch("fullTextPlaced") &&
      detail.dig("validation", "overflow").values.sum.zero?
  end
abort("Gate3 human review failed") unless
  visual_review.fetch("status") == "PASS" &&
  visual_review.fetch("manuallyReviewed") &&
  visual_review.fetch("renderResolutionDpi") == 300 &&
  visual_review.fetch("aiSha256") == AI_SHA
assert_zero_counts("Gate3 visual review", visual_review.fetch("unexpected"))
abort("Gate3 prohibited operation recorded") unless
  gate3.fetch("windowsVmUsed") == false &&
  gate3.fetch("residentialIntakeChanged") == false &&
  gate3.fetch("uploadPerformed") == false &&
  gate3.fetch("activationPerformed") == false &&
  gate3.fetch("pushPerformed") == false &&
  gate3.fetch("goldenUpdated") == false

equipment = read_json(SOURCE_DIR.join("equipment_slot_contract.json"))
abort("equipment opt-in declaration mismatch") unless
  equipment.dig("rules", "allowedOverlapComponentPairs") ==
    EXPECTED_OVERLAP_PAIRS

provenance_path = SOURCE_DIR.join("provenance.json")
provenance = read_json(provenance_path)
provenance["existingVersionsObserved"] =
  %w[
    2026.07.22.1
    2026.07.23.1
    2026.07.30.1
    2026.07.30.2
    2026.07.30.3
  ]
provenance["failedImmutableVersions"] = FAILED_VERSIONS
provenance["runtime"]["change"] =
  "none; uses pinned existing generic strict capabilities"
provenance["generator"]["branch"] = GENERATOR_BRANCH
provenance["localValidation"] = {
  "status" => "STATIC_PASS",
  "gate1" => "pass",
  "gate2" => "pass",
  "gate3" => "pass",
  "sourceAiSha256Before" => AI_SHA,
  "sourceAiSha256After" => AI_SHA,
  "sourceChangedDuringDiagnostics" => false,
  "actualApiPytest" => gate2.dig("actualApiPytest", "summary"),
  "processFreshGate3Cases" => 42,
  "freshSourceDetailCharacters" => 283,
  "repeat" => gate3.fetch("repeat").transform_values do |entry|
    entry.slice("rasterAe", "residualCount")
  end,
  "manualVisualReview300Dpi" => "pass",
  "unexpectedCounts" => gate3.fetch("unexpectedCounts"),
  "planContainmentCases" => POSITIVE_PLAN_CASES,
  "equipmentAllowedOverlapComponentPairs" => EXPECTED_OVERLAP_PAIRS,
}
write_json(provenance_path, provenance)

SOURCE_DIR.join("release-notes.md").write(<<~MARKDOWN)
  # gracevista-7 #{VERSION}

  状態: STATIC_PASS / VM PROHIBITED / RELEASE BLOCKED

  - failed immutable `2026.07.30.1`〜`.3`を上書き・再利用せず、次の未使用successorとして作成しました。
  - 実sourceでpoint1〜3に加えてrow4/row5が独立したdynamic訴求であることをfresh evidenceで確認し、既存generic `additional_selling_points_v1`へmax 5でstrict opt-inしました。
  - life 5行とselling row4/row5を固定bulletから分離し、exact canonical framesへ一意所有させました。duplicate ownership/multi-writeは0です。
  - renovation summaryはU+241F joinと既存generic display normalizationを使い、source frameをexact座標・外観のまま`テキスト`層へ移してempty時の残留を除去しました。
  - actual equipment-all REDでbboxだけが交差した`all_wallpaper`/`flooring`の1ペアだけを、既存generic `allowedOverlapComponentPairs`へtemplate-only strict opt-inしました。全設備の300dpi実画に視覚衝突はありません。
  - Gate 1はA4横1、exact text 17/17、ownership/multi-write 0、photo 1、plan 1、equipment 14/30、font unresolved 0、embedded/clean 300dpi AE0でPASSしました。
  - Gate 2はproduction API 140 tests、adapter 8、RENOVATION/REFORM 2、selling 16、declaration 6、filter 1、photo 5、plan 6、equipment 7をPASSしました。
  - Gate 3はprocess-fresh 42/42、fresh source detail 283文字exact、plan positive 6件contain、selling/photo/plan/equipment repeat AE0・residual0、予期しないwarning/error/fallback/missing/duplicate/cleanup/overflow 0でPASSしました。
  - 300dpiでsource/long/selling5/photo portrait+landscape/plan portrait+landscape/equipment-allを目視し、欠落、クリップ、視覚衝突、overflow、説明不能差分0を確認しました。
  - source archive、gracevista-02〜06/08〜16、shared runtime、residential intake、Blob、DB、upload、activation、DEV、PROD、golden、pushは変更していません。
  - Windows VM Gate 4、upload、activation、push、golden更新はこのtaskで禁止されており、実行していません。
MARKDOWN

manifest["validation"] = {
  "gate1LocalIllustrator" => "pass",
  "sameAiShaAcrossGate1ThroughGate3" => true,
  "embeddedVsCleanPdf300DpiAe" => 0,
  "apiPytest" => gate2.dig("actualApiPytest", "summary"),
  "gate2AdapterCases" => 8,
  "gate2RenovationCases" => 2,
  "gate2SellingPointCases" => 16,
  "gate2DeclarationCases" => 6,
  "gate2FilterCases" => 1,
  "gate2PhotoCases" => 5,
  "gate2PlanCases" => 6,
  "gate2EquipmentCases" => 7,
  "nonOptInAdditionalSellingPointLeakage" => 0,
  "equipmentAllowedOverlapComponentPairs" => EXPECTED_OVERLAP_PAIRS,
  "equipmentNonOptInOverlapLeakage" => 0,
  "gate3ProcessFreshCases" => 42,
  "gate3FreshSourceDetailCharacters" => 283,
  "gate3PlanContainmentCases" => POSITIVE_PLAN_CASES.length,
  "gate3RepeatRasterAe" =>
    gate3.fetch("repeat").transform_values { |entry| entry.fetch("rasterAe") },
  "gate3RepeatResidual" =>
    gate3.fetch("repeat").transform_values { |entry| entry.fetch("residualCount") },
  "manualVisualReview300Dpi" => "pass",
  "warningCount" => 0,
  "errorCount" => 0,
  "fallbackCount" => 0,
  "missingCount" => 0,
  "duplicateCount" => 0,
  "cleanupFailureCount" => 0,
  "overflowCount" => 0,
  "windowsVmIllustrator" => "prohibited_for_this_task",
}
manifest["releaseState"] = "STATIC_PASS_VM_PROHIBITED"
manifest["knownGateFailures"] = [
  "Windows VM Gate 4 is prohibited for this task",
  "release approval and user visual approval are not granted",
  "sourceCommit remains pending until the first local source commit",
]
manifest["allowedNextStep"] =
  "return STATIC_PASS to parent and idle; do not continue to gracevista-08 " \
  "from this task, and do not run VM, intake, upload, activation, push, " \
  "or golden updates"
manifest["releaseEligibility"] = false
manifest["releaseReady"] = false
manifest["releaseApproved"] = false
manifest["userVisualReviewApproved"] = false
manifest["activationPerformed"] = false
manifest["sidecarFiles"]["provenance.json"] = sha256(provenance_path)
manifest["sidecarFiles"]["release-notes.md"] =
  sha256(SOURCE_DIR.join("release-notes.md"))
manifest["sourceBundleHashAlgorithm"] =
  "sha256(sorted relative-name NUL file-sha LF), excluding manifest.json"
manifest["sourceBundleHash"] = source_bundle_hash(SOURCE_DIR)
write_json(manifest_path, manifest)

predecessor_files = PREDECESSOR_DIR.children.select(&:file?).to_h do |path|
  [path.basename.to_s, sha256(path)]
end
source_files = SOURCE_DIR.children.select(&:file?).to_h do |path|
  [path.basename.to_s, sha256(path)]
end
diff = {
  "schemaVersion" => 1,
  "version" => VERSION,
  "predecessor" => {
    "path" => PREDECESSOR_DIR.to_s,
    "aiSha256" => PREDECESSOR_SHA,
    "files" => predecessor_files,
  },
  "sourceBundle" => {
    "path" => SOURCE_DIR.to_s,
    "aiSha256" => AI_SHA,
    "hashExcludingManifest" => manifest.fetch("sourceBundleHash"),
    "files" => source_files,
  },
  "added" => source_files.keys - predecessor_files.keys,
  "removed" => predecessor_files.keys - source_files.keys,
  "changed" =>
    (source_files.keys & predecessor_files.keys).select do |name|
      source_files.fetch(name) != predecessor_files.fetch(name)
    end,
  "sourceChangedDuringDiagnostics" => false,
  "releaseReady" => false,
  "generatedAt" => Time.now.utc.iso8601,
}
write_json(WORK_DIR.join("evidence/source-bundle-diff.json"), diff)

summary = {
  "schemaVersion" => 1,
  "status" => "STATIC_PASS",
  "templateId" => "gracevista-7",
  "version" => VERSION,
  "aiPath" => SOURCE_DIR.join("base_templete.ai").to_s,
  "aiSha256" => AI_SHA,
  "sourceCommit" => nil,
  "sourceBundleHash" => manifest.fetch("sourceBundleHash"),
  "runtimeCommit" => RUNTIME_COMMIT,
  "runtimeJsxSha256" => RUNTIME_JSX_SHA,
  "generatorBranch" => GENERATOR_BRANCH,
  "gate1" => "pass",
  "gate2" => "pass",
  "gate3" => "pass",
  "sourceChangedDuringDiagnostics" => false,
  "unexpectedCounts" => gate3.fetch("unexpectedCounts"),
  "windowsVmUsed" => false,
  "residentialIntakeChanged" => false,
  "uploadPerformed" => false,
  "activationPerformed" => false,
  "pushPerformed" => false,
  "goldenUpdated" => false,
  "releaseReady" => false,
}
write_json(WORK_DIR.join("evidence/static-pass-summary.json"), summary)
puts JSON.pretty_generate(summary)
