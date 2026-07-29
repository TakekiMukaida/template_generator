#!/usr/bin/env ruby
# frozen_string_literal: true

# v298の同一SHA Gate 1〜3とshared runtime回帰を確認しsource commitを固定する。

require "digest"
require "json"
require "open3"
require "pathname"

ROOT = Pathname(__dir__).parent
VERSION = "2026.07.29.8"
TEMPLATE = ROOT.join("templates/gracevista-4", VERSION)
WORK = ROOT.join("work/gracevista-4-#{VERSION}-candidate")
AI_SHA = "54a3e00176f165aa7c3a719b7463171bf1f016f11086db80f3e5d4bcf06b1db9"
RUNTIME_COMMIT = "6312dbf520b854b20eec7ad04a65b9f8dea5e9d4"
RUNTIME_JSX_SHA =
  "1afd50468e99c7c37ebd49a49753227c98bb3e5bb2b39aa034bec60a728004f5"
SOURCE_COMMIT = ENV.fetch("GRACEVISTA_SOURCE_COMMIT")

def sha256(path)
  Digest::SHA256.file(path).hexdigest
end

def read_json(path)
  JSON.parse(path.read)
end

def write_json(path, payload)
  path.write("#{JSON.pretty_generate(payload)}\n")
end

head = Open3.capture2("git", "-C", ROOT.to_s, "rev-parse", "HEAD").first.strip
abort("source commit must be current HEAD") unless head == SOURCE_COMMIT
abort("candidate AI SHA mismatch") unless
  sha256(TEMPLATE.join("base_templete.ai")) == AI_SHA

gate1 = read_json(WORK.join("evidence/gate1/gate1-illustrator-summary.json"))
gate1_visual = read_json(
  WORK.join("evidence/gate1/visual-comparison/report.json"),
)
gate2 = read_json(WORK.join("evidence/gate2/gate2-summary.json"))
gate3 = read_json(WORK.join("evidence/gate3/gate3-summary.json"))
regression = read_json(
  WORK.join("evidence/runtime-regression/runtime-regression-summary.json"),
)
abort("Gate 1 failed") unless gate1["status"] == "pass"
abort("Gate 1 visual failed") unless
  gate1_visual["status"] == "pass" &&
    gate1_visual["humanVisualInspection"] == "pass"
abort("Gate 2 failed") unless gate2["status"] == "pass"
abort("Gate 3 failed") unless
  gate3["status"] == "pass" &&
    gate3["processFreshCaseCount"] == 28 &&
    gate3.dig("repeat", "rasterAe").zero? &&
    gate3.fetch("unexpectedCounts").values.sum.zero?
abort("shared runtime regression failed") unless
  regression["status"] == "pass" &&
    regression["processFreshCaseCount"] == 4 &&
    regression.fetch("unexpectedCounts").values.sum.zero?
abort("runtime commit mismatch") unless
  gate2["runtimeCommit"] == RUNTIME_COMMIT &&
    regression["runtimeCommit"] == RUNTIME_COMMIT
abort("runtime JSX mismatch") unless
  gate2["runtimeJsxSha256"] == RUNTIME_JSX_SHA &&
    regression["runtimeJsxSha256"] == RUNTIME_JSX_SHA

provenance = read_json(TEMPLATE.join("provenance.json"))
provenance["generator"]["sourceCommit"] = SOURCE_COMMIT
provenance["localStaticValidation"] = {
  "status" => "pass",
  "sourceAiSha256" => AI_SHA,
  "gate1" => {
    "status" => "pass",
    "embeddedCleanAbsoluteErrorPixels" =>
      gate1_visual.dig("embeddedClean", "absoluteErrorPixels"),
    "humanVisualInspection" => "pass",
  },
  "gate2" => {
    "status" => "pass",
    "actualApiPytest" => gate2.dig("actualApiPytest", "summary"),
    "finalKeyIssues" => gate2.fetch("finalKeyIssues"),
  },
  "gate3" => {
    "status" => "pass",
    "processFreshCaseCount" => gate3["processFreshCaseCount"],
    "repeatRasterAe" => gate3.dig("repeat", "rasterAe"),
    "unexpectedCounts" => gate3["unexpectedCounts"],
  },
  "sharedRuntimeRegression" => {
    "status" => "pass",
    "processFreshCaseCount" => regression["processFreshCaseCount"],
    "cases" => regression.fetch("cases").map { |entry| entry.fetch("caseId") },
    "unexpectedCounts" => regression["unexpectedCounts"],
  },
}
write_json(TEMPLATE.join("provenance.json"), provenance)

TEMPLATE.join("release-notes.md").write(<<~MARKDOWN)
  # gracevista-4 #{VERSION}

  状態: STATIC PASS / VM DEFERRED / RELEASE BLOCKED

  - failed immutable `2026.07.29.1`〜`.7`を上書きせず、次の未使用successorとして作成しました。
  - `.7`と同じAI内容をsave-onceし、新generic runtime pinへ結び直しました。
  - runtimeは配置先祖を明示解放し、native placedItems追加不能時にasset documentからcross-document duplicateします。
  - Gate 1はexact text/bounds 16/16、photo 1、plan 1、equipment/layer issues 0、embedded-clean 300dpi AE 0でPASSしました。
  - Gate 2はactual API pytest 128件、adapter/bus/life/photo/plan/equipment matrix、final key ownershipをPASSしました。
  - Gate 3はlocal Illustrator process-fresh 28/28、repeat AE 0、予期しない警告・エラー等0でPASSしました。
  - shared runtime回帰はgracevista-02 v297、gracevista-03 v2913、normal-03 strict、demo-standard pre-profileを4/4 PASSしました。
  - template分岐、位置fallback、visible source artwork変更はありません。
  - source AI、failed `.1`〜`.7`、gracevista-02/03/05〜16、Blob、DB、activation、PROD、goldenは変更していません。
  - Windows VM Gate 4はgracevista-02〜16のlocal Gate 1〜3完了後まで意図的に保留です。
MARKDOWN

manifest = read_json(TEMPLATE.join("manifest.json"))
manifest["sourceCommit"] = SOURCE_COMMIT
manifest["releaseEligibility"] = false
manifest["releaseReady"] = false
manifest["releaseApproved"] = false
manifest["userVisualReviewApproved"] = false
manifest["activationPerformed"] = false
manifest["releaseState"] = "STATIC_PASS_VM_DEFERRED"
manifest["knownGateFailures"] = [
  "Windows VM Gate 4 is intentionally deferred",
  "release approval and user visual approval are not granted",
]
manifest["allowedNextStep"] =
  "return STATIC_PASS to parent; do not upload, activate, push, or update golden"
manifest["sidecarFiles"]["provenance.json"] =
  sha256(TEMPLATE.join("provenance.json"))
manifest["sidecarFiles"]["release-notes.md"] =
  sha256(TEMPLATE.join("release-notes.md"))
write_json(TEMPLATE.join("manifest.json"), manifest)

summary = {
  "schemaVersion" => 1,
  "status" => "STATIC_PASS",
  "templateId" => "gracevista-4",
  "version" => VERSION,
  "aiPath" => TEMPLATE.join("base_templete.ai").to_s,
  "aiSha256" => AI_SHA,
  "sourceCommit" => SOURCE_COMMIT,
  "runtimeCommit" => RUNTIME_COMMIT,
  "runtimeJsxSha256" => RUNTIME_JSX_SHA,
  "gate1" => "pass",
  "gate2" => "pass",
  "gate3" => "pass",
  "sharedRuntimeRegression" => "pass",
  "releaseReady" => false,
}
write_json(WORK.join("evidence/static-pass-summary.json"), summary)
puts JSON.pretty_generate(summary)
