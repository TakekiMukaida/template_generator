#!/usr/bin/env ruby
# frozen_string_literal: true

# v291契約を継承し、v292 source bundleのversion/provenance/hashを固定する。

require "digest"
require "fileutils"
require "json"
require "pathname"

ROOT = Pathname(__dir__).parent
VERSION = "2026.07.29.2"
SOURCE_DIR = ROOT.join("templates/gracevista-4/2026.07.29.1")
TARGET_DIR = ROOT.join("templates/gracevista-4", VERSION)
INPUT_SHA = "ecc8286a76e081dd48f02aadccd71d0c21a887903fd504fccea4f11c6b37a97b"
ORIGINAL_SHA =
  "97a881dfef377e34c82b5ae1f5fea56b52261a375932e5ab47ed57989de01780"
RUNTIME_COMMIT = "7b05bebb179edb5c5595b1b51028d42da58a4d59"
RUNTIME_JSX_SHA =
  "74174826c27d27dd02a9df7637752da37b9e4c224cf24f1fd6f60f292eb271ac"

def sha256(path)
  Digest::SHA256.file(path).hexdigest
end

def read_json(path)
  JSON.parse(path.read)
end

def write_json(path, payload)
  path.write("#{JSON.pretty_generate(payload)}\n")
end

abort("v291 AI SHA mismatch") unless
  sha256(SOURCE_DIR.join("base_templete.ai")) == INPUT_SHA
target_ai = TARGET_DIR.join("base_templete.ai")
abort("v292 AI missing") unless target_ai.file?
target_ai_sha = sha256(target_ai)
abort("sidecars already exist") if TARGET_DIR.join("manifest.json").exist?

v291_hashes = SOURCE_DIR.children.select(&:file?).to_h do |path|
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

frozen_input = {
  "version" => "2026.07.23.1",
  "path" =>
    "/Users/takekimukaida/Documents/Internship/AITech/auto-flyer/" \
      "templete_generator/work/uncommitted-template-source-archive-20260729/" \
      "templates/gracevista-4/2026.07.23.1/base_templete.ai",
  "sha256" => ORIGINAL_SHA,
  "sizeBytes" => 30_891_803,
  "modifiedAt" => "2026-07-23T09:37:20+0900",
}
failed_versions = [
  {
    "version" => "2026.07.29.1",
    "sha256" => INPUT_SHA,
    "reason" =>
      "Gate1 300dpi visual rejected life name/distance inheriting the source bullet 50% H/V scale",
  },
]
provenance = read_json(SOURCE_DIR.join("provenance.json"))
provenance["version"] = VERSION
provenance["frozenInput"] = frozen_input
provenance["existingVersionsObserved"] = [
  "2026.07.22.1",
  "2026.07.23.1",
  "2026.07.29.1",
]
provenance["failedImmutableVersions"] = failed_versions
provenance["immediatePredecessor"] = {
  "version" => "2026.07.29.1",
  "sha256" => INPUT_SHA,
}
provenance["sourceCandidate"] = {
  "relativePath" => "templates/gracevista-4/#{VERSION}/base_templete.ai",
  "sha256" => target_ai_sha,
  "sizeBytes" => target_ai.size,
  "status" => "repaired_saved_closed_and_reopened",
}
provenance["conversion"]["mode"] =
  "template_only_bus_exact_key_life_split_and_source_body_style_match"
provenance["conversion"]["candidateSaveCountForThisVersion"] = 1
provenance["conversion"]["lifeBodyScalePercent"] = {
  "horizontal" => 100,
  "vertical" => 100,
}
provenance["conversion"]["lifeXAnchorsPt"] = {
  "life_information_name" => 43.662,
  "life_information_distance" => 68.662,
}
provenance["generator"]["branch"] = "codex/gracevista-04-20260729-v292"
provenance["generator"]["sourceCommit"] = nil
write_json(TARGET_DIR.join("provenance.json"), provenance)

repair = {
  "schemaVersion" => 1,
  "status" => "executed_saved_closed_and_reopened",
  "templateId" => "gracevista-4",
  "version" => VERSION,
  "originalFrozenInput" => frozen_input,
  "failedImmutableVersions" => failed_versions,
  "immediatePredecessor" => {
    "version" => "2026.07.29.1",
    "sha256" => INPUT_SHA,
  },
  "repair" => {
    "script" => "../../../scripts/20260729220500_repair_gracevista_04_v292_life_style.jsx",
    "changeScope" => "life-information-body-scale-and-source-measured-x-anchors-only",
    "lifeBodyScalePercent" => {
      "horizontal" => 100,
      "vertical" => 100,
    },
    "fixedBulletScalePercent" => {
      "horizontal" => 50,
      "vertical" => 50,
    },
    "xAnchorsPt" => {
      "life_information_name" => 43.662,
      "life_information_distance" => 68.662,
    },
    "fontSizeChanged" => false,
    "leadingChanged" => false,
    "boundsChanged" => false,
    "saveCount" => 1,
    "closedAfterSave" => true,
    "reopenedForVerification" => true,
  },
  "sourceCandidate" => {
    "path" => "base_templete.ai",
    "sha256" => target_ai_sha,
    "status" => "repaired_and_reopened",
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
    "changed" => false,
  },
  "releaseReady" => false,
}
write_json(TARGET_DIR.join("source_repair_contract.json"), repair)

TARGET_DIR.join("release-notes.md").write(<<~MARKDOWN)
  # gracevista-4 #{VERSION}

  状態: LOCAL GATE IN PROGRESS / VM DEFERRED / RELEASE BLOCKED

  - failed immutable `2026.07.29.1`を上書きせず、次の未使用successorとして作成しました。
  - bus exact extension key、canonical life 2 frame/2 bounds、fixed bulletsの構造は`.1`から継承します。
  - source character auditでbodyがH/V 100%、bulletがH/V 50%と確認し、name/distanceだけを100%へ修正しました。
  - name/distance x anchorは300dpi source glyphから実測した43.662pt/68.662ptへ合わせ、font size・leading・boundsは変更していません。
  - source AI、failed `.1`、shared runtime、gracevista-02/03/05〜16、Blob、DB、activation、PROD、goldenは変更していません。
  - Windows VM Gate 4はgracevista-02〜16のlocal Gate 1〜3完了後まで意図的に保留です。
MARKDOWN

manifest = read_json(SOURCE_DIR.join("manifest.json"))
manifest["version"] = VERSION
manifest["sourceVersion"] = "gracevista-4/2026.07.29.1@#{INPUT_SHA}"
manifest["sourceCommit"] = nil
manifest["files"]["base_templete.ai"] = target_ai_sha
manifest["sourceAssetProvenance"] = {
  "sourceAi" => "templates/gracevista-4/2026.07.29.1/base_templete.ai",
  "sourceAiSha256" => INPUT_SHA,
  "originalSourceAiSha256" => ORIGINAL_SHA,
  "copyMode" => "immutable-life-information-source-style-successor",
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

v291_hashes.each do |name, expected|
  abort("immutable v291 changed: #{name}") unless
    sha256(SOURCE_DIR.join(name)) == expected
end
puts JSON.pretty_generate(manifest)
