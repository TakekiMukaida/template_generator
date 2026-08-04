# frozen_string_literal: true

require "digest"
require "fileutils"
require "json"

ROOT = File.expand_path("..", __dir__)
VERSION = "2026.08.05.1"
PREDECESSOR_AI = File.join(
  ROOT,
  "templates",
  "normal-01",
  "2026.08.04.1",
  "base_templete.ai",
)
PREDECESSOR_AI_SHA256 =
  "7b5d50b7bcb0bde5d484df9040925fa2277308ebba369773615c27d668603f00"
PIPE_UPDATE_SOURCE_AI = File.join(
  File.expand_path("../residential-flyer", ROOT),
  "storage",
  "blob-assets",
  "equipment-icons",
  "pipe_update.ai",
)
PIPE_UPDATE_SOURCE_AI_SHA256 =
  "0ac531144b9162afb211a02862209d55645272b871bf3aba7deb4b291d824761"
BUILDER = File.join(
  ROOT,
  "scripts",
  "20260805011000_build_normal_01_v309_equipment.jsx",
)
WORK_ROOT = File.join(ROOT, "work", "normal-01-v309-20260805")
VM_BUILD_ROOT = File.join(WORK_ROOT, "vm-build")

def verify_sha256!(path, expected)
  raise "Missing source file: #{path}" unless File.file?(path)

  actual = Digest::SHA256.file(path).hexdigest
  return actual if actual == expected

  raise "SHA-256 mismatch: #{path}: expected=#{expected} actual=#{actual}"
end

def write_json(path, payload)
  File.write(path, JSON.pretty_generate(payload) + "\n")
end

verify_sha256!(PREDECESSOR_AI, PREDECESSOR_AI_SHA256)
verify_sha256!(PIPE_UPDATE_SOURCE_AI, PIPE_UPDATE_SOURCE_AI_SHA256)
raise "Builder is missing: #{BUILDER}" unless File.file?(BUILDER)
raise "VM build directory already exists: #{VM_BUILD_ROOT}" if Dir.exist?(VM_BUILD_ROOT)

input_dir = File.join(VM_BUILD_ROOT, "input")
output_dir = File.join(VM_BUILD_ROOT, "output")
FileUtils.mkdir_p([input_dir, output_dir])
FileUtils.cp(PREDECESSOR_AI, File.join(input_dir, "base_templete.ai"))
FileUtils.cp(PIPE_UPDATE_SOURCE_AI, File.join(input_dir, "pipe_update.ai"))
FileUtils.cp(BUILDER, File.join(VM_BUILD_ROOT, File.basename(BUILDER)))

exchange_component_ids = %w[
  system_kitchen
  unit_bath
  washstand
  toilet
  fittings
  dishwasher
  pipe_update
].freeze
slot_centers = [
  [69.0, -439.5],
  [94.0, -439.5],
  [119.0, -439.5],
  [144.0, -439.5],
  [81.5, -469.5],
  [106.5, -469.5],
  [131.5, -469.5],
].freeze
seven_item_slots = slot_centers.each_with_index.map do |(center_x, center_y), index|
  {
    "name" => format("new_exchange.layout.7.item.%02d", index + 1),
    "center" => { "x" => center_x, "y" => center_y },
    "width" => 24.0,
    "height" => 22.0,
  }
end

config = {
  "version" => VERSION,
  "inputAi" => "input/base_templete.ai",
  "pipeUpdateSourceAi" => "input/pipe_update.ai",
  "outputs" => {
    "baseAi" => "output/base_templete.ai",
    "reviewPdf" => "output/all-selected.pdf",
    "reviewPng" => "output/all-selected.png",
    "emptyPng" => "output/base-empty-output.png",
    "reportJson" => "output/build-report.json",
  },
  "layers" => {
    "library" => "__equipment_library__",
    "slots" => "__equipment_slots__",
    "output" => "__equipment_output__",
  },
  "baseRenderLayer" => "背景",
  "exchangeComponentIds" => exchange_component_ids,
  "compactVariantSuffix" => "__layout_7_compact",
  "compactScalePercent" => 78,
  "pipeUpdateLibraryCenter" => { "x" => 1100.0, "y" => -400.0 },
  "sevenItemSlots" => seven_item_slots,
  "pngScalePercent" => 416.667,
  "captureFailureReport" => true,
}
write_json(File.join(VM_BUILD_ROOT, "build.config.json"), config)

report = {
  "status" => "pass",
  "version" => VERSION,
  "vmBuildRoot" => VM_BUILD_ROOT,
  "predecessorAi" => PREDECESSOR_AI,
  "predecessorAiSha256" => PREDECESSOR_AI_SHA256,
  "pipeUpdateSourceAi" => PIPE_UPDATE_SOURCE_AI,
  "pipeUpdateSourceAiSha256" => PIPE_UPDATE_SOURCE_AI_SHA256,
  "builderSha256" => Digest::SHA256.file(BUILDER).hexdigest,
}
write_json(File.join(WORK_ROOT, "prepare-report.json"), report)
puts JSON.generate(report)
