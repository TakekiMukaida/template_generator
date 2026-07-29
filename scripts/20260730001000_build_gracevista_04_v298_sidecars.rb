#!/usr/bin/env ruby
# frozen_string_literal: true

# v297契約を継承し、v298 source bundleを新runtime pinへ固定する。

require "digest"
require "fileutils"
require "json"
require "pathname"

ROOT = Pathname(__dir__).parent
VERSION = "2026.07.29.8"
SOURCE_DIR = ROOT.join("templates/gracevista-4/2026.07.29.7")
TARGET_DIR = ROOT.join("templates/gracevista-4", VERSION)
INPUT_SHA = "af94d377959755f503f0f3ede5c674a6aef0cca8da7ef44bcc047df0b7d190f5"
TARGET_SHA = "54a3e00176f165aa7c3a719b7463171bf1f016f11086db80f3e5d4bcf06b1db9"
ORIGINAL_SHA =
  "97a881dfef377e34c82b5ae1f5fea56b52261a375932e5ab47ed57989de01780"
RUNTIME_COMMIT = "6312dbf520b854b20eec7ad04a65b9f8dea5e9d4"
RUNTIME_JSX_SHA =
  "1afd50468e99c7c37ebd49a49753227c98bb3e5bb2b39aa034bec60a728004f5"

def sha256(path)
  Digest::SHA256.file(path).hexdigest
end

def read_json(path)
  JSON.parse(path.read)
end

def write_json(path, payload)
  path.write("#{JSON.pretty_generate(payload)}\n")
end

abort("v297 AI SHA mismatch") unless
  sha256(SOURCE_DIR.join("base_templete.ai")) == INPUT_SHA
target_ai = TARGET_DIR.join("base_templete.ai")
abort("v298 AI SHA mismatch") unless
  target_ai.file? && sha256(target_ai) == TARGET_SHA
abort("sidecars already exist") if TARGET_DIR.join("manifest.json").exist?
v297_hashes = SOURCE_DIR.children.select(&:file?).to_h do |path|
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
  "version" => "2026.07.29.7",
  "sha256" => INPUT_SHA,
  "reason" =>
    "old pinned runtime could not place the raster photo or multi-item plan " \
    "asset in actual Illustrator (Target layer cannot be modified)",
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
  "2026.07.29.6",
  "2026.07.29.7",
]
provenance["failedImmutableVersions"] = failed_versions
provenance["immediatePredecessor"] = {
  "version" => "2026.07.29.7",
  "sha256" => INPUT_SHA,
}
provenance["sourceCandidate"] = {
  "relativePath" => "templates/gracevista-4/#{VERSION}/base_templete.ai",
  "sha256" => TARGET_SHA,
  "sizeBytes" => target_ai.size,
  "status" => "runtime_repin_saved_closed_and_reopened",
}
provenance["conversion"]["mode"] =
  "immutable_runtime_repin_without_intentional_ai_content_change"
provenance["conversion"]["candidateSaveCountForThisVersion"] = 1
provenance["conversion"]["sharedRuntimeChanged"] = true
provenance["runtime"] = {
  "branch" => "codex/gracevista-runtime-capabilities-20260729",
  "commit" => RUNTIME_COMMIT,
  "builtJsxSha256" => RUNTIME_JSX_SHA,
  "change" =>
    "generic editable-target activation and cross-document asset duplication",
}
provenance["generator"]["branch"] = "codex/gracevista-04-20260729-v298"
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
    "version" => "2026.07.29.7",
    "sha256" => INPUT_SHA,
  },
  "repair" => {
    "script" =>
      "../../../scripts/20260729233500_repin_gracevista_04_v296_source.jsx",
    "changeScope" => "runtime-pin-successor-only",
    "intentionalAiContentChange" => false,
    "saveCount" => 1,
    "closedAfterSave" => true,
    "reopenedForVerification" => true,
  },
  "sourceCandidate" => {
    "path" => "base_templete.ai",
    "sha256" => TARGET_SHA,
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
    "genericChange" =>
      "editable placement target plus cross-document asset duplication",
  },
  "releaseReady" => false,
}
write_json(TARGET_DIR.join("source_repair_contract.json"), repair)

TARGET_DIR.join("release-notes.md").write(<<~MARKDOWN)
  # gracevista-4 #{VERSION}

  状態: LOCAL GATE IN PROGRESS / VM DEFERRED / RELEASE BLOCKED

  - failed immutable `2026.07.29.1`〜`.7`を上書きせず、次の未使用successorとして作成しました。
  - `.7`と同じAI内容をsave-onceし、新generic runtime pinへ結び直しました。
  - runtimeは配置先祖を明示解放し、native placedItems追加不能時にasset documentからcross-document duplicateします。
  - template分岐、位置fallback、visible source artwork変更はありません。
  - source AI、failed `.1`〜`.7`、gracevista-02/03/05〜16、Blob、DB、activation、PROD、goldenは変更していません。
  - Windows VM Gate 4はgracevista-02〜16のlocal Gate 1〜3完了後まで意図的に保留です。
MARKDOWN

manifest = read_json(SOURCE_DIR.join("manifest.json"))
manifest["version"] = VERSION
manifest["sourceVersion"] = "gracevista-4/2026.07.29.7@#{INPUT_SHA}"
manifest["sourceCommit"] = nil
manifest["files"] = {
  "base_templete.ai" => TARGET_SHA,
  "text_layout_policy.config.json" =>
    sha256(TARGET_DIR.join("text_layout_policy.config.json")),
  "image_replace.config.json" =>
    sha256(TARGET_DIR.join("image_replace.config.json")),
  "thumbnail.jpg" => sha256(TARGET_DIR.join("thumbnail.jpg")),
}
manifest["runtimeCommit"] = RUNTIME_COMMIT
manifest["runtimeJsxSha256"] = RUNTIME_JSX_SHA
manifest["sourceAssetProvenance"] = {
  "sourceAi" => "templates/gracevista-4/2026.07.29.7/base_templete.ai",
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

v297_hashes.each do |name, expected|
  abort("immutable v297 changed: #{name}") unless
    sha256(SOURCE_DIR.join(name)) == expected
end
puts JSON.pretty_generate(manifest)
