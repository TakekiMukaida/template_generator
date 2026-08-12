#!/usr/bin/env ruby
# frozen_string_literal: true

# Gate 1 exporterとsource contractを結合し、指定versionのderived bundleを作る。

require "digest"
require "fileutils"
require "json"
require "pathname"

ROOT = Pathname(__dir__).parent
RUNTIME_ROOT = Pathname(
  ENV.fetch(
    "GRACEVISTA_RUNTIME_ROOT",
    "/Users/takekimukaida/Documents/Internship/AITech/auto-flyer/residential-flyer",
  ),
).expand_path
require RUNTIME_ROOT.join("scripts/vm_test/lib/template_asset_builder")

VERSION = ENV.fetch("GRACEVISTA_VERSION", "2026.08.12.14")
RUNTIME_COMMIT = "ef16f5be6364b99e034e8ac9c6bcc10ab1844b56"
EXPORTER_SHA256 =
  "15829b6ef7ea048ecf140bfb28019f63f708495692ad6ab18166d1d4c512932a"
SOURCE = ROOT.join("templates/gracevista-3", VERSION)
WORK = ROOT.join("work/gracevista-3-#{VERSION}-candidate")
EXPORT = WORK.join("evidence/gate1/derived/export")
DERIVED = WORK.join("derived")
AI_SHA256 = JSON.parse(SOURCE.join("manifest.json").read)
  .dig("files", "base_templete.ai")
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
  sha256(SOURCE.join("base_templete.ai")) == AI_SHA256
abort("runtime commit mismatch") unless
  `git -C #{RUNTIME_ROOT} rev-parse HEAD`.strip == RUNTIME_COMMIT
TARGET_FILES.each do |relative_path|
  path = DERIVED.join(relative_path)
  abort("refusing to overwrite derived file: #{path}") if path.exist?
end

exported_bounds = read_json(EXPORT.join("base_text_bounds.json"))
metadata = read_json(EXPORT.join("base_templete_text_frame_metadata.json"))
policy = read_json(SOURCE.join("text_layout_policy.config.json"))
contract = read_json(SOURCE.join("canonical_render_contract.json"))
fixed_equipment = read_json(SOURCE.join("fixed_equipment_layer_contract.json"))
image_replace = read_json(SOURCE.join("image_replace.config.json"))
names = exported_bounds.fetch("textBounds").map { |entry| entry.fetch("name") }
expected_names = contract.dig("physicalRenderTargets", "textFrames")
abort("expected unique exported text bounds") unless
  names.sort == expected_names.sort && names.uniq.length == names.length
abort("strict profile missing") unless
  policy.fetch("runtimeProfile") == "strict-named-contract-v1"

adjusted = TemplateAssetBuilder.merge_exported_text_bounds(
  exported_text_bounds: exported_bounds,
  existing_adjusted_text_bounds: nil,
  layout_policy_config: policy,
)
adjusted["canonicalRenderContract"] = contract
adjusted["fixedEquipmentLayoutProfile"] = fixed_equipment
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

write_json(DERIVED.join("base_text_bounds.json"), exported_bounds)
write_json(DERIVED.join("base_templete_text_frame_metadata.json"), metadata)
write_json(DERIVED.join("adjusted_text_bounds.json"), adjusted)
write_json(DERIVED.join("inspection.json"), inspection)
write_json(DERIVED.join("exporter-provenance.json"), exporter_provenance)
write_json(DERIVED.join("image_replace.config.json"), image_replace)

puts JSON.pretty_generate(
  "status" => "pass",
  "version" => VERSION,
  "sourceAiSha256" => AI_SHA256,
  "textBoundCount" => names.length,
  "runtimeProfile" => adjusted.fetch("runtimeProfile"),
  "derivedDirectory" => DERIVED.to_s,
)
