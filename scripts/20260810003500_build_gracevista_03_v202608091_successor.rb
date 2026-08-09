#!/usr/bin/env ruby
# frozen_string_literal: true

# VMで判明したpoint1実データのfit不足をtemplate-local policyだけで直す後継release unitを作る。

require "digest"
require "fileutils"
require "json"
require "pathname"

ROOT = Pathname(__dir__).parent
SOURCE_VERSION = "2026.08.08.1"
VERSION = "2026.08.09.1"
AI_SHA = "e2764aa6b586e351433b92b80538e8469b9c49bc89cf2d80c7498a12a9a6783e"
SOURCE_DIR = ROOT.join("templates/gracevista-3", SOURCE_VERSION)
TARGET_DIR = ROOT.join("templates/gracevista-3", VERSION)
SOURCE_FILES = %w[
  base_templete.ai
  canonical_render_contract.json
  equipment_slot_contract.json
  fixed_equipment_layer_contract.json
  gate1.config.json
  image_layer_contract.json
  image_replace.config.json
  manifest.json
  provenance.json
  release-notes.md
  source_repair_contract.json
  text_layout_policy.config.json
  thumbnail.jpg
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

abort("source bundle is missing") unless SOURCE_DIR.directory?
abort("source AI SHA mismatch") unless
  sha256(SOURCE_DIR.join("base_templete.ai")) == AI_SHA
abort("target already exists: #{TARGET_DIR}") if TARGET_DIR.exist?
SOURCE_FILES.each do |name|
  abort("source file is missing: #{name}") unless SOURCE_DIR.join(name).file?
end

FileUtils.mkdir_p(TARGET_DIR)
SOURCE_FILES.each do |name|
  FileUtils.cp(SOURCE_DIR.join(name), TARGET_DIR.join(name), preserve: true)
end

policy_path = TARGET_DIR.join("text_layout_policy.config.json")
policy = read_json(policy_path)
abort("unexpected predecessor point1 minSize") unless
  policy.dig("items", "point1", "minSize") == 9
policy.fetch("items").fetch("point1")["minSize"] = 6
write_json(policy_path, policy)

provenance_path = TARGET_DIR.join("provenance.json")
provenance = read_json(provenance_path)
provenance["version"] = VERSION
provenance["sourceCandidate"] = {
  "relativePath" => "templates/gracevista-3/#{VERSION}/base_templete.ai",
  "sha256" => AI_SHA,
  "sizeBytes" => TARGET_DIR.join("base_templete.ai").size,
  "status" => "byte_identical_ai_layout_policy_successor",
}
provenance["conversion"] = {
  "mode" => "layout-policy-only-successor",
  "sourceSaved" => false,
  "candidateSaveCountForThisVersion" => 0,
  "reopened" => false,
  "canonicalMeaningChanged" => false,
  "sharedRuntimeChanged" => false,
  "commonApiChanged" => false,
  "templateBranchOrPositionFallbackAdded" => false,
  "point1MinSizeBefore" => 9,
  "point1MinSizeAfter" => 6,
  "vmFailureJobId" => "019fe71c-751e-702d-b784-880ce0896ab3",
  "vmFailureText" => "7階部分眺望良好",
  "existingAiChanged" => false,
}
provenance["generator"]["sourceCommit"] = nil
provenance["scope"]["windowsVmUsed"] = true
provenance["scope"]["uploadPerformed"] = false
provenance["scope"]["activationPerformed"] = false
provenance["releaseReady"] = false
provenance["localValidation"] = {
  "status" => "pending",
  "gate1" => "pending",
  "gate2" => "pending",
  "gate3" => "pending",
  "actualVmPoint1Fixture" => "pending",
}
provenance["immediatePredecessor"] = {
  "version" => SOURCE_VERSION,
  "sha256" => AI_SHA,
  "releaseState" => "DEV_VM_FAILED_POINT1_SELF_FIT",
  "failureJobId" => "019fe71c-751e-702d-b784-880ce0896ab3",
}
provenance["releaseState"] = "LOCAL_GATE_PENDING"
write_json(provenance_path, provenance)

TARGET_DIR.join("release-notes.md").write(<<~MARKDOWN)
  # gracevista-3 #{VERSION}

  状態: LOCAL GATE PENDING / RELEASE BLOCKED

  - `#{SOURCE_VERSION}`を上書きせず、DEV VMの正規データで判明した`point1`のfit不足を修正するsuccessorとして作成しました。
  - 対象文字列は「7階部分眺望良好」で、不正入力ではありません。
  - `point1.minSize`のみ9ptから6ptへ変更し、AIは`#{SOURCE_VERSION}`とbyte-identicalです。
  - 共通API、Worker、Illustrator runtime、他テンプレートは変更していません。
  - Local Gate、DEV Blob/DB stage、Windows VM Gate、ユーザー目視承認は未実施です。
MARKDOWN

manifest_path = TARGET_DIR.join("manifest.json")
manifest = read_json(manifest_path)
manifest["version"] = VERSION
manifest["sourceVersion"] = "gracevista-3/#{SOURCE_VERSION}@#{AI_SHA}"
manifest["sourceCommit"] = nil
manifest["sourceAssetProvenance"] = {
  "sourceAi" => "templates/gracevista-3/#{SOURCE_VERSION}/base_templete.ai",
  "sourceAiSha256" => AI_SHA,
  "copyMode" => "immutable-ai-layout-policy-successor",
}
manifest["releaseEligibility"] = false
manifest["releaseReady"] = false
manifest["releaseApproved"] = false
manifest["userVisualReviewApproved"] = false
manifest["activationPerformed"] = false
manifest["vmValidationStatus"] = "pending"
manifest["releaseState"] = "LOCAL_GATE_PENDING"
manifest["knownGateFailures"] = [
  "Gate1, Gate2, and Gate3 have not run for this successor",
  "the actual DEV point1 fixture has not passed local Illustrator",
  "DEV Windows VM and strict/legacy regression have not run",
  "same-version user visual approval has not been requested",
]
manifest["allowedNextStep"] =
  "run local Gate1 through Gate3 including the actual DEV point1 fixture; do not upload, activate, push, or update golden"
manifest["validation"] = {
  "gate1LocalIllustrator" => "pending",
  "gate2ActualAdapter" => "pending",
  "gate3ProcessFreshCases" => 0,
  "actualVmPoint1Fixture" => "pending",
  "windowsVmIllustrator" => "pending",
  "normal03StrictRegression" => "pending_dev_gate",
  "gracevista01StrictRegression" => "pending_dev_gate",
  "demoStandardLegacyRegression" => "pending_dev_gate",
}
manifest["files"] = %w[
  base_templete.ai
  text_layout_policy.config.json
  image_replace.config.json
  thumbnail.jpg
].to_h { |name| [name, sha256(TARGET_DIR.join(name))] }
manifest["sidecarFiles"] = %w[
  canonical_render_contract.json
  image_layer_contract.json
  fixed_equipment_layer_contract.json
  equipment_slot_contract.json
  gate1.config.json
  provenance.json
  release-notes.md
  source_repair_contract.json
].to_h { |name| [name, sha256(TARGET_DIR.join(name))] }
write_json(manifest_path, manifest)

abort("candidate AI changed") unless
  sha256(TARGET_DIR.join("base_templete.ai")) == AI_SHA
puts JSON.pretty_generate(
  "status" => manifest.fetch("releaseState"),
  "version" => VERSION,
  "sourceAiSha256" => AI_SHA,
  "point1MinSize" => policy.dig("items", "point1", "minSize"),
)
