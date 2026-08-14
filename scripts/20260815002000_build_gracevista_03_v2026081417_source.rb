#!/usr/bin/env ruby
# frozen_string_literal: true

# 14.16のAIを変えず、設備契約版番号だけを修正した不変後継版を作る。

require "digest"
require "fileutils"
require "json"
require "pathname"

ROOT = Pathname(__dir__).parent
SOURCE_VERSION = "2026.08.14.16"
VERSION = "2026.08.14.17"
EQUIPMENT_CONTRACT_VERSION = 2
SOURCE_AI_SHA256 =
  "ec63bc4335927b9188cdd5875204483dafd0abd135457a2d1b4a0144bbaa3955"
RUNTIME_COMMIT = "1bf6d5e5995be5797aaa95220c85e74c255beed2"
SOURCE_DIR = ROOT.join("templates", "gracevista-3", SOURCE_VERSION)
TARGET_DIR = ROOT.join("templates", "gracevista-3", VERSION)
BUILD_DIR = ROOT.join("work", "gracevista-3-#{VERSION}-source")
RELEASE_VERSION_FILES = %w[
  fixed_equipment_layer_contract.json
  gate1.config.json
  image_layer_contract.json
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

def update_release_version(path)
  payload = read_json(path)
  raise "release version is missing: #{path.basename}" unless
    payload.fetch("version") == SOURCE_VERSION

  payload["version"] = VERSION
  write_json(path, payload)
end

def update_equipment_contract(path)
  payload = read_json(path)
  raise "14.16 equipment defect is not reproduced" unless
    payload.fetch("version") == SOURCE_VERSION

  payload["version"] = EQUIPMENT_CONTRACT_VERSION
  payload["componentAssets"] = payload.fetch("componentAssets").transform_values do |blob_key|
    blob_key.sub("/#{SOURCE_VERSION}/", "/#{VERSION}/")
  end
  write_json(path, payload)
end

def copy_declared_files(source_manifest)
  declared_paths = source_manifest.fetch("files").keys +
    source_manifest.fetch("sidecarFiles").keys
  declared_paths.each do |relative_path|
    source_path = SOURCE_DIR.join(relative_path)
    target_path = BUILD_DIR.join(relative_path)
    raise "source file is missing: #{relative_path}" unless source_path.file?

    FileUtils.mkdir_p(target_path.dirname)
    FileUtils.cp(source_path, target_path, preserve: true)
  end
end

abort("source bundle is missing") unless SOURCE_DIR.directory?
abort("source AI SHA mismatch") unless
  sha256(SOURCE_DIR.join("base_templete.ai")) == SOURCE_AI_SHA256
abort("immutable target already exists: #{TARGET_DIR}") if TARGET_DIR.exist?
abort("stale build directory exists: #{BUILD_DIR}") if BUILD_DIR.exist?

source_manifest = read_json(SOURCE_DIR.join("manifest.json"))
FileUtils.mkdir_p(BUILD_DIR)
copy_declared_files(source_manifest)
RELEASE_VERSION_FILES.each do |relative_path|
  update_release_version(BUILD_DIR.join(relative_path))
end
update_equipment_contract(BUILD_DIR.join("equipment_slot_contract.json"))

repair_path = BUILD_DIR.join("source_repair_contract.json")
repair = read_json(repair_path)
repair["version"] = VERSION
repair["status"] = "template_only_equipment_contract_successor"
repair["immediatePredecessor"] = {
  "version" => SOURCE_VERSION,
  "sha256" => SOURCE_AI_SHA256,
  "releaseState" => "SUPERSEDED_BY_EQUIPMENT_CONTRACT_SUCCESSOR",
}
repair["sourceCandidate"] = {
  "path" => "base_templete.ai",
  "sha256" => SOURCE_AI_SHA256,
  "status" => "byte_identical_copy",
}
repair["runtime"] = {
  "inheritedCommit" => RUNTIME_COMMIT,
  "changed" => false,
  "commonApiChanged" => false,
  "workerChanged" => false,
  "illustratorRuntimeChanged" => false,
}
repair["equipmentContractRepair"] = {
  "predecessorVersionValue" => SOURCE_VERSION,
  "correctedVersionValue" => EQUIPMENT_CONTRACT_VERSION,
  "reason" =>
    "version is the equipment layout contract schema version, not the template release version",
  "aiChanged" => false,
}
repair["releaseReady"] = false
repair.delete("sourceCommit")
repair["localValidation"] = {
  "gate1" => "pending",
  "gate2" => "pending",
  "gate3" => "pending",
  "fivePropertyVisual" => "pending",
  "serverResolvedEquipmentContract" => "pending",
  "normal03StrictRegression" => "not_required_template_only",
  "demoStandardLegacyRegression" => "not_required_template_only",
}
write_json(repair_path, repair)

provenance_path = BUILD_DIR.join("provenance.json")
provenance = read_json(provenance_path)
provenance["version"] = VERSION
provenance["sourceCandidate"] = {
  "relativePath" => "templates/gracevista-3/#{VERSION}/base_templete.ai",
  "sha256" => SOURCE_AI_SHA256,
  "sizeBytes" => BUILD_DIR.join("base_templete.ai").size,
  "status" => "byte_identical_copy",
}
provenance["conversion"] = {
  "mode" => "template-only-equipment-contract-successor",
  "sourceSaved" => false,
  "candidateSaveCountForThisVersion" => 0,
  "reopened" => false,
  "canonicalMeaningChanged" => false,
  "sharedRuntimeChanged" => false,
  "commonApiChanged" => false,
  "workerChanged" => false,
  "illustratorRuntimeChanged" => false,
  "databaseChanged" => false,
  "demoStandardChanged" => false,
  "existingAiChanged" => false,
}
provenance["immediatePredecessor"] = {
  "version" => SOURCE_VERSION,
  "sha256" => SOURCE_AI_SHA256,
  "releaseState" => "SUPERSEDED_BY_EQUIPMENT_CONTRACT_SUCCESSOR",
}
provenance["scope"]["templateOnly"] = true
provenance["scope"]["windowsVmUsed"] = false
provenance["scope"]["uploadPerformed"] = false
provenance["scope"]["activationPerformed"] = false
provenance["runtime"]["commit"] = RUNTIME_COMMIT
provenance["runtime"]["changed"] = false
provenance["runtime"]["commonApiChanged"] = false
provenance["runtime"]["workerChanged"] = false
provenance["runtime"]["illustratorRuntimeChanged"] = false
provenance["localValidation"] = {
  "status" => "pending",
  "gate1" => "pending",
  "gate2" => "pending",
  "gate3" => "pending",
  "visualEvaluation" => "pending",
  "serverResolvedEquipmentContract" => "pending",
  "normal03StrictRegression" => "not_required_template_only",
  "demoStandardLegacyRegression" => "not_required_template_only",
}
provenance["releaseState"] = "LOCAL_GATE_PENDING"
provenance["releaseReady"] = false
provenance.delete("sourceCommit")
provenance.delete("devRelease")
provenance.delete("userVisualReview")
write_json(provenance_path, provenance)

BUILD_DIR.join("release-notes.md").write(<<~MARKDOWN)
  # gracevista-3 #{VERSION}

  状態: LOCAL GATE PENDING / RELEASE BLOCKED

  - 14.16のAI本体、文字レイアウト、画像枠をバイト単位で維持します。
  - `equipment_slot_contract.json` の契約版番号を文字列のリリース番号から整数 `2` へ修正します。
  - 設備component参照を14.17の不変Blob prefixへ更新します。
  - 共通API、Worker、Illustrator runtime、DB schema、demo-standard資産は変更していません。
  - Local Gate、Windows VM Gate、アップロード、DB参照変更、activate、pushは未実施です。
MARKDOWN

manifest = Marshal.load(Marshal.dump(source_manifest))
manifest["version"] = VERSION
manifest["sourceVersion"] =
  "gracevista-3/#{SOURCE_VERSION}@#{SOURCE_AI_SHA256}"
manifest["sourceCommit"] = nil
manifest["runtimeCommit"] = RUNTIME_COMMIT
manifest["sourceAssetProvenance"] = {
  "sourceAi" => "templates/gracevista-3/#{SOURCE_VERSION}/base_templete.ai",
  "sourceAiSha256" => SOURCE_AI_SHA256,
  "copyMode" => "immutable-template-only-equipment-contract-successor",
}
manifest["releaseEligibility"] = false
manifest["releaseReady"] = false
manifest["releaseApproved"] = false
manifest["userVisualReviewApproved"] = false
manifest.delete("userVisualReviewApprovedAt")
manifest.delete("userVisualReviewApprovedForAiSha256")
manifest["activationPerformed"] = false
manifest["vmValidationStatus"] = "pending"
manifest["releaseState"] = "LOCAL_GATE_PENDING"
manifest["knownGateFailures"] = [
  "Gate1, Gate2, Gate3, and server-resolved equipment contract Gate have not run",
  "DEV Windows VM and user visual approval have not run",
]
manifest["allowedNextStep"] =
  "run local and server-resolved Gates; do not activate, push, or update golden"
manifest["validation"] = {
  "gate1LocalIllustrator" => "pending",
  "gate2ActualAdapter" => "pending",
  "gate3ProcessFreshCases" => 0,
  "fivePropertyVisual" => "pending",
  "equipmentContractVersion" => EQUIPMENT_CONTRACT_VERSION,
  "serverResolvedEquipmentContract" => "pending",
  "normal03StrictRegression" => "not_required_template_only",
  "demoStandardLegacyRegression" => "not_required_template_only",
  "databaseSchemaMutation" => false,
}
manifest["devReleaseEvidence"] = {
  "schemaMutationPerformed" => false,
  "demoStandardChanged" => false,
  "pushPerformed" => false,
}
manifest.delete("remainingReleaseGates")
manifest["files"] = manifest.fetch("files").keys.to_h do |relative_path|
  [relative_path, sha256(BUILD_DIR.join(relative_path))]
end
manifest["sidecarFiles"] = manifest.fetch("sidecarFiles").keys.to_h do |relative_path|
  [relative_path, sha256(BUILD_DIR.join(relative_path))]
end
write_json(BUILD_DIR.join("manifest.json"), manifest)

abort("candidate AI changed") unless
  sha256(BUILD_DIR.join("base_templete.ai")) == SOURCE_AI_SHA256
abort("equipment contract version is not integer 2") unless
  read_json(BUILD_DIR.join("equipment_slot_contract.json")).fetch("version") == 2

FileUtils.mkdir_p(TARGET_DIR.parent)
FileUtils.mv(BUILD_DIR, TARGET_DIR)

puts JSON.pretty_generate(
  "status" => manifest.fetch("releaseState"),
  "version" => VERSION,
  "sourceAiSha256" => SOURCE_AI_SHA256,
  "equipmentContractVersion" => EQUIPMENT_CONTRACT_VERSION,
  "commonApiChanged" => false,
  "workerChanged" => false,
  "illustratorRuntimeChanged" => false,
  "databaseChanged" => false,
  "demoStandardChanged" => false,
)
