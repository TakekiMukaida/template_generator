#!/usr/bin/env ruby
# frozen_string_literal: true

# v296契約を継承し、v297のtemplate-only boundary修正sidecarsを作る。

require "digest"
require "fileutils"
require "json"
require "pathname"

ROOT = Pathname(__dir__).parent
VERSION = "2026.07.29.7"
SOURCE_DIR = ROOT.join("templates/gracevista-4/2026.07.29.6")
TARGET_DIR = ROOT.join("templates/gracevista-4", VERSION)
INPUT_SHA = "b4b0027412518ff064044f2523e463168d049fb0617af91ed361cf79b609a8ca"
TARGET_SHA = "af94d377959755f503f0f3ede5c674a6aef0cca8da7ef44bcc047df0b7d190f5"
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

abort("v296 AI SHA mismatch") unless
  sha256(SOURCE_DIR.join("base_templete.ai")) == INPUT_SHA
target_ai = TARGET_DIR.join("base_templete.ai")
abort("v297 AI SHA mismatch") unless
  target_ai.file? && sha256(target_ai) == TARGET_SHA
abort("sidecars already exist") if TARGET_DIR.join("manifest.json").exist?
v296_hashes = SOURCE_DIR.children.select(&:file?).to_h do |path|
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
policy = read_json(TARGET_DIR.join("text_layout_policy.config.json"))
policy.dig("items", "bus_stop_quoted")["minSize"] = 4
write_json(TARGET_DIR.join("text_layout_policy.config.json"), policy)
gate1 = read_json(SOURCE_DIR.join("gate1.config.json"))
gate1["version"] = VERSION
write_json(TARGET_DIR.join("gate1.config.json"), gate1)

failed_versions = read_json(
  SOURCE_DIR.join("source_repair_contract.json"),
).fetch("failedImmutableVersions")
failed_versions << {
  "version" => "2026.07.29.6",
  "sha256" => INPUT_SHA,
  "reason" =>
    "actual Illustrator long bus name failed minSize 7 and equipment-all " \
    "detected one hidden new_replace slot collision",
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
]
provenance["failedImmutableVersions"] = failed_versions
provenance["immediatePredecessor"] = {
  "version" => "2026.07.29.6",
  "sha256" => INPUT_SHA,
}
provenance["sourceCandidate"] = {
  "relativePath" => "templates/gracevista-4/#{VERSION}/base_templete.ai",
  "sha256" => TARGET_SHA,
  "sizeBytes" => target_ai.size,
  "status" => "template_boundary_repair_saved_closed_and_reopened",
}
provenance["conversion"]["mode"] =
  "immutable_template_boundary_repair_save_once_successor"
provenance["conversion"]["candidateSaveCountForThisVersion"] = 1
provenance["runtime"] = {
  "branch" => "codex/gracevista-runtime-capabilities-20260729",
  "commit" => RUNTIME_COMMIT,
  "builtJsxSha256" => RUNTIME_JSX_SHA,
  "change" => "generic explicit AreaText source-shell reuse",
}
provenance["generator"]["branch"] = "codex/gracevista-04-20260729-v297"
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
    "version" => "2026.07.29.6",
    "sha256" => INPUT_SHA,
  },
  "repair" => {
    "script" =>
      "../../../scripts/20260729235000_repair_gracevista_04_v297_slots.jsx",
    "changeScope" => [
      "bus_stop_quoted template minSize 7 to 4",
      "move two hidden new_replace count-2 slots to non-colliding centers",
    ],
    "intentionalAiContentChange" => true,
    "visibleSourceArtworkChange" => false,
    "saveCount" => 1,
    "closedAfterSave" => true,
    "reopenedForVerification" => true,
  },
  "sourceCandidate" => {
    "path" => "base_templete.ai",
    "sha256" => TARGET_SHA,
    "status" => "template_boundary_repair_saved_and_reopened",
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
    "changedForThisSuccessor" => false,
  },
  "releaseReady" => false,
}
write_json(TARGET_DIR.join("source_repair_contract.json"), repair)

TARGET_DIR.join("release-notes.md").write(<<~MARKDOWN)
  # gracevista-4 #{VERSION}

  状態: LOCAL GATE IN PROGRESS / VM DEFERRED / RELEASE BLOCKED

  - failed immutable `2026.07.29.1`〜`.6`を上書きせず、次の未使用successorとして作成しました。
  - actual Illustrator long bus名に必要な`bus_stop_quoted` minSizeを4ptへ設定しました。
  - equipment-allで衝突した非表示・非印刷の`new_replace` count-2 slots 2個だけを、設備領域内の非衝突中心へ移動しました。
  - visible source artwork、旧版、gracevista-02/03/05〜16、Blob、DB、activation、PROD、goldenは変更していません。
  - Windows VM Gate 4はgracevista-02〜16のlocal Gate 1〜3完了後まで意図的に保留です。
MARKDOWN

manifest = read_json(SOURCE_DIR.join("manifest.json"))
manifest["version"] = VERSION
manifest["sourceVersion"] = "gracevista-4/2026.07.29.6@#{INPUT_SHA}"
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
  "sourceAi" => "templates/gracevista-4/2026.07.29.6/base_templete.ai",
  "sourceAiSha256" => INPUT_SHA,
  "originalSourceAiSha256" => ORIGINAL_SHA,
  "copyMode" => "immutable-template-boundary-repair-save-once-successor",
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

v296_hashes.each do |name, expected|
  abort("immutable v296 changed: #{name}") unless
    sha256(SOURCE_DIR.join(name)) == expected
end
puts JSON.pretty_generate(manifest)
