#!/usr/bin/env ruby
# frozen_string_literal: true

# v297 contract/policyをbyte継承し、v2910 source bundleのversion/provenance/hashを固定する。

require "digest"
require "fileutils"
require "json"
require "pathname"

ROOT = Pathname(__dir__).parent
SOURCE_DIR = ROOT.join("templates/gracevista-3/2026.07.29.7")
TARGET_DIR = ROOT.join("templates/gracevista-3/2026.07.29.10")
VERSION = "2026.07.29.10"
AI_SHA = "b94c5e5615aa0f47967042767b3ce06a6eb9e1e8788bdda2868e825aae15f7a7"
INPUT_SHA = "cbb6369045e293bf6a0f20152d36099ac3fea89b4b6856527c9d1c5c4326000f"
ORIGINAL_SHA = "07df8799f6846b84ccce477c73456fa152b85d59a9890c96b6f3cb300c579005"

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
  equipment_slot_contract.json
  fixed_equipment_layer_contract.json
  image_layer_contract.json
  image_replace.config.json
  text_layout_policy.config.json
  thumbnail.jpg
].each do |name|
  FileUtils.cp(SOURCE_DIR.join(name), TARGET_DIR.join(name), preserve: true)
end

gate1 = read_json(SOURCE_DIR.join("gate1.config.json"))
gate1["version"] = VERSION
write_json(TARGET_DIR.join("gate1.config.json"), gate1)

provenance = read_json(SOURCE_DIR.join("provenance.json"))
provenance["version"] = VERSION
provenance["failedImmutableVersions"] += [
  {
    "version" => "2026.07.29.7",
    "sha256" => "1195d51f51943749d87dbe5e11082567d2c3c76e1b8c3fba9dbc48a56c208ba4",
    "reason" => "Gate1 visual comparison rejected residual split-frame anchor offsets",
  },
  {
    "version" => "2026.07.29.8",
    "sha256" => "c0eb1c9a304aa6088def9cdddf4b827600e69cb5f812b996abe97b0649479235",
    "reason" => "300dpi residual vertical offset remained after first positional correction",
  },
  {
    "version" => "2026.07.29.9",
    "sha256" => INPUT_SHA,
    "reason" => "300dpi per-frame horizontal residual remained",
  },
]
provenance["sourceCandidate"] = {
  "relativePath" => "templates/gracevista-3/#{VERSION}/base_templete.ai",
  "sha256" => AI_SHA,
  "sizeBytes" => TARGET_DIR.join("base_templete.ai").size,
  "status" => "repaired_saved_closed_and_reopened",
}
provenance["conversion"]["mode"] =
  "template_only_physical_life_information_split_hidden_debug_layers_source_scale_and_anchor_match"
provenance["generator"]["branch"] = "codex/gracevista-03-20260729-v2910"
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
    "version" => "2026.07.29.9",
    "sha256" => INPUT_SHA,
  },
  "repair" => {
    "script" => "../../../scripts/20260729173500_repair_gracevista_03_v298_life_positions.jsx",
    "changeScope" => "life-information-per-frame-horizontal-residual-only",
    "translationPt" => {
      "life_information_bullets_fixed" => [0.0, 0.0],
      "life_information_name" => [-0.72, 0.0],
      "life_information_distance" => [0.24, 0.0],
    },
    "glyphSizeChanged" => false,
    "linePitchChanged" => false,
    "boundsChanged" => false,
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

  - failed immutable `2026.07.29.1`〜`2026.07.29.9` を上書きせず、次のsuccessorとして作成しました。
  - current canonical keyを維持した生活情報2 frame / 2 bounds / fixed bullets構造です。
  - sourceと同じglyph scale、double-leading、vertical offset、fixed bullet、300dpi anchor位置へ合わせました。
  - `__text_bounds_debug__` と `__plan_bounds_debug__` はhidden / non-printingです。
  - shared runtime、gracevista-02、04〜16、Blob、DB、activation、PROD、goldenは変更していません。
  - Windows VM Gate 4はgracevista-02〜16のlocal Gate 1〜3完了後まで意図的に保留です。
MARKDOWN

manifest = read_json(SOURCE_DIR.join("manifest.json"))
manifest["version"] = VERSION
manifest["sourceVersion"] = "gracevista-3/2026.07.29.9@#{INPUT_SHA}"
manifest["sourceCommit"] = nil
manifest["files"]["base_templete.ai"] = AI_SHA
manifest["sourceAssetProvenance"] = {
  "sourceAi" => "templates/gracevista-3/2026.07.29.9/base_templete.ai",
  "sourceAiSha256" => INPUT_SHA,
  "originalSourceAiSha256" => ORIGINAL_SHA,
  "copyMode" => "immutable-life-information-reference-match-successor",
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
