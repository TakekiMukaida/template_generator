#!/usr/bin/env ruby
# frozen_string_literal: true

# 同一AI SHA・固定runtimeのGate 1〜3と300dpi目視を検証し、
# gracevista-5 v296 source bundleをlocal STATIC_PASSへ固定する。

require "digest"
require "json"
require "pathname"

ROOT = Pathname(__dir__).parent
VERSION = "2026.07.29.6"
SOURCE_DIR = ROOT.join("templates/gracevista-5", VERSION)
WORK_DIR = ROOT.join("work/gracevista-5-#{VERSION}-candidate")
RUNTIME_REGRESSION = ROOT.join(
  "work/gracevista-5-2026.07.29.2-candidate/evidence/runtime-regression/" \
  "runtime-regression-summary.json",
)
AI_SHA = "0b1174df20d942396884cfd8a85e78a8299b81e8421505ecac49ab163e93a8c9"
ORIGINAL_SOURCE_SHA =
  "cb50d61ad7d2d10c90e23ca4dba05d69a9a46465faff3ae47b94d783df4be83c"
RUNTIME_COMMIT = "1de6fa2cf5ca0d801dbcd871ead2a0d577bc1d38"
RUNTIME_JSX_SHA =
  "1afd50468e99c7c37ebd49a49753227c98bb3e5bb2b39aa034bec60a728004f5"
GENERATOR_BRANCH = "codex/gracevista-05-20260729-v296"

FAILED_VERSIONS = [
  {
    "version" => "2026.07.29.1",
    "sha256" =>
      "1460b85814bf3afb978a0dbb16165f719780b86fe6b9517fe68b193d1d9df9e8",
    "reason" =>
      "actual canonical adapter accepted malformed non-object display maps",
  },
  {
    "version" => "2026.07.29.2",
    "sha256" =>
      "1693c3de53e075c90208c9f9da7ac62de53eccd01e625276d6d38b2980e39a30",
    "reason" =>
      "Gate3 long row4 self-fit failed; all-equipment probe also found " \
      "all_wallpaper/flooring collision",
  },
  {
    "version" => "2026.07.29.3",
    "sha256" =>
      "be99722bebac18ea744183a6f1d9a202a350da2bd779e987dcc9559388793d2c",
    "reason" =>
      "source-authored sidecar builder failed before Gate1; partial bundle frozen",
  },
  {
    "version" => "2026.07.29.4",
    "sha256" =>
      "f5d0f6e82773e46fae6c192fdcf95a6d33667481379164e881b5b090aa356df9",
    "reason" =>
      "Gate3 bus-long failed physical self-fit for bus_stop_quoted",
  },
  {
    "version" => "2026.07.29.5",
    "sha256" =>
      "4345a2c8eab099baa5eefedad85f989763a8956c6cfd390870bca0f8bc59b068",
    "reason" =>
      "Gate3 equipment repeat failed flooring region containment in single slot",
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

branch = `git -C #{ROOT} branch --show-current`.strip
abort("unexpected generator branch: #{branch}") unless branch == GENERATOR_BRANCH
abort("candidate AI SHA mismatch") unless
  sha256(SOURCE_DIR.join("base_templete.ai")) == AI_SHA

manifest_path = SOURCE_DIR.join("manifest.json")
manifest = read_json(manifest_path)
abort("manifest already finalized") unless
  manifest.fetch("releaseState") == "LOCAL_GATE_IN_PROGRESS_VM_DEFERRED"
abort("manifest runtime commit mismatch") unless
  manifest.fetch("runtimeCommit") == RUNTIME_COMMIT
abort("manifest runtime JSX mismatch") unless
  manifest.fetch("runtimeJsxSha256") == RUNTIME_JSX_SHA
manifest.fetch("files").each do |name, expected_sha|
  abort("file hash mismatch: #{name}") unless
    sha256(SOURCE_DIR.join(name)) == expected_sha
end
manifest.fetch("sidecarFiles").each do |name, expected_sha|
  abort("sidecar hash mismatch: #{name}") unless
    sha256(SOURCE_DIR.join(name)) == expected_sha
end

gate1 = read_json(WORK_DIR.join("evidence/gate1/gate1-final-summary.json"))
gate2 = read_json(WORK_DIR.join("evidence/gate2/gate2-summary.json"))
gate3 = read_json(WORK_DIR.join("evidence/gate3/gate3-summary.json"))
visual_review = read_json(
  WORK_DIR.join("evidence/gate3/visual-review-summary.json"),
)
runtime_regression = read_json(RUNTIME_REGRESSION)

abort("Gate1 failed") unless gate1.fetch("status") == "pass"
abort("Gate1 version mismatch") unless gate1.fetch("version") == VERSION
abort("Gate1 source SHA mismatch") unless
  gate1.fetch("sourceAiSha256Before") == AI_SHA &&
    gate1.fetch("sourceAiSha256After") == AI_SHA
abort("Gate1 predecessor SHA mismatch") unless
  gate1.fetch("predecessorAiSha256Before") == ORIGINAL_SOURCE_SHA &&
    gate1.fetch("predecessorAiSha256After") == ORIGINAL_SOURCE_SHA
abort("Gate1 ownership/count mismatch") unless
  gate1.fetch("physicalTextTargetCount") == 18 &&
    gate1.fetch("logicalTextBoundCount") == 18 &&
    gate1.fetch("photoSlotCount") == 1 &&
    gate1.fetch("planGuideCount") == 1 &&
    gate1.dig("equipment", "componentCount") == 13 &&
    gate1.dig("equipment", "namedSlotCount") == 35
abort("Gate1 structural issue") unless
  %w[missing duplicate nestedDuplicate multiWrite cleanup overflow].all? do |key|
    gate1.fetch(key).zero?
  end
abort("Gate1 visual mismatch") unless
  gate1.dig("visuals", "renderResolutionDpi") == 300 &&
    gate1.dig("visuals", "sourceCandidateAbsoluteErrorPixels").zero? &&
    gate1.dig("visuals", "embeddedCleanAbsoluteErrorPixels").zero? &&
    gate1.dig("visuals", "humanVisualInspection").start_with?("pass:")
abort("Gate1 changed source") unless
  gate1.fetch("sourceChangedDuringDiagnostics") == false

abort("Gate2 failed") unless gate2.fetch("status") == "pass"
abort("Gate2 version mismatch") unless gate2.fetch("version") == VERSION
abort("Gate2 source SHA mismatch") unless
  gate2.fetch("sourceAiSha256Before") == AI_SHA &&
    gate2.fetch("sourceAiSha256After") == AI_SHA
abort("Gate2 runtime mismatch") unless
  gate2.fetch("runtimeCommit") == RUNTIME_COMMIT &&
    gate2.fetch("runtimeJsxSha256") == RUNTIME_JSX_SHA
abort("Gate2 actual API suite failed") unless
  gate2.dig("actualApiPytest", "status") == "pass" &&
    gate2.dig("actualApiPytest", "warningCount").zero? &&
    gate2.dig("actualApiPytest", "errorCount").zero?
abort("Gate2 matrix incomplete") unless
  gate2.fetch("adapterResults").length == 8 &&
    gate2.fetch("busResolverResults").length == 9 &&
    gate2.fetch("sellingPointResolverResults").length == 14 &&
    gate2.fetch("declarationResults").length == 6 &&
    gate2.fetch("filterResults").length == 2 &&
    gate2.fetch("photoCases").length == 4 &&
    gate2.fetch("planCases").length == 3 &&
    gate2.fetch("equipmentCases").length == 7
abort("Gate2 case failure") unless
  %w[
    adapterResults
    busResolverResults
    sellingPointResolverResults
    declarationResults
    filterResults
    photoCases
    planCases
    equipmentCases
  ].all? { |key| gate2.fetch(key).all? { |entry| entry.fetch("pass") } }
gate2_counts = {
  "warning" => gate2.fetch("warningCount"),
  "error" => gate2.fetch("errorCount"),
  "fallback" => gate2.fetch("fallbackCount"),
  "missing" => gate2.fetch("missingCount"),
  "duplicate" => gate2.fetch("duplicateCount"),
  "cleanup" => gate2.fetch("cleanupCount"),
  "overflow" => gate2.fetch("overflowCount"),
}
assert_zero_counts("Gate2", gate2_counts)
abort("Gate2 non-opt-in leakage") unless
  gate2.fetch("nonOptInBusLeakage").empty? &&
    gate2.fetch("nonOptInAdditionalSellingPointLeakage").empty?
abort("Gate2 final key issue") unless gate2.fetch("finalKeyIssues").empty?
abort("Gate2 changed source") unless
  gate2.fetch("sourceChangedDuringDiagnostics") == false

abort("Gate3 failed") unless gate3.fetch("status") == "pass"
abort("Gate3 version mismatch") unless gate3.fetch("version") == VERSION
abort("Gate3 source SHA mismatch") unless
  gate3.fetch("sourceAiSha256Before") == AI_SHA &&
    gate3.fetch("sourceAiSha256After") == AI_SHA
abort("Gate3 runtime mismatch") unless
  gate3.fetch("runtimeCommit") == RUNTIME_COMMIT &&
    gate3.fetch("runtimeJsxSha256") == RUNTIME_JSX_SHA
abort("Gate3 matrix incomplete") unless
  gate3.fetch("processFreshCaseCount") == 45 &&
    gate3.fetch("cases").length == 45 &&
    gate3.fetch("cases").all? { |entry| entry.fetch("pass") }
assert_zero_counts("Gate3", gate3.fetch("unexpectedCounts"))
%w[bus selling equipment].each do |key|
  repeat = gate3.fetch("repeat").fetch(key)
  abort("Gate3 #{key} repeat failed") unless
    repeat.fetch("pass") &&
      repeat.fetch("rasterAe").zero? &&
      repeat.fetch("residualCount").zero?
end
abort("Gate3 changed source") unless
  gate3.fetch("sourceChangedDuringDiagnostics") == false
abort("Gate3 prohibited action recorded") unless
  gate3.fetch("windowsVmUsed") == false &&
    gate3.fetch("uploadPerformed") == false &&
    gate3.fetch("activationPerformed") == false &&
    gate3.fetch("pushPerformed") == false

abort("Gate3 manual visual review failed") unless
  visual_review.fetch("status") == "PASS" &&
    visual_review.fetch("version") == VERSION &&
    visual_review.fetch("renderResolutionDpi") == 300 &&
    visual_review.fetch("manuallyReviewed") == true
assert_zero_counts("Gate3 manual visual review", visual_review.fetch("unexpected"))

abort("shared runtime regression failed") unless
  runtime_regression.fetch("status") == "pass" &&
    runtime_regression.fetch("processFreshCaseCount") == 5 &&
    runtime_regression.fetch("cases").all? { |entry| entry.fetch("pass") }
abort("shared runtime regression pin mismatch") unless
  runtime_regression.fetch("runtimeCommit") == RUNTIME_COMMIT &&
    runtime_regression.fetch("runtimeJsxSha256") == RUNTIME_JSX_SHA
assert_zero_counts(
  "shared runtime regression",
  runtime_regression.fetch("unexpectedCounts"),
)

provenance_path = SOURCE_DIR.join("provenance.json")
provenance = read_json(provenance_path)
provenance["existingVersionsObserved"] =
  ["2026.07.22.1"] + (1..5).map { |index| "2026.07.29.#{index}" }
provenance["failedImmutableVersions"] = FAILED_VERSIONS
provenance["runtime"]["change"] =
  "none for v296; inherited pinned generic strict capabilities"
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
  "processFreshGate3Cases" => gate3.fetch("processFreshCaseCount"),
  "repeat" => gate3.fetch("repeat").transform_values do |entry|
    {
      "rasterAe" => entry.fetch("rasterAe"),
      "residualCount" => entry.fetch("residualCount"),
    }
  end,
  "manualVisualReview300Dpi" => "pass",
  "unexpectedCounts" => gate3.fetch("unexpectedCounts"),
  "sharedRuntimeRegressionCases" =>
    runtime_regression.fetch("cases").map { |entry| entry.fetch("caseId") },
}
write_json(provenance_path, provenance)

SOURCE_DIR.join("release-notes.md").write(<<~MARKDOWN)
  # gracevista-5 #{VERSION}

  状態: STATIC_PASS / VM DEFERRED / RELEASE BLOCKED

  - failed immutable `2026.07.29.1`〜`.5`を上書きせず、次の未使用successorとして作成しました。
  - `.5`の修正を継承し、`new_replace.layout.1.item.01`だけを1pt上へ移動して、toilet/flooringの単一slot containmentを解消しました。
  - generic strict opt-in `bus_access_v1` と `additional_selling_points_v1` をruntime `#{RUNTIME_COMMIT}` へ固定しました。template名分岐と位置fallbackはありません。
  - Gate 1はexact text/bounds 18/18、photo 1、plan 1、equipment 13 components/35 slots、font unresolved 0、embedded/clean 300dpi AE=0でPASSしました。
  - Gate 2はactual API 140 tests、adapter 8、bus 9、selling point 14、declaration 6、filter 2、photo 4、plan 3、equipment 7をPASSしました。
  - Gate 3はlocal Illustrator process-fresh 45/45、bus/selling/equipment repeat AE=0・residual=0、予期しない警告・エラー等0でPASSしました。
  - 300dpiのcanonical/bus/selling/life/equipment/media contact sheetとfocused cropsを目視し、欠落、クリップ、重なり、overflow、説明不能差分0を確認しました。
  - runtime変更後のgracevista-02 v297、gracevista-03 v2913、gracevista-04 v298、normal-03 strict、demo-standard pre-profile回帰を5/5 PASSしました。
  - source predecessor、gracevista-02〜04/06〜16、Blob、DB、upload、activation、DEV、PROD、golden、pushは変更していません。
  - Windows VM Gate 4はgracevista-02〜16のlocal STATIC_PASS完了後まで意図的に保留です。
MARKDOWN

manifest["validation"] = {
  "gate1LocalIllustrator" => "pass",
  "sameAiShaAcrossGate1ThroughGate3" => true,
  "embeddedVsCleanPdf300DpiAe" => 0,
  "gate2ActualAdapter" => "pass",
  "apiPytest" => gate2.dig("actualApiPytest", "summary"),
  "gate2AdapterCases" => gate2.fetch("adapterResults").length,
  "gate2BusCases" => gate2.fetch("busResolverResults").length,
  "gate2SellingPointCases" =>
    gate2.fetch("sellingPointResolverResults").length,
  "gate2DeclarationCases" => gate2.fetch("declarationResults").length,
  "gate2FilterCases" => gate2.fetch("filterResults").length,
  "gate2PhotoCases" => gate2.fetch("photoCases").length,
  "gate2PlanCases" => gate2.fetch("planCases").length,
  "gate2EquipmentCases" => gate2.fetch("equipmentCases").length,
  "nonOptInBusLeakage" => 0,
  "nonOptInAdditionalSellingPointLeakage" => 0,
  "gate3ProcessFreshCases" => gate3.fetch("processFreshCaseCount"),
  "gate3RepeatRasterAe" =>
    gate3.fetch("repeat").transform_values { |entry| entry.fetch("rasterAe") },
  "gate3RepeatResidual" =>
    gate3.fetch("repeat").transform_values do |entry|
      entry.fetch("residualCount")
    end,
  "manualVisualReview300Dpi" => "pass",
  "runtimeRegressionProfiles" =>
    runtime_regression.fetch("cases").map { |entry| entry.fetch("caseId") },
  "warningCount" => 0,
  "errorCount" => 0,
  "fallbackCount" => 0,
  "missingCount" => 0,
  "duplicateCount" => 0,
  "cleanupFailureCount" => 0,
  "overflowCount" => 0,
  "windowsVmIllustrator" => "deferred_global_02_through_16_local_pass",
}
manifest["releaseState"] = "STATIC_PASS_VM_DEFERRED"
manifest["knownGateFailures"] = [
  "Windows VM Gate 4 is intentionally deferred until gracevista-02 through gracevista-16 all pass local Gates 1-3",
  "release approval and user visual approval are not granted",
  "sourceCommit remains pending until the first local source commit",
]
manifest["allowedNextStep"] =
  "return STATIC_PASS to parent and idle; do not upload, activate, push, " \
  "run Windows VM Gate4, or update golden"
manifest["releaseEligibility"] = false
manifest["releaseReady"] = false
manifest["releaseApproved"] = false
manifest["userVisualReviewApproved"] = false
manifest["activationPerformed"] = false
manifest["sidecarFiles"]["provenance.json"] = sha256(provenance_path)
manifest["sidecarFiles"]["release-notes.md"] =
  sha256(SOURCE_DIR.join("release-notes.md"))
write_json(manifest_path, manifest)

summary = {
  "schemaVersion" => 1,
  "status" => "STATIC_PASS",
  "templateId" => "gracevista-5",
  "version" => VERSION,
  "aiPath" => SOURCE_DIR.join("base_templete.ai").to_s,
  "aiSha256" => AI_SHA,
  "sourceCommit" => nil,
  "runtimeCommit" => RUNTIME_COMMIT,
  "runtimeJsxSha256" => RUNTIME_JSX_SHA,
  "generatorBranch" => GENERATOR_BRANCH,
  "gate1" => "pass",
  "gate2" => "pass",
  "gate3" => "pass",
  "sharedRuntimeRegression" => "pass",
  "sourceChangedDuringDiagnostics" => false,
  "unexpectedCounts" => gate3.fetch("unexpectedCounts"),
  "windowsVmUsed" => false,
  "releaseReady" => false,
}
write_json(WORK_DIR.join("evidence/static-pass-summary.json"), summary)
puts JSON.pretty_generate(summary)
