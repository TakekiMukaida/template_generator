#!/usr/bin/env ruby
# frozen_string_literal: true

# v2912のAIをbyte不変で継承し、generic runtime修正pinだけを持つimmutable successorを作る。

require "digest"
require "fileutils"
require "json"
require "pathname"

ROOT = Pathname(__dir__).parent
SOURCE_DIR = ROOT.join("templates/gracevista-3/2026.07.29.12")
TARGET_DIR = ROOT.join("templates/gracevista-3/2026.07.29.13")
VERSION = "2026.07.29.13"
AI_SHA = "0c2c1249015dbae9ce05884c03902728902bf64435311fdd6fc6f80b70725abd"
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

abort("source AI SHA mismatch") unless
  SOURCE_DIR.join("base_templete.ai").file? &&
    sha256(SOURCE_DIR.join("base_templete.ai")) == AI_SHA
abort("refusing to reuse planned version: #{TARGET_DIR}") if TARGET_DIR.exist?

FileUtils.mkdir_p(TARGET_DIR)
%w[
  base_templete.ai
  canonical_render_contract.json
  equipment_slot_contract.json
  fixed_equipment_layer_contract.json
  gate1.config.json
  image_layer_contract.json
  image_replace.config.json
  text_layout_policy.config.json
  thumbnail.jpg
].each do |name|
  FileUtils.cp(SOURCE_DIR.join(name), TARGET_DIR.join(name), preserve: true)
end

provenance = read_json(SOURCE_DIR.join("provenance.json"))
provenance["version"] = VERSION
provenance["failedImmutableVersions"] += [
  {
    "version" => "2026.07.29.12",
    "sha256" => AI_SHA,
    "reason" =>
      "actual Gate3 malformed equipmentSelection proved a generic shared-runtime fail-open defect; source AI passed and remains byte-identical",
  },
]
provenance["sourceCandidate"] = {
  "relativePath" => "templates/gracevista-3/#{VERSION}/base_templete.ai",
  "sha256" => AI_SHA,
  "sizeBytes" => TARGET_DIR.join("base_templete.ai").size,
  "status" =>
    "byte_identical_runtime_pin_successor_reopened_source_sha_inherited",
}
provenance["conversion"]["mode"] =
  "byte_identical_runtime_pin_successor_after_generic_fail_closed_fix"
provenance["conversion"]["candidateSaveCountForThisVersion"] = 0
provenance["conversion"]["sharedRuntimeChanged"] = true
provenance["conversion"]["sourceAiByteIdenticalToImmediatePredecessor"] = true
provenance["generator"]["branch"] = "codex/gracevista-03-20260729-v2913"
provenance["generator"]["sourceCommit"] = nil
provenance["runtime"] = {
  "repository" => "residential-flyer",
  "branch" => "codex/gracevista-runtime-capabilities-20260729",
  "commit" => RUNTIME_COMMIT,
  "jsxSha256" => RUNTIME_JSX_SHA,
  "changed" => true,
  "changeScope" =>
    "generic equipmentSelection boolean-map fail-closed validation",
  "templateBranchOrPositionFallbackAdded" => false,
}
write_json(TARGET_DIR.join("provenance.json"), provenance)

repair = read_json(SOURCE_DIR.join("source_repair_contract.json"))
repair["version"] = VERSION
repair["status"] = "byte_identical_runtime_pin_successor"
repair["failedImmutableVersions"] = provenance.fetch("failedImmutableVersions")
repair["immediatePredecessor"] = {
  "version" => "2026.07.29.12",
  "sha256" => AI_SHA,
}
repair["repair"] = {
  "script" =>
    "../../../scripts/20260729203500_build_gracevista_03_v2913_runtime_pin_successor.rb",
  "changeScope" => "runtime-pin-metadata-only",
  "sourceAiByteIdentical" => true,
  "sourceAiSaved" => false,
  "saveCount" => 0,
  "inheritedReopenedVerification" => true,
  "genericRuntimeDefect" =>
    "equipmentSelection accepted non-object values as an empty map",
}
repair["sourceCandidate"] = {
  "path" => "base_templete.ai",
  "sha256" => AI_SHA,
  "status" => "byte_identical_runtime_pin_successor",
}
repair["runtime"] = {
  "commit" => RUNTIME_COMMIT,
  "jsxSha256" => RUNTIME_JSX_SHA,
  "changed" => true,
  "generic" => true,
}
write_json(TARGET_DIR.join("source_repair_contract.json"), repair)

TARGET_DIR.join("release-notes.md").write(<<~MARKDOWN)
  # gracevista-3 #{VERSION}

  状態: LOCAL GATE IN PROGRESS / VM DEFERRED / RELEASE BLOCKED

  - failed immutable `2026.07.29.1`〜`2026.07.29.12` を上書きせず、次のsuccessorとして作成しました。
  - AIは`2026.07.29.12`とbyte-identicalです。生活情報2 frame / 2 bounds、native detail output、equipment slot gapをそのまま継承します。
  - actual Gate3で、文字列の`equipmentSelection`が空選択として成功するgeneric shared-runtime defectをRED保存しました。
  - runtime `#{RUNTIME_COMMIT}` は`equipmentSelection`をboolean mapに限定し、string / array / null / non-booleanをhard errorにします。template分岐と位置fallbackは追加していません。
  - runtime変更後にgracevista-02 v297 long、normal-03 2026.07.28.2 strict、demo-standard 2026.07.20.6 pre-profileをprocess-freshで回帰します。
  - gracevista-02、04〜16、Blob、DB、activation、PROD、goldenは変更しません。
  - Windows VM Gate 4はgracevista-02〜16のlocal Gate 1〜3完了後まで意図的に保留です。
MARKDOWN

manifest = read_json(SOURCE_DIR.join("manifest.json"))
manifest["version"] = VERSION
manifest["sourceVersion"] = "gracevista-3/2026.07.29.12@#{AI_SHA}"
manifest["sourceCommit"] = nil
manifest["runtimeCommit"] = RUNTIME_COMMIT
manifest["runtimeJsxSha256"] = RUNTIME_JSX_SHA
manifest["files"]["base_templete.ai"] = AI_SHA
manifest["sourceAssetProvenance"] = {
  "sourceAi" => "templates/gracevista-3/2026.07.29.12/base_templete.ai",
  "sourceAiSha256" => AI_SHA,
  "originalSourceAiSha256" =>
    provenance.dig("frozenInput", "sha256"),
  "copyMode" => "immutable-byte-identical-runtime-pin-successor",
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

abort("target AI changed") unless
  sha256(TARGET_DIR.join("base_templete.ai")) == AI_SHA
puts JSON.pretty_generate(manifest)
