#!/usr/bin/env ruby
# frozen_string_literal: true

# v2910のsource-authored contract/policyを継承し、v2911 source bundleを固定する。

require "digest"
require "fileutils"
require "json"
require "pathname"

ROOT = Pathname(__dir__).parent
SOURCE_DIR = ROOT.join("templates/gracevista-3/2026.07.29.10")
TARGET_DIR = ROOT.join("templates/gracevista-3/2026.07.29.11")
VERSION = "2026.07.29.11"
AI_SHA = "546dcec467811dc57ef6d901e7ef97dc25bbcf5f5cce2ecad4012772f35601e8"
INPUT_SHA = "b94c5e5615aa0f47967042767b3ce06a6eb9e1e8788bdda2868e825aae15f7a7"
ORIGINAL_SHA = "07df8799f6846b84ccce477c73456fa152b85d59a9890c96b6f3cb300c579005"
OUTPUT_LAYER = "__dynamic_text_detail_output__"

def sha256(path)
  Digest::SHA256.file(path).hexdigest
end

def read_json(path)
  JSON.parse(path.read)
end

def write_json(path, payload)
  path.write("#{JSON.pretty_generate(payload)}\n")
end

abort("target AI SHA mismatch") unless
  TARGET_DIR.join("base_templete.ai").file? &&
    sha256(TARGET_DIR.join("base_templete.ai")) == AI_SHA

%w[
  canonical_render_contract.json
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
  payload = read_json(SOURCE_DIR.join(name))
  payload["version"] = VERSION
  write_json(TARGET_DIR.join(name), payload)
end

gate1 = read_json(SOURCE_DIR.join("gate1.config.json"))
gate1["version"] = VERSION
gate1["textLayerByName"] = {"detail" => OUTPUT_LAYER}
write_json(TARGET_DIR.join("gate1.config.json"), gate1)

provenance = read_json(SOURCE_DIR.join("provenance.json"))
provenance["version"] = VERSION
provenance["failedImmutableVersions"] += [
  {
    "version" => "2026.07.29.10",
    "sha256" => INPUT_SHA,
    "reason" =>
      "Gate3 actual JSX rejected detail replacement area-path creation on the inherited テキスト layer",
  },
]
provenance["sourceCandidate"] = {
  "relativePath" => "templates/gracevista-3/#{VERSION}/base_templete.ai",
  "sha256" => AI_SHA,
  "sizeBytes" => TARGET_DIR.join("base_templete.ai").size,
  "status" => "repaired_saved_closed_reopened_and_output_layer_modifiability_proved",
}
provenance["conversion"] = {
  "mode" =>
    "template_only_life_information_split_and_native_detail_output_layer",
  "sourceSaved" => false,
  "candidateSaveCountForThisVersion" => 1,
  "reopened" => true,
  "canonicalMeaningChanged" => false,
  "sharedRuntimeChanged" => false,
  "detailOutputLayer" => OUTPUT_LAYER,
  "detailFrameContentGeometryOrStyleChanged" => false,
}
provenance["generator"]["branch"] = "codex/gracevista-03-20260729-v2911"
provenance["generator"]["sourceCommit"] = nil
write_json(TARGET_DIR.join("provenance.json"), provenance)

repair = {
  "schemaVersion" => 1,
  "status" => "executed_saved_closed_and_reopened",
  "templateId" => "gracevista-3",
  "version" => VERSION,
  "originalFrozenInput" => provenance.fetch("frozenInput"),
  "failedImmutableVersions" => provenance.fetch("failedImmutableVersions"),
  "immediatePredecessor" => {
    "version" => "2026.07.29.10",
    "sha256" => INPUT_SHA,
  },
  "repair" => {
    "script" =>
      "../../../scripts/20260729185000_repair_gracevista_03_v2911_detail_output_layer.jsx",
    "changeScope" => "detail-area-text-native-output-layer-only",
    "detailTextFrame" => "detail",
    "sourceLayerBefore" => "テキスト",
    "sourceLayerAfter" => OUTPUT_LAYER,
    "outputLayerVisible" => true,
    "outputLayerPrintable" => true,
    "outputLayerLocked" => false,
    "outputLayerModifiabilityProvedBeforeSave" => true,
    "outputLayerModifiabilityProvedAfterReopen" => true,
    "detailContentsChanged" => false,
    "detailGeometryChanged" => false,
    "detailStyleChanged" => false,
    "saveCount" => 1,
    "closedAfterSave" => true,
    "reopenedForVerification" => true,
  },
  "sourceCandidate" => {
    "path" => "base_templete.ai",
    "sha256" => AI_SHA,
    "status" => "repaired_and_reopened",
  },
  "mustPreserve" => {
    "canonicalLogicalFields" => 18,
    "physicalNamedTextFrames" => 14,
    "photoSlots" => 1,
    "planSlots" => 1,
    "equipmentComponents" => 12,
    "equipmentNamedSlots" => 28,
    "artboardCount" => 1,
    "pdfCompatible" => true,
  },
  "runtime" => {
    "commit" => provenance.dig("runtime", "commit"),
    "jsxSha256" => provenance.dig("runtime", "jsxSha256"),
    "changed" => false,
  },
  "releaseReady" => false,
}
write_json(TARGET_DIR.join("source_repair_contract.json"), repair)

TARGET_DIR.join("release-notes.md").write(<<~MARKDOWN)
  # gracevista-3 #{VERSION}

  状態: LOCAL GATE IN PROGRESS / VM DEFERRED / RELEASE BLOCKED

  - failed immutable `2026.07.29.1`〜`2026.07.29.10` を上書きせず、次のsuccessorとして作成しました。
  - current canonical keyを維持した生活情報2 frame / 2 bounds / fixed bullets構造です。
  - sourceと同じglyph scale、double-leading、vertical offset、fixed bullet、300dpi anchor位置を維持しています。
  - pinned actual JSXが`detail`のreplacement area pathを作成できるよう、同frameのみnative visible/printable `#{OUTPUT_LAYER}`へ移しました。contents / geometry / styleは変更していません。
  - `__text_bounds_debug__` と `__plan_bounds_debug__` はhidden / non-printingです。
  - shared runtime、gracevista-02、04〜16、Blob、DB、activation、PROD、goldenは変更していません。
  - Windows VM Gate 4はgracevista-02〜16のlocal Gate 1〜3完了後まで意図的に保留です。
MARKDOWN

manifest = read_json(SOURCE_DIR.join("manifest.json"))
manifest["version"] = VERSION
manifest["sourceVersion"] = "gracevista-3/2026.07.29.10@#{INPUT_SHA}"
manifest["sourceCommit"] = nil
manifest["files"]["base_templete.ai"] = AI_SHA
manifest["sourceAssetProvenance"] = {
  "sourceAi" => "templates/gracevista-3/2026.07.29.10/base_templete.ai",
  "sourceAiSha256" => INPUT_SHA,
  "originalSourceAiSha256" => ORIGINAL_SHA,
  "copyMode" => "immutable-native-detail-output-layer-successor",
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
puts JSON.pretty_generate(manifest)
