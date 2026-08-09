#!/usr/bin/env ruby
# frozen_string_literal: true

# VMで判明した正規の改行入り物件種別をtemplate-local policyで扱う後継release unitを作る。

require "digest"
require "fileutils"
require "json"
require "pathname"

ROOT = Pathname(__dir__).parent
SOURCE_VERSION = "2026.08.09.1"
VERSION = "2026.08.09.2"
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
normalization = policy
  .fetch("items")
  .fetch("renovation_summary_inline")
  .fetch("displayValueNormalization")
abort("unexpected predecessor normalization rule") unless
  normalization.fetch("rule") == "gracevista_renovation_summary_inline_v1"
normalization.replace(
  "rule" => "gracevista_renovation_summary_inline_v2",
  "source" =>
    "canonical property_type with zero or one line break, completion_date, and is_it_done joined with U+001F",
  "inputPattern" =>
    "^([^\\r\\n\\u001f]+)(?:\\r\\n|\\r|\\n)?([^\\r\\n\\u001f]*)\\u001f([^\\r\\n\\u001f]+)\\u001f([^\\r\\n\\u001f]+)$",
  "replacement" => "$1$2 〈$3$4〉",
  "normalizedPattern" => "^[^\\r\\n]+〈?[^\\r\\n]*$",
)
# 山括弧を必須にした表示形式へ限定する。
normalization["normalizedPattern"] = "^[^\\r\\n]+ 〈[^\\r\\n]+〉$"
write_json(policy_path, policy)

provenance_path = TARGET_DIR.join("provenance.json")
provenance = read_json(provenance_path)
provenance["version"] = VERSION
provenance["sourceCandidate"] = {
  "relativePath" => "templates/gracevista-3/#{VERSION}/base_templete.ai",
  "sha256" => AI_SHA,
  "sizeBytes" => TARGET_DIR.join("base_templete.ai").size,
  "status" => "byte_identical_ai_template_policy_successor",
}
provenance["conversion"] = {
  "mode" => "template-policy-only-successor",
  "sourceSaved" => false,
  "candidateSaveCountForThisVersion" => 0,
  "reopened" => false,
  "canonicalMeaningChanged" => false,
  "sharedRuntimeChanged" => false,
  "commonApiChanged" => false,
  "templateBranchOrPositionFallbackAdded" => false,
  "renovationSummaryNormalizationBefore" =>
    "gracevista_renovation_summary_inline_v1",
  "renovationSummaryNormalizationAfter" =>
    "gracevista_renovation_summary_inline_v2",
  "vmFailureJobId" => "019fe749-2249-78ba-866c-fb5d4f4f946e",
  "vmFailureText" =>
    "新規リノベーション\\n物件\\u001f令和9年1月下旬\\u001f完了予定",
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
  "actualVmRenovationSummaryFixture" => "pending",
}
provenance["immediatePredecessor"] = {
  "version" => SOURCE_VERSION,
  "sha256" => AI_SHA,
  "releaseState" => "DEV_VM_FAILED_RENOVATION_SUMMARY_NORMALIZATION",
  "failureJobId" => "019fe749-2249-78ba-866c-fb5d4f4f946e",
}
provenance["releaseState"] = "LOCAL_GATE_PENDING"
write_json(provenance_path, provenance)

TARGET_DIR.join("release-notes.md").write(<<~MARKDOWN)
  # gracevista-3 #{VERSION}

  状態: LOCAL GATE PENDING / RELEASE BLOCKED

  - `#{SOURCE_VERSION}`を上書きせず、DEV VMの正規データに含まれる物件種別の単一改行を扱うsuccessorとして作成しました。
  - 対象文字列は「新規リノベーション\\n物件」で、不正入力ではありません。
  - `renovation_summary_inline`のtemplate-local normalizationだけをv2へ変更し、許可された単一改行を除去して一行表示にします。
  - AIは`#{SOURCE_VERSION}`とbyte-identicalで、`point1`のfit修正を継承します。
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
  "copyMode" => "immutable-ai-template-policy-successor",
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
  "the actual DEV renovation summary fixture has not passed local Illustrator",
  "DEV Windows VM and strict/legacy regression have not run",
  "same-version user visual approval has not been requested",
]
manifest["allowedNextStep"] =
  "run local Gate1 through Gate3 including both actual DEV fixtures; do not upload, activate, push, or update golden"
manifest["validation"] = {
  "gate1LocalIllustrator" => "pending",
  "gate2ActualAdapter" => "pending",
  "gate3ProcessFreshCases" => 0,
  "actualVmPoint1Fixture" => "pending",
  "actualVmRenovationSummaryFixture" => "pending",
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
  "normalizationRule" => normalization.fetch("rule"),
)
