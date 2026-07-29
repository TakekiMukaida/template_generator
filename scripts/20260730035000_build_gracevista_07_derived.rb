#!/usr/bin/env ruby
# frozen_string_literal: true

# Gate 1 exportをstrict source contractと結合し、Gate用derived bundleを作る。

require "digest"
require "fileutils"
require "json"
require "pathname"
require "shellwords"

ROOT = Pathname(__dir__).parent
RUNTIME_ROOT = Pathname(
  "/Users/takekimukaida/.codex/worktrees/" \
    "gracevista-runtime-capabilities-20260729/residential-flyer",
)
require RUNTIME_ROOT.join("scripts/vm_test/lib/template_asset_builder").to_s

VERSION = ENV.fetch("GRACEVISTA_VERSION", "2026.07.30.1")
AI_SHA256 = ENV.fetch("GRACEVISTA_AI_SHA")
RUNTIME_COMMIT = "1de6fa2cf5ca0d801dbcd871ead2a0d577bc1d38"
EXPORTER_SHA256 =
  "8a01159d03ecdce8fc0d87576a5553f7030f418194f698a8c1ecc781f1d4e935"
SOURCE_DIR = Pathname(
  ENV.fetch(
    "GRACEVISTA_SOURCE_DIR",
    ROOT.join("templates/gracevista-7", VERSION).to_s,
  ),
)
WORK_DIR = Pathname(
  ENV.fetch(
    "GRACEVISTA_WORK_DIR",
    ROOT.join("work/gracevista-7-#{VERSION}-candidate").to_s,
  ),
)
DERIVED_DIR = WORK_DIR.join("derived")
EXPORT_DIR = WORK_DIR.join("evidence/gate1/derived/export")
TARGET_FILES = %w[
  adjusted_text_bounds.json
  base_templete_text_frame_metadata.json
  base_text_bounds.json
  exporter-provenance.json
  image_replace.config.json
  inspection.json
].freeze

def read_json(path)
  JSON.parse(path.read)
end

def write_json(path, payload)
  FileUtils.mkdir_p(path.dirname)
  path.write("#{JSON.pretty_generate(payload)}\n")
end

def sha256(path)
  Digest::SHA256.file(path).hexdigest
end

abort("candidate AI SHA mismatch") unless
  sha256(SOURCE_DIR.join("base_templete.ai")) == AI_SHA256
runtime_head = `git -C #{RUNTIME_ROOT.to_s.shellescape} rev-parse HEAD`.strip
abort("runtime commit mismatch") unless runtime_head == RUNTIME_COMMIT
TARGET_FILES.each do |relative_path|
  path = DERIVED_DIR.join(relative_path)
  abort("refusing to overwrite derived file: #{path}") if path.exist?
end

exported_bounds = read_json(EXPORT_DIR.join("base_text_bounds.json"))
metadata = read_json(
  EXPORT_DIR.join("base_templete_text_frame_metadata.json"),
)
policy = read_json(SOURCE_DIR.join("text_layout_policy.config.json"))
contract = read_json(SOURCE_DIR.join("canonical_render_contract.json"))
equipment = read_json(SOURCE_DIR.join("equipment_slot_contract.json"))
image_replace = read_json(SOURCE_DIR.join("image_replace.config.json"))
names = exported_bounds.fetch("textBounds").map { |entry| entry.fetch("name") }
abort("expected 17 unique exported text bounds") unless
  names.length == 17 && names.uniq.length == 17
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
  "capabilities" => %w[
    exact-name-required
    duplicate-detection
    nested-layer-detection
    style-source-frame-required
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

write_json(DERIVED_DIR.join("base_text_bounds.json"), exported_bounds)
write_json(
  DERIVED_DIR.join("base_templete_text_frame_metadata.json"),
  metadata,
)
write_json(DERIVED_DIR.join("adjusted_text_bounds.json"), adjusted)
write_json(DERIVED_DIR.join("inspection.json"), inspection)
write_json(DERIVED_DIR.join("exporter-provenance.json"), exporter_provenance)
write_json(DERIVED_DIR.join("image_replace.config.json"), image_replace)
puts JSON.pretty_generate(
  "status" => "pass",
  "version" => VERSION,
  "aiSha256" => AI_SHA256,
  "textBoundCount" => names.length,
  "runtimeCommit" => RUNTIME_COMMIT,
)
