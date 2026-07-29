#!/usr/bin/env ruby
# frozen_string_literal: true

# Gate1〜3と300dpi目視を再検証し、v303 source bundleをSTATIC_PASSへ固定する。

require "digest"
require "json"
require "pathname"
require "time"

ROOT = Pathname(__dir__).parent
VERSION = "2026.07.30.3"
SOURCE_DIR = ROOT.join("templates/gracevista-6", VERSION)
WORK_DIR = ROOT.join("work/gracevista-6-#{VERSION}-candidate")
PREDECESSOR_DIR = Pathname(
  "/Users/takekimukaida/Documents/Internship/AITech/auto-flyer/" \
  "templete_generator/work/uncommitted-template-source-archive-20260729/" \
  "templates/gracevista-6/2026.07.22.1",
)
AI_SHA =
  "4b3a97221cea9cf79367aa03a4a23d13a3e5552863cc852af5fce2046034135f"
PREDECESSOR_SHA =
  "6c5df513d34bf0273f75c3e69886a1f8592099fc8f1806de1f05ce311e44d2fd"
RUNTIME_COMMIT = "1de6fa2cf5ca0d801dbcd871ead2a0d577bc1d38"
RUNTIME_JSX_SHA =
  "1afd50468e99c7c37ebd49a49753227c98bb3e5bb2b39aa034bec60a728004f5"
GENERATOR_BRANCH = "codex/gracevista-06-20260730-v301"
EXPECTED_OVERLAP_PAIRS = [%w[all_wallpaper flooring]].freeze
FAILED_VERSIONS = [
  {
    "version" => "2026.07.30.1",
    "aiSha256" =>
      "c9d675a2742e1db50be34c401b80e2eec18946c63d6a972981333eb17368bea4",
    "reason" =>
      "traffic text frames were moved individually and detached from their " \
      "shared access-artwork group; Gate1 visual failed",
  },
  {
    "version" => "2026.07.30.2",
    "aiSha256" =>
      "2dc44de58a86974753cbd4f5a2c472f146605dfd78e161d15e14812493a542d5",
    "reason" =>
      "actual pinned-runtime equipment-all RED failed closed on the " \
      "all_wallpaper/flooring visible-bounds collision",
  },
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
manifest.fetch("files").merge(manifest.fetch("sidecarFiles")).each do |name, expected|
  abort("source bundle hash mismatch: #{name}") unless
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
  WORK_DIR.join("evidence/gate3/visual-review-summary.json",
  ),
)
abort("Gate1 failed or changed AI") unless
  gate1.fetch("status") == "pass" &&
  gate1.fetch("version") == VERSION &&
  gate1.fetch("sourceAiSha256Before") == AI_SHA &&
  gate1.fetch("sourceAiSha256After") == AI_SHA &&
  gate1.fetch("physicalTextTargetCount") == 16 &&
  gate1.fetch("logicalTextBoundCount") == 16 &&
  gate1.fetch("canonicalLogicalFieldCount") == 18 &&
  gate1.fetch("photoSlotCount") == 1 &&
  gate1.fetch("planGuideCount") == 1 &&
  gate1.dig("equipment", "componentCount") == 12 &&
  gate1.dig("equipment", "namedSlotCount") == 28 &&
  gate1.fetch("ownerlessTargets").empty? &&
  gate1.fetch("multiWriteTargets").empty? &&
  gate1.dig("fontInventory", "unresolvedCharacterCount").zero? &&
  gate1.dig("visuals", "sourceCandidateAbsoluteErrorPixels").zero? &&
  gate1.dig("visuals", "embeddedCleanAbsoluteErrorPixels").zero? &&
  gate1.fetch("sourceChangedDuringDiagnostics") == false
assert_zero_counts(
  "Gate1",
  gate1.slice(
    "missing",
    "duplicate",
    "nestedDuplicate",
    "multiWrite",
    "ownership0",
    "cleanup",
    "overflow",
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
  gate2.fetch("sellingPointResolverResults").length == 15 &&
  gate2.fetch("declarationResults").length == 6 &&
  gate2.fetch("filterResults").length == 1 &&
  gate2.fetch("photoResults").length == 5 &&
  gate2.fetch("planResults").length == 5 &&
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
  gate3.fetch("processFreshCaseCount") == 33 &&
  gate3.fetch("cases").length == 33 &&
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
plan_cases =
  gate3.fetch("cases").select { |entry| entry.fetch("caseId").start_with?("plan-") }
abort("Gate3 plan containment incomplete") unless
  plan_cases.length == 5 &&
  plan_cases.all? do |entry|
    placement = entry.fetch("planPlacement")
    placement.fetch("pass") &&
      placement.fetch("fitMode") == "contain" &&
      placement.fetch("contained")
  end
abort("Gate3 human review failed") unless
  visual_review.fetch("status") == "PASS" &&
  visual_review.fetch("manuallyReviewed") &&
  visual_review.fetch("renderResolutionDpi") == 300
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
  %w[2026.07.22.1 2026.07.30.1 2026.07.30.2]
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
  "processFreshGate3Cases" => 33,
  "repeat" => gate3.fetch("repeat").transform_values do |entry|
    entry.slice("rasterAe", "residualCount")
  end,
  "manualVisualReview300Dpi" => "pass",
  "unexpectedCounts" => gate3.fetch("unexpectedCounts"),
  "planContainmentCases" => plan_cases.map { |entry| entry.fetch("caseId") },
  "equipmentAllowedOverlapComponentPairs" => EXPECTED_OVERLAP_PAIRS,
}
write_json(provenance_path, provenance)

SOURCE_DIR.join("release-notes.md").write(<<~MARKDOWN)
  # gracevista-6 #{VERSION}

  状態: STATIC_PASS / VM PROHIBITED / RELEASE BLOCKED

  - failed immutable `2026.07.30.1`と`.2`を上書きせず、次の未使用successorとして作成しました。
  - 実sourceの`point3`と第4訴求は別意味です。`join_nonempty` fan-outは機能上可能でも意味を失うため拒否し、既存`additional_selling_points_v1`へstrict opt-inしました。
  - 交通3枠は共通top ancestor groupごとexact `テキスト`層へ移し、座標・内容・外観を保持しました。
  - v302のactual equipment-all REDでbboxだけが交差した`all_wallpaper`/`flooring`の1ペアだけを、既存generic `allowedOverlapComponentPairs`へtemplate-only strict opt-inしました。全設備の300dpi実画に視覚衝突はありません。
  - Gate 1はA4横1、exact text/bounds 16/16、ownership/multi-write 0、photo 1、plan 1、equipment 12/28、font unresolved 0、embedded/clean 300dpi AE0でPASSしました。
  - Gate 2はproduction API 140 tests、adapter 8、RENOVATION/REFORM 2、selling 15、declaration 6、filter 1、photo 5、plan 5、equipment 7をPASSしました。
  - Gate 3はprocess-fresh 33/33、plan portrait/landscape contain内包、selling/photo/plan/equipment repeat AE0・residual0、予期しないwarning/error/fallback/missing/duplicate/cleanup/overflow 0でPASSしました。
  - 300dpiでnormal/long/empty/selling/photo/plan/equipmentを目視し、欠落、クリップ、視覚衝突、overflow、説明不能差分0を確認しました。
  - source archive、gracevista-02〜05/07〜16、shared runtime、residential intake、Blob、DB、upload、activation、DEV、PROD、golden、pushは変更していません。
  - Windows VM Gate 4、upload、activation、push、golden更新はこのtaskで禁止されており、実行していません。
MARKDOWN

manifest["validation"] = {
  "gate1LocalIllustrator" => "pass",
  "sameAiShaAcrossGate1ThroughGate3" => true,
  "embeddedVsCleanPdf300DpiAe" => 0,
  "apiPytest" => gate2.dig("actualApiPytest", "summary"),
  "gate2AdapterCases" => 8,
  "gate2RenovationCases" => 2,
  "gate2SellingPointCases" => 15,
  "gate2DeclarationCases" => 6,
  "gate2FilterCases" => 1,
  "gate2PhotoCases" => 5,
  "gate2PlanCases" => 5,
  "gate2EquipmentCases" => 7,
  "nonOptInAdditionalSellingPointLeakage" => 0,
  "equipmentAllowedOverlapComponentPairs" => EXPECTED_OVERLAP_PAIRS,
  "equipmentNonOptInOverlapLeakage" => 0,
  "gate3ProcessFreshCases" => 33,
  "gate3PlanContainmentCases" => plan_cases.length,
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
  "return STATIC_PASS to parent and idle; do not continue to gracevista-07 " \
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
manifest["sourceBundleHashSha256"] = source_bundle_hash(SOURCE_DIR)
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
    "hashExcludingManifest" => manifest.fetch("sourceBundleHashSha256"),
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
  "templateId" => "gracevista-6",
  "version" => VERSION,
  "aiPath" => SOURCE_DIR.join("base_templete.ai").to_s,
  "aiSha256" => AI_SHA,
  "sourceCommit" => nil,
  "sourceBundleHashSha256" => manifest.fetch("sourceBundleHashSha256"),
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
