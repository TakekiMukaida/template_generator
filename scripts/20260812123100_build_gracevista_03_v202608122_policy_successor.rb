#!/usr/bin/env ruby
# frozen_string_literal: true

# 2026.08.12.1のAIを再保存せず、建物名の横変形だけを調整したsuccessorを作る。

require "digest"
require "fileutils"
require "json"
require "pathname"

ROOT = Pathname(__dir__).parent
VERSION = "2026.08.12.2"
PREDECESSOR_VERSION = "2026.08.12.1"
PREDECESSOR = ROOT.join("templates/gracevista-3", PREDECESSOR_VERSION)
TARGET = ROOT.join("templates/gracevista-3", VERSION)
SOURCE_FILES = %w[
  base_templete.ai
  canonical_render_contract.json
  equipment_slot_contract.json
  fixed_equipment_layer_contract.json
  gate1.config.json
  image_layer_contract.json
  image_replace.config.json
  source_repair_contract.json
  text_layout_policy.config.json
  thumbnail.jpg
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

abort("predecessor is missing") unless PREDECESSOR.directory?
abort("target already exists: #{TARGET}") if TARGET.exist?
SOURCE_FILES.each do |name|
  abort("predecessor source file is missing: #{name}") unless PREDECESSOR.join(name).file?
end

FileUtils.mkdir_p(TARGET)
SOURCE_FILES.each do |name|
  FileUtils.cp(PREDECESSOR.join(name), TARGET.join(name), preserve: true)
end

policy = read_json(TARGET.join("text_layout_policy.config.json"))
life_information_name = policy.fetch("items").fetch("life_information_name")
life_information_name["preserveSourceCharacterTransforms"] = false
life_information_name.fetch("sourceCharacterTransform")["horizontalScale"] = 49.3
life_information_name["sourceStyleOverride"] = {
  "horizontalScale" => 49.3,
}
write_json(TARGET.join("text_layout_policy.config.json"), policy)

gate1 = read_json(TARGET.join("gate1.config.json"))
gate1["version"] = VERSION
gate1["releaseReady"] = false
write_json(TARGET.join("gate1.config.json"), gate1)

release_notes = <<~MARKDOWN
  # gracevista-3 #{VERSION}

  状態: LOCAL GATE PENDING / RELEASE BLOCKED

  - `#{PREDECESSOR_VERSION}`のAIを再保存せず、byte-identicalで継承します。
  - Life Informationの施設名は`GenWanMin2JP-SB`・13.613pt・5行を維持します。
  - 施設名のhorizontal scaleだけを50%から49.3%へ変更し、最長実データの右端overflowを解消します。
  - DBスキーマ、Alembic、PROD、golden、共通runtimeは変更しません。
  - DEV Blob/DB stage、Windows VM Gate、ユーザー同一version承認は未実施です。
MARKDOWN
TARGET.join("release-notes.md").write(release_notes)

provenance = read_json(PREDECESSOR.join("provenance.json"))
provenance["version"] = VERSION
provenance["sourceCandidate"] = {
  "relativePath" => "templates/gracevista-3/#{VERSION}/base_templete.ai",
  "sha256" => sha256(TARGET.join("base_templete.ai")),
  "sizeBytes" => TARGET.join("base_templete.ai").size,
  "status" => "byte_identical_policy_successor",
}
provenance["conversion"] = provenance.fetch("conversion").merge(
  "mode" => "template-policy-successor",
  "sourceSaved" => false,
  "candidateSaveCountForThisVersion" => 0,
  "sharedRuntimeChanged" => false,
  "commonApiChanged" => false,
  "databaseSchemaChanged" => false,
  "existingAiChanged" => false,
)
provenance["generator"]["sourceCommit"] = nil
provenance["scope"] = provenance.fetch("scope").merge(
  "windowsVmUsed" => false,
  "uploadPerformed" => false,
  "activationPerformed" => false,
  "pushPerformed" => false,
)
provenance["localValidation"] = {
  "status" => "LOCAL_GATE_PENDING",
  "predecessorAiByteIdentical" => true,
  "apiEquivalentFiveProperties" => "pending",
  "apiEquivalentFivePropertiesWarnings" => nil,
}
provenance["releaseReady"] = false
provenance["releaseState"] = "LOCAL_GATE_PENDING"
provenance["immediatePredecessor"] = {
  "version" => PREDECESSOR_VERSION,
  "sha256" => sha256(PREDECESSOR.join("base_templete.ai")),
  "releaseState" => "LOCAL_GATE_FAILED_LIFE_INFORMATION_NAME_OVERFLOW",
  "failure" => "high품 case overflow right 1.171pt",
}
write_json(TARGET.join("provenance.json"), provenance)

files = %w[
  base_templete.ai
  text_layout_policy.config.json
  image_replace.config.json
  thumbnail.jpg
].to_h { |name| [name, sha256(TARGET.join(name))] }
sidecar_files = %w[
  canonical_render_contract.json
  image_layer_contract.json
  fixed_equipment_layer_contract.json
  equipment_slot_contract.json
  gate1.config.json
  provenance.json
  release-notes.md
  source_repair_contract.json
].to_h { |name| [name, sha256(TARGET.join(name))] }
manifest = read_json(PREDECESSOR.join("manifest.json"))
manifest["version"] = VERSION
manifest["sourceCommit"] = nil
manifest["sourceAssetProvenance"] = manifest.fetch("sourceAssetProvenance").merge(
  "copyMode" => "byte-identical-ai-policy-successor",
  "predecessorVersion" => PREDECESSOR_VERSION,
)
manifest["files"] = files
manifest["sidecarFiles"] = sidecar_files
manifest["releaseEligibility"] = false
manifest["releaseReady"] = false
manifest["releaseApproved"] = false
manifest["userVisualReviewApproved"] = false
manifest["activationPerformed"] = false
manifest["vmValidationStatus"] = "pending"
manifest["releaseState"] = "LOCAL_GATE_PENDING"
manifest["knownGateFailures"] = [
  "DEV Windows VM and strict/legacy regression have not run",
  "same-version user visual approval has not been requested",
  "sourceCommit remains pending until the first local source commit",
]
manifest["allowedNextStep"] =
  "build derived assets and run local target/strict/legacy visual gates; do not activate or push"
manifest["validation"] = manifest.fetch("validation").merge(
  "predecessorAiByteIdentical" => true,
  "apiEquivalentFiveProperties" => "pending",
  "windowsVmIllustrator" => "pending",
  "normal03StrictRegression" => "pending_dev_gate",
  "demoStandardLegacyRegression" => "pending_dev_gate",
)
write_json(TARGET.join("manifest.json"), manifest)

puts JSON.pretty_generate(
  "status" => manifest.fetch("releaseState"),
  "version" => VERSION,
  "candidateAiSha256" => sha256(TARGET.join("base_templete.ai")),
  "predecessorAiByteIdentical" => true,
  "lifeInformationNameHorizontalScale" => 49.3,
)
