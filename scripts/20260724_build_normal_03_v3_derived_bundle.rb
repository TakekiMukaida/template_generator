#!/usr/bin/env ruby
# frozen_string_literal: true

# normal-03 2026.07.24.3の凍結AIから派生bounds/inspectionを組み立てる。

require "digest"
require "json"

ROOT = File.expand_path("..", __dir__)
RESIDENTIAL_ROOT = File.expand_path("../residential-flyer", ROOT)
require File.join(RESIDENTIAL_ROOT, "scripts/vm_test/lib/template_asset_builder")

VERSION = "2026.07.24.3"
SOURCE_DIR = File.join(ROOT, "templates", "normal-03", VERSION)
WORK_ROOT = File.join(ROOT, "work", "normal-03-2026.07.24.3-candidate")
DERIVED_DIR = File.join(WORK_ROOT, "derived")
PREDECESSOR_DERIVED = File.join(
  ROOT,
  "work",
  "normal-03-2026.07.24.2-dev-candidate",
  "dev-bundle-final",
  "adjusted_text_bounds.json",
)
EXPECTED_AI_SHA256 =
  "708bd07f5248d107d47fc9f1355d2f093d31dfc239716ded9fea16452a2c4738"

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
base_bounds = File.join(DERIVED_DIR, "base_text_bounds.json")
metadata_path = File.join(DERIVED_DIR, "base_templete_text_frame_metadata.json")
policy_path = File.join(SOURCE_DIR, "text_layout_policy.config.json")
[
  base_ai,
  base_bounds,
  metadata_path,
  policy_path,
  PREDECESSOR_DERIVED,
].each do |path|
  abort("missing required file: #{path}") unless File.file?(path)
end
abort("unexpected base AI SHA-256") unless sha256(base_ai) == EXPECTED_AI_SHA256

exported_bounds = read_json(base_bounds)
metadata = read_json(metadata_path)
policy = read_json(policy_path)
predecessor = read_json(PREDECESSOR_DERIVED)
adjusted = TemplateAssetBuilder.merge_exported_text_bounds(
  exported_text_bounds: exported_bounds,
  existing_adjusted_text_bounds: predecessor,
  layout_policy_config: policy,
)
canonical_order = predecessor.fetch("textBounds").map { |entry| entry.fetch("name") }
adjusted_by_name = adjusted.fetch("textBounds").to_h do |entry|
  [entry.fetch("name"), entry]
end
unless adjusted_by_name.keys.sort == canonical_order.sort
  abort(
    "text-bound identity mismatch: expected=#{canonical_order.sort.inspect} " \
    "actual=#{adjusted_by_name.keys.sort.inspect}",
  )
end
adjusted["textBounds"] = canonical_order.map { |name| adjusted_by_name.fetch(name) }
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
adjusted["runtimeProfile"] = predecessor.fetch("runtimeProfile")

point_bound = adjusted.fetch("textBounds").find do |entry|
  entry["name"] == "point2_point3_display"
end
abort("point2_point3_display bound is missing") unless point_bound
abort("point2_point3_display height is insufficient") unless
  point_bound.fetch("height") >= 20
point_policy = point_bound.fetch("layoutPolicy")
abort("point2_point3_display is not AREATEXT") unless
  point_policy["textType"] == "TextType.AREATEXT"
abort("point2_point3_display is not two-line") unless
  point_policy["allowWrap"] == true && point_policy["maxLines"] == 2
abort("point2_point3_display must use TOP alignment") unless
  point_policy["verticalAlign"] == "TOP"
abort("point2_point3_display logical top mismatch") unless
  (point_bound.fetch("top") - (-397.3)).abs <= 0.01
abort("point2_point3_display leading mismatch") unless
  (point_bound.fetch("leading") - 12.5).abs <= 0.01
point_highlights = adjusted
  .fetch("fixedTextClearanceContract")
  .fetch("pointHighlights")
abort("point highlight band clearance is insufficient") unless
  point_highlights.fetch("minimumBandClearancePt") >= 1.25
expected_background_names = %w[
  fixed_point1_background
  fixed_point2_point3_background
]
actual_background_names = point_highlights.fetch("items").map do |entry|
  entry.fetch("fixedBackgroundName")
end
abort("point highlight background contract mismatch") unless
  actual_background_names == expected_background_names

adjusted_path = File.join(DERIVED_DIR, "adjusted_text_bounds.json")
write_json(adjusted_path, adjusted)
write_json(
  File.join(DERIVED_DIR, "exporter-provenance.json"),
  {
    "schemaVersion" => 1,
    "executionEnvironment" => "local-macos-illustrator",
    "illustratorVersion" => "30.4.0",
    "sourceAiSha256" => sha256(base_ai),
    "sourceAiPath" => base_ai,
    "exportTextBoundsSource" => "scripts/export_text_bounds.jsx",
    "exportTextBoundsSha256" => sha256(
      File.join(ROOT, "scripts", "export_text_bounds.jsx"),
    ),
    "exportTextFrameMetadataSource" => "scripts/export_text_frame_metadata.jsx",
    "exportTextFrameMetadataSha256" => sha256(
      File.join(ROOT, "scripts", "export_text_frame_metadata.jsx"),
    ),
    "openDocumentCountAfterExport" => 0,
  },
)

inspection = TemplateAssetBuilder.build_static_inspection(
  exported_text_bounds: adjusted,
  exported_metadata: metadata,
  exporter_provenance: read_json(
    File.join(DERIVED_DIR, "exporter-provenance.json"),
  ),
)
image_layer_contract = read_json(File.join(SOURCE_DIR, "image_layer_contract.json"))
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

puts "normal-03 #{VERSION} derived bundle prepared"
puts "base AI SHA-256: #{sha256(base_ai)}"
puts "point2/point3 bounds: #{point_bound.fetch("width")}x#{point_bound.fetch("height")}pt"
