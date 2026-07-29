#!/usr/bin/env ruby
# frozen_string_literal: true

# v292契約を継承し、v293のsource-authored sidecarだけを生成する。

require "digest"
require "fileutils"
require "json"
require "pathname"

ROOT = Pathname(__dir__).parent
VERSION = ENV.fetch("GRACEVISTA_VERSION", "2026.07.29.6")
SOURCE_VERSION = ENV.fetch("GRACEVISTA_INPUT_VERSION", "2026.07.29.5")
SOURCE_DIR = ROOT.join("templates/gracevista-5", SOURCE_VERSION)
TARGET_DIR = ROOT.join("templates/gracevista-5", VERSION)
INPUT_SHA = ENV.fetch(
  "GRACEVISTA_INPUT_SHA",
  "4345a2c8eab099baa5eefedad85f989763a8956c6cfd390870bca0f8bc59b068",
)
TARGET_SHA = ENV.fetch(
  "GRACEVISTA_AI_SHA",
  "0b1174df20d942396884cfd8a85e78a8299b81e8421505ecac49ab163e93a8c9",
)
ORIGINAL_SHA =
  "cb50d61ad7d2d10c90e23ca4dba05d69a9a46465faff3ae47b94d783df4be83c"
RUNTIME_COMMIT = "1de6fa2cf5ca0d801dbcd871ead2a0d577bc1d38"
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

abort("v292 AI SHA mismatch") unless
  sha256(SOURCE_DIR.join("base_templete.ai")) == INPUT_SHA
target_ai = TARGET_DIR.join("base_templete.ai")
abort("v293 AI SHA mismatch") unless
  target_ai.file? && sha256(target_ai) == TARGET_SHA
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

policy = read_json(TARGET_DIR.join("text_layout_policy.config.json"))
row4 = policy.fetch("items").fetch("additional_selling_point_4")
row4["maxLines"] = 2
row4["allowWrap"] = true
bus_stop = policy.fetch("items").fetch("bus_stop_quoted")
bus_stop["maxLines"] = 2
bus_stop["allowWrap"] = true
write_json(TARGET_DIR.join("text_layout_policy.config.json"), policy)

gate1 = read_json(SOURCE_DIR.join("gate1.config.json"))
gate1["version"] = VERSION
write_json(TARGET_DIR.join("gate1.config.json"), gate1)

failed_versions = [
  {
    "version" => "2026.07.29.1",
    "sha256" =>
      "1460b85814bf3afb978a0dbb16165f719780b86fe6b9517fe68b193d1d9df9e8",
    "reason" =>
      "actual canonical adapter accepted malformed non-object display maps",
  },
  {
    "version" => SOURCE_VERSION,
    "sha256" => INPUT_SHA,
    "reason" =>
      "Gate3 long row4 self-fit failed; all-equipment probe also found " \
      "all_wallpaper/flooring collision",
  },
  {
    "version" => "2026.07.29.3",
    "sha256" =>
      "be99722bebac18ea744183a6f1d9a202a350da2bd779e987dcc9559388793d2c",
    "reason" =>
      "source-authored sidecar builder failed before Gate1; partial bundle frozen",
  },
  {
    "version" => "2026.07.29.4",
    "sha256" =>
      "f5d0f6e82773e46fae6c192fdcf95a6d33667481379164e881b5b090aa356df9",
    "reason" =>
      "Gate3 bus-long failed physical self-fit for bus_stop_quoted",
  },
  {
    "version" => "2026.07.29.5",
    "sha256" =>
      "4345a2c8eab099baa5eefedad85f989763a8956c6cfd390870bca0f8bc59b068",
    "reason" =>
      "Gate3 equipment repeat failed flooring region containment in single slot",
  },
]
provenance = read_json(SOURCE_DIR.join("provenance.json"))
provenance["version"] = VERSION
provenance["existingVersionsObserved"] = [
  "2026.07.22.1",
  "2026.07.29.1",
  "2026.07.29.2",
  "2026.07.29.3",
  "2026.07.29.4",
  "2026.07.29.5",
]
provenance["failedImmutableVersions"] = failed_versions
provenance["immediatePredecessor"] = {
  "version" => SOURCE_VERSION,
  "sha256" => INPUT_SHA,
}
provenance["sourceCandidate"] = {
  "relativePath" => "templates/gracevista-5/#{VERSION}/base_templete.ai",
  "sha256" => TARGET_SHA,
  "sizeBytes" => target_ai.size,
  "status" => "template_repair_saved_closed_and_reopened",
}
provenance["conversion"]["mode"] =
  "move_single_new_replace_slot_up_one_point"
provenance["conversion"]["candidateSaveCountForThisVersion"] = 1
provenance["conversion"]["sharedRuntimeChanged"] = false
provenance["runtime"]["commit"] = RUNTIME_COMMIT
provenance["runtime"]["jsxSha256"] = RUNTIME_JSX_SHA
provenance["runtime"]["change"] = "none for v293"
provenance["generator"]["sourceCommit"] = nil
write_json(TARGET_DIR.join("provenance.json"), provenance)

repair = {
  "schemaVersion" => 1,
  "status" => "executed_saved_closed_and_reopened",
  "templateId" => "gracevista-5",
  "version" => VERSION,
  "originalFrozenInput" => provenance.fetch("frozenInput"),
  "failedImmutableVersions" => failed_versions,
  "immediatePredecessor" => {
    "version" => SOURCE_VERSION,
    "sha256" => INPUT_SHA,
  },
  "repair" => {
    "script" =>
      "../../../scripts/20260729235000_repair_gracevista_04_v297_slots.jsx",
    "changeScope" => [
      "move exact hidden new_replace.layout.1.item.01 center y from -359 to -358",
    ],
    "intentionalAiContentChange" => true,
    "saveCount" => 1,
    "closedAfterSave" => true,
    "reopenedForVerification" => true,
  },
  "sourceCandidate" => {
    "path" => "base_templete.ai",
    "sha256" => TARGET_SHA,
    "status" => "saved_closed_and_reopened",
  },
  "mustPreserve" => {
    "canonicalLogicalFields" => 18,
    "physicalNamedTextFrames" => 18,
    "photoSlots" => 1,
    "planSlots" => 1,
    "equipmentComponents" => 13,
    "equipmentNamedSlots" => 35,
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
  # gracevista-5 #{VERSION}

  状態: LOCAL GATE IN PROGRESS / VM DEFERRED / RELEASE BLOCKED

  - failed immutable `2026.07.29.1`〜`.5`を上書きせず、全保存領域で未使用の`.6`として作成しました。
  - `.5`の実機REDに対し、hidden new_replace.layout.1.item.01だけを上へ1pt移動しました。
  - `.5`で修正済みのbus/row4 2行policyとhidden layout.2 2-slot分離を継承します。
  - runtime、template capability、visible source artwork、canonical値の意味は変更していません。
  - source-authored bundleにVM由来derived/evidenceは含めていません。
  - gracevista-02〜04/06〜16、Blob、DB、activation、PROD、golden、pushは変更していません。
  - Windows VM Gate 4はgracevista-02〜16のlocal Gate 1〜3完了後まで保留です。
MARKDOWN

manifest = read_json(SOURCE_DIR.join("manifest.json"))
manifest["version"] = VERSION
manifest["sourceVersion"] = "gracevista-5/#{SOURCE_VERSION}@#{INPUT_SHA}"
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
  "sourceAi" =>
    "templates/gracevista-5/#{SOURCE_VERSION}/base_templete.ai",
  "sourceAiSha256" => INPUT_SHA,
  "originalSourceAiSha256" => ORIGINAL_SHA,
  "copyMode" => "immutable-template-repair-save-once-successor",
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
