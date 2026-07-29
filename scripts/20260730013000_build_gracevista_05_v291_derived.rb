#!/usr/bin/env ruby
# frozen_string_literal: true

# Local Illustrator exportをstrict source contractと結合し、Gate用derived bundleを作る。

require "digest"
require "fileutils"
require "json"
require "shellwords"

ROOT = File.expand_path("..", __dir__)
RUNTIME_ROOT =
  "/Users/takekimukaida/.codex/worktrees/" \
    "gracevista-runtime-capabilities-20260729/residential-flyer"
require File.join(
  RUNTIME_ROOT,
  "scripts",
  "vm_test",
  "lib",
  "template_asset_builder",
)

VERSION = ENV.fetch("GRACEVISTA_VERSION", "2026.07.29.2")
AI_SHA256 = ENV.fetch(
  "GRACEVISTA_AI_SHA",
  "1693c3de53e075c90208c9f9da7ac62de53eccd01e625276d6d38b2980e39a30",
)
RUNTIME_COMMIT = "1de6fa2cf5ca0d801dbcd871ead2a0d577bc1d38"
EXPORTER_SHA256 = "8a01159d03ecdce8fc0d87576a5553f7030f418194f698a8c1ecc781f1d4e935"
SOURCE_DIR = File.join(ROOT, "templates", "gracevista-5", VERSION)
WORK_DIR = File.join(ROOT, "work", "gracevista-5-#{VERSION}-candidate")
DERIVED_DIR = File.join(WORK_DIR, "derived")
EXPORT_DIR = File.join(WORK_DIR, "evidence", "gate1", "derived", "export")
TARGET_FILES = %w[
  adjusted_text_bounds.json
  base_templete_text_frame_metadata.json
  base_text_bounds.json
  exporter-provenance.json
  image_replace.config.json
  inspection.json
].freeze

def read_json(path)
  JSON.parse(File.read(path))
end

def write_json(path, payload)
  FileUtils.mkdir_p(File.dirname(path))
  File.write(path, "#{JSON.pretty_generate(payload)}\n")
end

def sha256(path)
  Digest::SHA256.file(path).hexdigest
end

abort("candidate AI SHA mismatch") unless
  sha256(File.join(SOURCE_DIR, "base_templete.ai")) == AI_SHA256
abort("runtime commit mismatch") unless
  `git -C #{RUNTIME_ROOT.shellescape} rev-parse HEAD`.strip == RUNTIME_COMMIT
TARGET_FILES.each do |relative_path|
  path = File.join(DERIVED_DIR, relative_path)
  abort("refusing to overwrite derived file: #{path}") if File.exist?(path)
end

exported_bounds = read_json(File.join(EXPORT_DIR, "base_text_bounds.json"))
metadata = read_json(
  File.join(EXPORT_DIR, "base_templete_text_frame_metadata.json"),
)
policy = read_json(File.join(SOURCE_DIR, "text_layout_policy.config.json"))
contract = read_json(File.join(SOURCE_DIR, "canonical_render_contract.json"))
equipment = read_json(File.join(SOURCE_DIR, "equipment_slot_contract.json"))
image_replace = read_json(File.join(SOURCE_DIR, "image_replace.config.json"))
names = exported_bounds.fetch("textBounds").map { |entry| entry.fetch("name") }
abort("expected 18 unique exported text bounds") unless
  names.length == 18 && names.uniq.length == 18
abort("unexpected unmatched styles") unless
  exported_bounds.fetch("unmatchedStyleNames", []).empty?
abort("unexpected skipped items") unless
  exported_bounds.fetch("skippedItems", []).empty?
abort("strict profile missing") unless
  policy.fetch("runtimeProfile") == "strict-named-contract-v1"
abort("contract/bounds mismatch") unless
  names.sort == contract.dig("physicalRenderTargets", "textFrames").sort

adjusted = TemplateAssetBuilder.merge_exported_text_bounds(
  exported_text_bounds: exported_bounds,
  existing_adjusted_text_bounds: nil,
  layout_policy_config: policy,
)
adjusted["equipmentIconLayoutProfile"] = equipment
adjusted["canonicalRenderContract"] = contract
adjusted["runtimeProfile"] = policy.fetch("runtimeProfile")
adjusted["sourceAiSha256"] = AI_SHA256
adjusted["runtimeCommit"] = RUNTIME_COMMIT

exporter_provenance = {
  "schemaVersion" => 1,
  "sourceVersion" => VERSION,
  "sourceAiSha256" => AI_SHA256,
  "runtimeCommit" => RUNTIME_COMMIT,
  "exporterProfile" => "named-contract-v2",
  "exporterSha256" => EXPORTER_SHA256,
  "matchingMethod" => "exact-named-text-frame-and-bound",
  "capabilities" => [
    "exact-name-required",
    "duplicate-detection",
    "nested-layer-detection",
    "style-source-frame-required",
  ],
  "localIllustratorExport" => true,
  "windowsVmUsed" => false,
}
inspection = TemplateAssetBuilder.build_static_inspection(
  exported_text_bounds: adjusted,
  exported_metadata: metadata,
  exporter_provenance: exporter_provenance,
)
inspection["sourceAiSha256"] = AI_SHA256
inspection["runtimeProfile"] = adjusted.fetch("runtimeProfile")

write_json(File.join(DERIVED_DIR, "base_text_bounds.json"), exported_bounds)
write_json(
  File.join(DERIVED_DIR, "base_templete_text_frame_metadata.json"),
  metadata,
)
write_json(File.join(DERIVED_DIR, "adjusted_text_bounds.json"), adjusted)
write_json(File.join(DERIVED_DIR, "inspection.json"), inspection)
write_json(File.join(DERIVED_DIR, "exporter-provenance.json"), exporter_provenance)
write_json(File.join(DERIVED_DIR, "image_replace.config.json"), image_replace)

puts "gracevista-5 #{VERSION} local derived bundle prepared"
puts "AI SHA-256: #{AI_SHA256}"
puts "text bounds: #{names.length}"
puts "runtime profile: #{adjusted.fetch('runtimeProfile')}"
