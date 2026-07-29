#!/usr/bin/env ruby
# frozen_string_literal: true

# v294契約を継承し、v295 source bundleのversion/provenance/hashを固定する。

require "digest"
require "fileutils"
require "json"
require "pathname"

ROOT = Pathname(__dir__).parent
VERSION = "2026.07.29.5"
SOURCE_DIR = ROOT.join("templates/gracevista-4/2026.07.29.4")
TARGET_DIR = ROOT.join("templates/gracevista-4", VERSION)
INPUT_SHA = "98e0860e1bd373ab3c18b1f7f6804b3f4902f0c429a9edb851b7789fd129039e"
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

abort("v294 AI SHA mismatch") unless
  sha256(SOURCE_DIR.join("base_templete.ai")) == INPUT_SHA
target_ai = TARGET_DIR.join("base_templete.ai")
abort("v295 AI missing") unless target_ai.file?
target_ai_sha = sha256(target_ai)
abort("sidecars already exist") if TARGET_DIR.join("manifest.json").exist?
v294_hashes = SOURCE_DIR.children.select(&:file?).to_h do |path|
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
    "sha256" => "db97370390a4453657733449376e61bc48ee0e5f71fa08828b4fbd3ca07869a2",
    "reason" => "life name/distance retained bullet blue SpotColor",
  },
  {
    "version" => "2026.07.29.3",
    "sha256" => "ec9406da10921759309af747719135cfb9e8b2ef504747e8c840887bdfe50adb",
    "reason" => "life name inherited bullet 1pt stroke and wrong y anchors",
  },
  {
    "version" => "2026.07.29.4",
    "sha256" => INPUT_SHA,
    "reason" => "life name/distance retained bullet 2.27375pt baseline shift",
  },
]
provenance = read_json(SOURCE_DIR.join("provenance.json"))
provenance["version"] = VERSION
provenance["existingVersionsObserved"] = [
  "2026.07.22.1",
  "2026.07.23.1",
  "2026.07.29.1",
  "2026.07.29.2",
  "2026.07.29.3",
  "2026.07.29.4",
]
provenance["failedImmutableVersions"] = failed_versions
provenance["immediatePredecessor"] = {
  "version" => "2026.07.29.4",
  "sha256" => INPUT_SHA,
}
provenance["sourceCandidate"] = {
  "relativePath" => "templates/gracevista-4/#{VERSION}/base_templete.ai",
  "sha256" => target_ai_sha,
  "sizeBytes" => target_ai.size,
  "status" => "repaired_saved_closed_and_reopened",
}
provenance["conversion"]["mode"] =
  "template_only_bus_exact_key_life_split_source_exact_character_attributes"
provenance["conversion"]["candidateSaveCountForThisVersion"] = 1
provenance["conversion"]["lifeBodyBaselineShiftPt"] = 0
provenance["generator"]["branch"] = "codex/gracevista-04-20260729-v295"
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
    "version" => "2026.07.29.4",
    "sha256" => INPUT_SHA,
  },
  "repair" => {
    "script" => "../../../scripts/20260729230000_repair_gracevista_04_v295_life_baseline.jsx",
    "changeScope" => "life-information-source-body-baseline-shift-only",
    "nameBaselineShiftPt" => 0,
    "distanceBaselineShiftPt" => 0,
    "fixedBulletBaselineShiftPt" => 2.2737500667572,
    "positionChanged" => false,
    "colorChanged" => false,
    "fontSizeChanged" => false,
    "scaleChanged" => false,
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

  - failed immutable `2026.07.29.1`〜`.4`を上書きせず、次の未使用successorとして作成しました。
  - source/candidate read-only auditでbodyのsource baselineShift `0pt`に対し、split frameがbulletの`2.2737500667572pt`を継承していたことを確認しました。
  - `.4`の契約・色・scale・leading・position・boundsを保持し、name/distance baselineShiftだけをsource bodyへ合わせました。
  - source AI、failed `.1`〜`.4`、shared runtime、gracevista-02/03/05〜16、Blob、DB、activation、PROD、goldenは変更していません。
  - Windows VM Gate 4はgracevista-02〜16のlocal Gate 1〜3完了後まで意図的に保留です。
MARKDOWN

manifest = read_json(SOURCE_DIR.join("manifest.json"))
manifest["version"] = VERSION
manifest["sourceVersion"] = "gracevista-4/2026.07.29.4@#{INPUT_SHA}"
manifest["sourceCommit"] = nil
manifest["files"]["base_templete.ai"] = target_ai_sha
manifest["sourceAssetProvenance"] = {
  "sourceAi" => "templates/gracevista-4/2026.07.29.4/base_templete.ai",
  "sourceAiSha256" => INPUT_SHA,
  "originalSourceAiSha256" => ORIGINAL_SHA,
  "copyMode" => "immutable-life-information-source-baseline-successor",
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

v294_hashes.each do |name, expected|
  abort("immutable v294 changed: #{name}") unless
    sha256(SOURCE_DIR.join(name)) == expected
end
puts JSON.pretty_generate(manifest)
