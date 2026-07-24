#!/usr/bin/env ruby
# frozen_string_literal: true

# source-faithful candidateを変更せず、strict source AIのまま
# 実物件系の通常・point3空・point2/point3空fixtureを準備する。

require "fileutils"
require "json"
require "pathname"

ROOT = File.expand_path("..", __dir__)
WORK_ROOT = File.join(ROOT, "work/normal-03-2026.07.24.1-dev-candidate")
SOURCE_JOBS_ROOT = File.join(WORK_ROOT, "jobs-local-diagnostic-v2")
output_job_set = ARGV[0] || "jobs-local-source-faithful-v3"
abort("output job set must be a simple directory name") unless
  /\Ajobs-local-source-faithful-v3(?:-[a-z0-9-]+)?\z/.match?(output_job_set)
OUTPUT_JOBS_ROOT = File.join(WORK_ROOT, output_job_set)
RUNTIME_DIR = File.join(WORK_ROOT, "runtime-current")
BUNDLE_DIR = File.join(WORK_ROOT, "bundle-v4-source-faithful")
SOURCE_AI = File.join(BUNDLE_DIR, "base_templete.ai")

CASES = %w[all-points point3-empty point2-point3-empty].freeze

def read_json(path)
  JSON.parse(File.read(path))
end

def write_json(path, payload)
  File.write(path, JSON.pretty_generate(payload) + "\n")
end

def join_nonempty(display_map, target, sources, separator)
  values = sources.map { |source| display_map.delete(source).to_s }.reject(&:empty?)
  display_map[target] = values.join(separator)
end

abort("strict source AI is missing: #{SOURCE_AI}") unless File.file?(SOURCE_AI)
abort("refusing to overwrite existing jobs: #{OUTPUT_JOBS_ROOT}") if
  Dir.exist?(OUTPUT_JOBS_ROOT)

template_adjusted = read_json(File.join(BUNDLE_DIR, "adjusted_text_bounds.json"))

CASES.each do |case_name|
  source_job = File.join(SOURCE_JOBS_ROOT, case_name)
  destination_job = File.join(OUTPUT_JOBS_ROOT, case_name)
  input_dir = File.join(destination_job, "input")
  FileUtils.mkdir_p(input_dir)

  FileUtils.cp_r("#{File.join(source_job, "input")}/.", input_dir, preserve: true)
  FileUtils.cp(
    File.join(RUNTIME_DIR, "inject_content_to_final_output.jsx"),
    File.join(destination_job, "inject_content_to_final_output.jsx"),
    preserve: true,
  )
  FileUtils.cp(
    File.join(RUNTIME_DIR, "inject_content_to_final_output.config.json"),
    File.join(destination_job, "inject_content_to_final_output.config.json"),
    preserve: true,
  )
  FileUtils.cp(SOURCE_AI, File.join(input_dir, "base_templete.ai"), preserve: true)
  FileUtils.cp(SOURCE_AI, File.join(input_dir, "final_templete.ai"), preserve: true)
  runtime_image_config_path = File.join(input_dir, "image_replace.config.json")
  runtime_image_config = read_json(runtime_image_config_path)
  source_image_config = read_json(File.join(BUNDLE_DIR, "image_replace.config.json"))
  runtime_image_config["protectedCandidates"] = source_image_config.fetch(
    "protectedCandidates",
    [],
  )
  write_json(runtime_image_config_path, runtime_image_config)

  property_path = File.join(input_dir, "property_input.json")
  property = read_json(property_path)
  display_map = property.fetch("displayTextMap")
  join_nonempty(
    display_map,
    "completion_date_and_is_it_done",
    %w[completion_date is_it_done],
    "",
  )
  join_nonempty(display_map, "route_display", %w[railway line], "")
  write_json(property_path, property)

  adjusted = JSON.parse(JSON.generate(template_adjusted))
  %w[
    displayTextMap
    displayRunsMap
    layoutDirectives
    runtimeCapabilities
    propertyVersionOutlineContract
    equipmentSelection
    equipmentIconMeta
  ].each do |key|
    adjusted[key] = property[key] if property.key?(key)
  end
  write_json(File.join(input_dir, "adjusted_text_bounds.json"), adjusted)
  write_json(File.join(input_dir, "adjusted_text_bounds.template.json"), template_adjusted)
end

relative_output_root = Pathname(OUTPUT_JOBS_ROOT).relative_path_from(Pathname(ROOT)).to_s
relative_source_ai = Pathname(SOURCE_AI).relative_path_from(Pathname(ROOT)).to_s
run_report = File.join(
  "work/normal-03-2026.07.24.1-dev-candidate/evidence/source-faithful-local-runtime",
  "#{output_job_set}-run-report.json",
)
write_json(
  File.join(OUTPUT_JOBS_ROOT, "run-all.config.json"),
  {
    "jsx" => File.join(relative_output_root, "all-points/inject_content_to_final_output.jsx"),
    "reportJson" => run_report,
    "requireInputUnchanged" => false,
    "settleBetweenJobsMs" => 1_500,
    "jobs" => CASES.map do |case_name|
      case_root = File.join(relative_output_root, case_name)
      {
        "id" => case_name,
        "jsx" => File.join(case_root, "inject_content_to_final_output.jsx"),
        "sourceAi" => relative_source_ai,
        "inputAi" => File.join(case_root, "input/final_templete.ai"),
        "outputAi" => File.join(case_root, "output/final_output.ai"),
        "config" => File.join(case_root, "inject_content_to_final_output.config.json"),
      }
    end,
  },
)

puts "normal-03 source-faithful local jobs prepared: #{OUTPUT_JOBS_ROOT}"
CASES.each { |case_name| puts "- #{case_name}" }
