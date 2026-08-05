# frozen_string_literal: true

require "digest"
require "fileutils"
require "json"
require "pathname"

ROOT = Pathname.new(__dir__).join("..").expand_path
VERSION = "2026.08.05.3"
PREDECESSOR_VERSION = "2026.08.05.1"
PREDECESSOR_AI_SHA256 =
  "e9395702f4165b5d2b047e5b45f1eb4c5f120ac175457a688c72daaf14282a5e"
WORK_ROOT = ROOT.join("work/normal-01-v311-20260805")
VM_BUILD_ROOT = WORK_ROOT.join("vm-build")
PREDECESSOR_AI = WORK_ROOT.join(
  "predecessor-source",
  PREDECESSOR_VERSION,
  "base_templete.ai",
)
BUILDER = ROOT.join(
  "scripts/20260805224500_build_normal_01_v311_equipment_safe_area.jsx",
)
RESIZE_COMPONENT_IDS = %w[
  system_kitchen
  unit_bath
  washstand
  toilet
  fittings
  dishwasher
  pipe_update
].freeze
COMPACT_COMPONENT_NAMES = %w[
  system_kitchen
  unit_bath
  washstand
  toilet
  fittings
  dishwasher
  pipe_update
].map { |component_id| "#{component_id}__layout_7_compact" }.freeze

def verify_sha256!(path, expected_sha256)
  actual_sha256 = Digest::SHA256.file(path).hexdigest
  return if actual_sha256 == expected_sha256

  raise "SHA-256 mismatch: #{path}: #{actual_sha256}"
end

def write_json(path, payload)
  File.write(path, "#{JSON.pretty_generate(payload)}\n")
end

raise "Predecessor AI is missing: #{PREDECESSOR_AI}" unless PREDECESSOR_AI.file?
verify_sha256!(PREDECESSOR_AI, PREDECESSOR_AI_SHA256)
raise "Builder is missing: #{BUILDER}" unless BUILDER.file?
raise "VM build directory already exists: #{VM_BUILD_ROOT}" if VM_BUILD_ROOT.exist?

input_directory = VM_BUILD_ROOT.join("input")
output_directory = VM_BUILD_ROOT.join("output")
FileUtils.mkdir_p([input_directory, output_directory])
FileUtils.cp(PREDECESSOR_AI, input_directory.join("base_templete.ai"))
FileUtils.cp(BUILDER, VM_BUILD_ROOT.join(BUILDER.basename))

config = {
  "version" => VERSION,
  "inputAi" => "input/base_templete.ai",
  "outputs" => {
    "baseAi" => "output/base_templete.ai",
    "emptyPng" => "output/base-empty-output.png",
    "reportJson" => "output/build-report.json",
  },
  "layers" => {
    "library" => "__equipment_library__",
    "slots" => "__equipment_slots__",
    "output" => "__equipment_output__",
  },
  "resizeComponentIds" => RESIZE_COMPONENT_IDS,
  "untouchedComponentNames" => COMPACT_COMPONENT_NAMES,
  "scalePercent" => 90.0,
  "pngScalePercent" => 416.667,
}
write_json(VM_BUILD_ROOT.join("build.config.json"), config)

puts JSON.pretty_generate(
  "status" => "prepared",
  "version" => VERSION,
  "predecessorVersion" => PREDECESSOR_VERSION,
  "predecessorAiSha256" => PREDECESSOR_AI_SHA256,
  "vmBuildRoot" => VM_BUILD_ROOT.to_s,
  "entry" => BUILDER.basename.to_s,
  "resizeComponentIds" => RESIZE_COMPONENT_IDS,
  "untouchedComponentNames" => config.fetch("untouchedComponentNames"),
)
