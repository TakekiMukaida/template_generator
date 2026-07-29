#!/usr/bin/env ruby
# frozen_string_literal: true

# v295契約を継承し、v296 source bundleを新runtime pinへ固定する。

require "digest"
require "fileutils"
require "json"
require "pathname"

ROOT = Pathname(__dir__).parent
VERSION = "2026.07.29.6"
SOURCE_DIR = ROOT.join("templates/gracevista-4/2026.07.29.5")
TARGET_DIR = ROOT.join("templates/gracevista-4", VERSION)
INPUT_SHA = "eee3c3fe5e2a652de1c94b731d22329570c89c34c98c09f6ce5ba07f79ea4e1e"
ORIGINAL_SHA =
  "97a881dfef377e34c82b5ae1f5fea56b52261a375932e5ab47ed57989de01780"
RUNTIME_COMMIT = "5561e47537c4de6588c38ce59b20e8a76e1a2b29"
RUNTIME_JSX_SHA =
  "be42857cb86225ab85579c21deb30018ecc4c73ecc5576c96dd46fea71f40dc2"

def sha256(path)
  Digest::SHA256.file(path).hexdigest
end

def read_json(path)
  JSON.parse(path.read)
end

def write_json(path, payload)
  path.write("#{JSON.pretty_generate(payload)}\n")
end

abort("v295 AI SHA mismatch") unless
  sha256(SOURCE_DIR.join("base_templete.ai")) == INPUT_SHA
target_ai = TARGET_DIR.join("base_templete.ai")
abort("v296 AI missing") unless target_ai.file?
target_ai_sha = sha256(target_ai)
abort("sidecars already exist") if TARGET_DIR.join("manifest.json").exist?
v295_hashes = SOURCE_DIR.children.select(&:file?).to_h do |path|
  [path.basename.to_s, sha256(path)]
end

%w[
  canonical_render_contract.json
  equipment_slot_contract.json
  fixed_equipment_layer_contract.json
  image_layer_contract.json
  image_replace.config.json
  text_layout_policy.config.json
  thumbnail.jpg
].each do |name|
  FileUtils.cp(SOURCE_DIR.join(name), TARGET_DIR.join(name), preserve: true)
end
%w[
  equipment_slot_contract.json
  fixed_equipment_layer_contract.json
  image_layer_contract.json
].each do |name|
  payload = read_json(TARGET_DIR.join(name))
  payload["version"] = VERSION
  write_json(TARGET_DIR.join(name), payload)
end
gate1 = read_json(SOURCE_DIR.join("gate1.config.json"))
gate1["version"] = VERSION
write_json(TARGET_DIR.join("gate1.config.json"), gate1)

failed_versions = read_json(
  SOURCE_DIR.join("source_repair_contract.json"),
).fetch("failedImmutableVersions")
failed_versions << {
  "version" => "2026.07.29.5",
  "sha256" => INPUT_SHA,
  "reason" =>
    "old pinned runtime could not create the explicit AreaText detail shell",
}
provenance = read_json(SOURCE_DIR.join("provenance.json"))
provenance["version"] = VERSION
provenance["existingVersionsObserved"] = [
  "2026.07.22.1",
  "2026.07.23.1",
  "2026.07.29.1",
  "2026.07.29.2",
  "2026.07.29.3",
  "2026.07.29.4",
  "2026.07.29.5",
]
provenance["failedImmutableVersions"] = failed_versions
provenance["immediatePredecessor"] = {
  "version" => "2026.07.29.5",
  "sha256" => INPUT_SHA,
}
provenance["sourceCandidate"] = {
  "relativePath" => "templates/gracevista-4/#{VERSION}/base_templete.ai",
  "sha256" => target_ai_sha,
  "sizeBytes" => target_ai.size,
  "status" => "runtime_repin_saved_closed_and_reopened",
}
provenance["conversion"]["mode"] =
  "immutable_runtime_repin_without_intentional_ai_content_change"
provenance["conversion"]["candidateSaveCountForThisVersion"] = 1
provenance["runtime"] = {
  "branch" => "codex/gracevista-runtime-capabilities-20260729",
  "commit" => RUNTIME_COMMIT,
  "builtJsxSha256" => RUNTIME_JSX_SHA,
  "change" => "generic explicit AreaText source-shell reuse",
}
provenance["generator"]["branch"] = "codex/gracevista-04-20260729-v296"
provenance["generator"]["sourceCommit"] = nil
write_json(TARGET_DIR.join("provenance.json"), provenance)

repair = {
  "schemaVersion" => 1,
  "status" => "executed_saved_closed_and_reopened",
  "templateId" => "gracevista-4",
  "version" => VERSION,
  "originalFrozenInput" => provenance.fetch("frozenInput"),
  "failedImmutableVersions" => failed_versions,
  "immediatePredecessor" => {
    "version" => "2026.07.29.5",
    "sha256" => INPUT_SHA,
  },
  "repair" => {
    "script" => "../../../scripts/20260729233500_repin_gracevista_04_v296_source.jsx",
    "changeScope" => "runtime-pin-successor-only",
    "intentionalAiContentChange" => false,
    "saveCount" => 1,
    "closedAfterSave" => true,
    "reopenedForVerification" => true,
  },
  "sourceCandidate" => {
    "path" => "base_templete.ai",
    "sha256" => target_ai_sha,
    "status" => "runtime_repin_saved_and_reopened",
  },
  "mustPreserve" => {
    "canonicalLogicalFields" => 18,
    "physicalNamedTextFrames" => 16,
    "photoSlots" => 1,
    "planSlots" => 1,
    "equipmentComponents" => 12,
    "equipmentNamedSlots" => 28,
    "artboardCount" => 1,
    "pdfCompatible" => true,
  },
  "runtime" => {
    "commit" => RUNTIME_COMMIT,
    "jsxSha256" => RUNTIME_JSX_SHA,
    "changed" => true,
    "genericChange" => "explicit AreaText source-shell reuse",
  },
  "releaseReady" => false,
}
write_json(TARGET_DIR.join("source_repair_contract.json"), repair)

TARGET_DIR.join("release-notes.md").write(<<~MARKDOWN)
  # gracevista-4 #{VERSION}

  状態: LOCAL GATE IN PROGRESS / VM DEFERRED / RELEASE BLOCKED

  - failed immutable `2026.07.29.1`〜`.5`を上書きせず、次の未使用successorとして作成しました。
  - `.5`と同じAI内容をsave-onceし、新generic runtime pinへ結び直しました。
  - runtimeは明示`reuseSourceFrame=true`のAreaTextを元枠複製で処理し、新規path作成不能文書でもstrict pathを維持します。
  - source AI、failed `.1`〜`.5`、gracevista-02/03/05〜16、Blob、DB、activation、PROD、goldenは変更していません。
  - Windows VM Gate 4はgracevista-02〜16のlocal Gate 1〜3完了後まで意図的に保留です。
MARKDOWN

manifest = read_json(SOURCE_DIR.join("manifest.json"))
manifest["version"] = VERSION
manifest["sourceVersion"] = "gracevista-4/2026.07.29.5@#{INPUT_SHA}"
manifest["sourceCommit"] = nil
manifest["files"]["base_templete.ai"] = target_ai_sha
manifest["runtimeCommit"] = RUNTIME_COMMIT
manifest["runtimeJsxSha256"] = RUNTIME_JSX_SHA
manifest["sourceAssetProvenance"] = {
  "sourceAi" => "templates/gracevista-4/2026.07.29.5/base_templete.ai",
  "sourceAiSha256" => INPUT_SHA,
  "originalSourceAiSha256" => ORIGINAL_SHA,
  "copyMode" => "immutable-runtime-repin-save-once-successor",
}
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
write_json(TARGET_DIR.join("manifest.json"), manifest)

v295_hashes.each do |name, expected|
  abort("immutable v295 changed: #{name}") unless
    sha256(SOURCE_DIR.join(name)) == expected
end
puts JSON.pretty_generate(manifest)
