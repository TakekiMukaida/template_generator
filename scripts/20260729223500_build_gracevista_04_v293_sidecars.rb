#!/usr/bin/env ruby
# frozen_string_literal: true

# v292契約を継承し、v293 source bundleのversion/provenance/hashを固定する。

require "digest"
require "fileutils"
require "json"
require "pathname"

ROOT = Pathname(__dir__).parent
VERSION = "2026.07.29.3"
SOURCE_DIR = ROOT.join("templates/gracevista-4/2026.07.29.2")
TARGET_DIR = ROOT.join("templates/gracevista-4", VERSION)
INPUT_SHA = "db97370390a4453657733449376e61bc48ee0e5f71fa08828b4fbd3ca07869a2"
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

abort("v292 AI SHA mismatch") unless sha256(SOURCE_DIR.join("base_templete.ai")) == INPUT_SHA
target_ai = TARGET_DIR.join("base_templete.ai")
abort("v293 AI missing") unless target_ai.file?
target_ai_sha = sha256(target_ai)
abort("sidecars already exist") if TARGET_DIR.join("manifest.json").exist?
v292_hashes = SOURCE_DIR.children.select(&:file?).to_h do |path|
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

failed_versions = [
  {
    "version" => "2026.07.29.1",
    "sha256" => "ecc8286a76e081dd48f02aadccd71d0c21a887903fd504fccea4f11c6b37a97b",
    "reason" => "life name/distance inherited source bullet 50% H/V scale",
  },
  {
    "version" => "2026.07.29.2",
    "sha256" => INPUT_SHA,
    "reason" => "life name/distance retained source bullet blue SpotColor instead of body K90",
  },
]
provenance = read_json(SOURCE_DIR.join("provenance.json"))
provenance["version"] = VERSION
provenance["existingVersionsObserved"] = [
  "2026.07.22.1",
  "2026.07.23.1",
  "2026.07.29.1",
  "2026.07.29.2",
]
provenance["failedImmutableVersions"] = failed_versions
provenance["immediatePredecessor"] = {
  "version" => "2026.07.29.2",
  "sha256" => INPUT_SHA,
}
provenance["sourceCandidate"] = {
  "relativePath" => "templates/gracevista-4/#{VERSION}/base_templete.ai",
  "sha256" => target_ai_sha,
  "sizeBytes" => target_ai.size,
  "status" => "repaired_saved_closed_and_reopened",
}
provenance["conversion"]["mode"] =
  "template_only_bus_exact_key_life_split_source_body_scale_anchor_and_color_match"
provenance["conversion"]["candidateSaveCountForThisVersion"] = 1
provenance["conversion"]["lifeBodySpotColor"] = "C=0 M=0 Y=0 K=90"
provenance["generator"]["branch"] = "codex/gracevista-04-20260729-v293"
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
    "version" => "2026.07.29.2",
    "sha256" => INPUT_SHA,
  },
  "repair" => {
    "script" => "../../../scripts/20260729222500_repair_gracevista_04_v293_life_color.jsx",
    "changeScope" => "life-information-body-source-spot-color-only",
    "nameFillSpot" => "C=0 M=0 Y=0 K=90",
    "nameStrokeSpot" => "C=0 M=0 Y=0 K=90",
    "distanceFillSpot" => "C=0 M=0 Y=0 K=90",
    "distanceStroke" => "NoColor",
    "fixedBulletSpotPreserved" => "R=162 G=109 B=93",
    "fontSizeChanged" => false,
    "scaleChanged" => false,
    "leadingChanged" => false,
    "positionChanged" => false,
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

  - failed immutable `2026.07.29.1`と`.2`を上書きせず、次の未使用successorとして作成しました。
  - source character auditでname/distance bodyのfill/strokeを`C=0 M=0 Y=0 K=90`、bulletを`R=162 G=109 B=93`と確認しました。
  - `.2`のscale/anchor/leading/boundsを保持し、name/distanceのcolorだけをsource bodyへ合わせました。
  - source AI、failed `.1/.2`、shared runtime、gracevista-02/03/05〜16、Blob、DB、activation、PROD、goldenは変更していません。
  - Windows VM Gate 4はgracevista-02〜16のlocal Gate 1〜3完了後まで意図的に保留です。
MARKDOWN

manifest = read_json(SOURCE_DIR.join("manifest.json"))
manifest["version"] = VERSION
manifest["sourceVersion"] = "gracevista-4/2026.07.29.2@#{INPUT_SHA}"
manifest["sourceCommit"] = nil
manifest["files"]["base_templete.ai"] = target_ai_sha
manifest["sourceAssetProvenance"] = {
  "sourceAi" => "templates/gracevista-4/2026.07.29.2/base_templete.ai",
  "sourceAiSha256" => INPUT_SHA,
  "originalSourceAiSha256" => ORIGINAL_SHA,
  "copyMode" => "immutable-life-information-source-color-successor",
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

v292_hashes.each do |name, expected|
  abort("immutable v292 changed: #{name}") unless
    sha256(SOURCE_DIR.join(name)) == expected
end
puts JSON.pretty_generate(manifest)
