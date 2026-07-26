#!/usr/bin/env ruby
# frozen_string_literal: true

# AI byte同一の前身exportを再利用し、source policyからstrict derived payloadを組み立てる。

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

VERSION = "2026.07.22.3"
SOURCE_DIR = File.join(ROOT, "templates", "gracevista-01", VERSION)
PREDECESSOR_DIR = File.join(
  RESIDENTIAL_ROOT,
  "storage",
  "blob-assets",
  "templates",
  "gracevista-01",
  "2026.07.22.2",
)
DERIVED_DIR = File.join(
  ROOT,
  "work",
  "gracevista-01-#{VERSION}-candidate",
  "derived",
)
STRICT_PROFILE = "strict-named-contract-v1"
EXPECTED_AI_SHA256 =
  "ca86db899cef08040f3b9b47f001434d758e940eee222d497e048ef05a225b6e"

def read_json(path)
  JSON.parse(File.read(path))
end

def write_json(path, payload)
  File.write(path, "#{JSON.pretty_generate(payload)}\n")
end

def sha256(path)
  Digest::SHA256.file(path).hexdigest
end

abort("refusing to overwrite derived directory: #{DERIVED_DIR}") if
  File.exist?(DERIVED_DIR)
abort("candidate AI SHA mismatch") unless
  sha256(File.join(SOURCE_DIR, "base_templete.ai")) == EXPECTED_AI_SHA256
abort("predecessor AI SHA mismatch") unless
  sha256(File.join(PREDECESSOR_DIR, "base_templete.ai")) ==
    EXPECTED_AI_SHA256

exported_bounds = read_json(
  File.join(PREDECESSOR_DIR, "base_text_bounds.json"),
)
metadata = read_json(
  File.join(PREDECESSOR_DIR, "base_templete_text_frame_metadata.json"),
)
predecessor_adjusted = read_json(
  File.join(PREDECESSOR_DIR, "adjusted_text_bounds.json"),
)
policy = read_json(File.join(SOURCE_DIR, "text_layout_policy.config.json"))
abort("source policy runtime profile mismatch") unless
  policy["runtimeProfile"] == STRICT_PROFILE

adjusted = TemplateAssetBuilder.merge_exported_text_bounds(
  exported_text_bounds: exported_bounds,
  existing_adjusted_text_bounds: predecessor_adjusted,
  layout_policy_config: policy,
)
canonical_order = predecessor_adjusted.fetch("textBounds").map do |entry|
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
adjusted["canonicalRenderContract"] = read_json(
  File.join(SOURCE_DIR, "canonical_render_contract.json"),
)
adjusted["runtimeProfile"] = STRICT_PROFILE

FileUtils.mkdir_p(DERIVED_DIR)
write_json(File.join(DERIVED_DIR, "adjusted_text_bounds.json"), adjusted)
%w[
  base_text_bounds.json
  base_templete_text_frame_metadata.json
  inspection.json
].each do |relative_path|
  FileUtils.cp(
    File.join(PREDECESSOR_DIR, relative_path),
    File.join(DERIVED_DIR, relative_path),
    preserve: true,
  )
end
exporter_provenance = read_json(
  File.join(PREDECESSOR_DIR, "exporter-provenance.json"),
).merge(
  "sourceAiSha256" => EXPECTED_AI_SHA256,
  "sourceVersion" => VERSION,
  "reusedExportReason" =>
    "candidate AI is byte-identical to gracevista-01 2026.07.22.2",
)
write_json(
  File.join(DERIVED_DIR, "exporter-provenance.json"),
  exporter_provenance,
)

puts "gracevista-01 #{VERSION} strict derived payload prepared"
puts "AI SHA-256: #{EXPECTED_AI_SHA256}"
puts "runtime profile: #{adjusted.fetch("runtimeProfile")}"
