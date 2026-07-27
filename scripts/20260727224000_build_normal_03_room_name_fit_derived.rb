#!/usr/bin/env ruby
# frozen_string_literal: true

# byte同一AIの監査結果を継承し、指定版のpolicyでstrict derivedを再構築する。

require "digest"
require "fileutils"
require "json"

ROOT = File.expand_path("..", __dir__)
RESIDENTIAL_ROOT = File.expand_path("../residential-flyer", ROOT)
require File.join(
  RESIDENTIAL_ROOT,
  "scripts",
  "vm_test",
  "lib",
  "template_asset_builder",
)

PREDECESSOR_VERSION = ENV.fetch(
  "NORMAL03_PREDECESSOR_VERSION",
  "2026.07.27.1",
)
VERSION = ENV.fetch("NORMAL03_VERSION", "2026.07.27.2")
SOURCE_DIR = File.join(ROOT, "templates", "normal-03", VERSION)
PREDECESSOR_DERIVED = File.join(
  ROOT,
  "work",
  "normal-03-#{PREDECESSOR_VERSION}-candidate",
  "derived",
)
DERIVED_DIR = File.join(
  ROOT,
  "work",
  "normal-03-#{VERSION}-candidate",
  "derived",
)
EXPECTED_AI_SHA256 =
  "97eb6cb45eaba8477d06d24be0f6d1a059fc972ebe7638b3bf8b5f896d1f6589"
STRICT_PROFILE = "strict-named-contract-v1"

def read_json(path)
  JSON.parse(File.read(path))
end

def write_json(path, payload)
  File.write(path, "#{JSON.pretty_generate(payload)}\n")
end

def sha256(path)
  Digest::SHA256.file(path).hexdigest
end

base_ai = File.join(SOURCE_DIR, "base_templete.ai")
base_bounds_path = File.join(DERIVED_DIR, "base_text_bounds.json")
metadata_path = File.join(
  DERIVED_DIR,
  "base_templete_text_frame_metadata.json",
)
predecessor_adjusted_path = File.join(
  PREDECESSOR_DERIVED,
  "adjusted_text_bounds.json",
)
policy_path = File.join(SOURCE_DIR, "text_layout_policy.config.json")
[
  base_ai,
  base_bounds_path,
  metadata_path,
  predecessor_adjusted_path,
  policy_path,
].each do |path|
  abort("missing required file: #{path}") unless File.file?(path)
end
abort("candidate AI SHA-256 mismatch") unless
  sha256(base_ai) == EXPECTED_AI_SHA256
abort("derived directory is missing: #{DERIVED_DIR}") unless
  File.directory?(DERIVED_DIR)
abort("refusing to overwrite adjusted bounds") if
  File.exist?(File.join(DERIVED_DIR, "adjusted_text_bounds.json"))
guard = read_json(File.join(DERIVED_DIR, "run-static-exports.report.json"))
abort("static export guard failed") unless
  guard["status"] == "pass" &&
    guard.fetch("jobs").all? do |job|
      job["status"] == "pass" &&
        job["inputChanged"] == false &&
        job["openDocumentsBefore"] == 0 &&
        job["openDocumentsAfter"] == 0 &&
        job["sourceSha256Before"] == job["sourceSha256After"] &&
        job["inputSha256Before"] == job["inputSha256After"]
    end

exported_bounds = read_json(base_bounds_path)
metadata = read_json(metadata_path)
policy = read_json(policy_path)
predecessor = read_json(predecessor_adjusted_path)
adjusted = TemplateAssetBuilder.merge_exported_text_bounds(
  exported_text_bounds: exported_bounds,
  existing_adjusted_text_bounds: predecessor,
  layout_policy_config: policy,
)
canonical_order = predecessor.fetch("textBounds").map do |entry|
  entry.fetch("name")
end
adjusted_by_name = adjusted.fetch("textBounds").to_h do |entry|
  [entry.fetch("name"), entry]
end
abort("canonical text-bound identity mismatch") unless
  adjusted_by_name.keys.sort == canonical_order.sort
adjusted["textBounds"] = canonical_order.map do |name|
  adjusted_by_name.fetch(name)
end
adjusted["equipmentIconLayoutProfile"] = read_json(
  File.join(SOURCE_DIR, "equipment_slot_contract.json"),
)
adjusted["propertyVersionOutlineContract"] = read_json(
  File.join(SOURCE_DIR, "property_version_slot_contract.json"),
)
adjusted["canonicalRenderContract"] = read_json(
  File.join(SOURCE_DIR, "canonical_render_contract.json"),
)
adjusted["fixedTextClearanceContract"] = read_json(
  File.join(SOURCE_DIR, "fixed_text_clearance_contract.json"),
)
adjusted["runtimeProfile"] = STRICT_PROFILE
write_json(File.join(DERIVED_DIR, "adjusted_text_bounds.json"), adjusted)

exporter_provenance = {
  "schemaVersion" => 1,
  "executionEnvironment" => "local-macos-illustrator",
  "illustratorVersion" => "30.4.0",
  "sourceAiSha256" => EXPECTED_AI_SHA256,
  "sourceAiPath" => base_ai,
  "exportTextBoundsSource" => "scripts/export_text_bounds.jsx",
  "exportTextBoundsSha256" =>
    sha256(File.join(ROOT, "scripts", "export_text_bounds.jsx")),
  "exportTextFrameMetadataSource" =>
    "scripts/export_text_frame_metadata.jsx",
  "exportTextFrameMetadataSha256" =>
    sha256(File.join(ROOT, "scripts", "export_text_frame_metadata.jsx")),
  "openDocumentCountAfterExport" => 0,
  "runtimeProfile" => STRICT_PROFILE,
}
write_json(
  File.join(DERIVED_DIR, "exporter-provenance.json"),
  exporter_provenance,
)
inspection = TemplateAssetBuilder.build_static_inspection(
  exported_text_bounds: adjusted,
  exported_metadata: metadata,
  exporter_provenance: exporter_provenance,
)
image_layer_contract = read_json(
  File.join(SOURCE_DIR, "image_layer_contract.json"),
)
inspection["photoSlots"] = image_layer_contract.fetch("slots").map do |slot|
  slot.fetch("key")
end.sort
physical_text_frames = adjusted
  .fetch("canonicalRenderContract")
  .fetch("physicalRenderTargets")
  .fetch("textFrames")
inspection["textFrames"] = inspection.fetch("textFrames").select do |entry|
  physical_text_frames.include?(entry.fetch("targetName"))
end
write_json(File.join(DERIVED_DIR, "inspection.json"), inspection)

puts "normal-03 #{VERSION} strict derived payload prepared"
puts "AI SHA-256: #{EXPECTED_AI_SHA256}"
puts "runtime profile: #{STRICT_PROFILE}"
