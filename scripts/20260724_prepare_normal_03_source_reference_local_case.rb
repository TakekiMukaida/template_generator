#!/usr/bin/env ruby
# frozen_string_literal: true

# 元ネタと同じ可変文字・写真・図面をstrict candidateへ流し、
# 非表示の管理レイヤーを除く見た目差分を確認する1ケースを準備する。

require "fileutils"
require "json"
require "pathname"

ROOT = File.expand_path("..", __dir__)
WORK_ROOT = File.join(ROOT, "work/normal-03-2026.07.24.1-dev-candidate")
output_job_set = ARGV[0] || "jobs-local-source-reference"
abort("output job set must be a simple directory name") unless
  /\Ajobs-local-source-reference(?:-[a-z0-9-]+)?\z/.match?(output_job_set)

OUTPUT_JOB_ROOT = File.join(WORK_ROOT, output_job_set)
RUNTIME_DIR = File.join(WORK_ROOT, "runtime-current")
BUNDLE_DIR = File.join(WORK_ROOT, "bundle-v4-source-faithful")
SOURCE_AI = File.join(BUNDLE_DIR, "base_templete.ai")
SOURCE_REFERENCE_PROPERTY = File.join(
  ROOT,
  "work/normal-03-2026.07.22.4-reference-parity/jobs/source-reference/job/input/property_input.json",
)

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
abort("source-reference property is missing: #{SOURCE_REFERENCE_PROPERTY}") unless
  File.file?(SOURCE_REFERENCE_PROPERTY)
abort("refusing to overwrite existing job: #{OUTPUT_JOB_ROOT}") if
  Dir.exist?(OUTPUT_JOB_ROOT)

input_dir = File.join(OUTPUT_JOB_ROOT, "input")
FileUtils.mkdir_p(input_dir)
FileUtils.cp(
  File.join(RUNTIME_DIR, "inject_content_to_final_output.jsx"),
  File.join(OUTPUT_JOB_ROOT, "inject_content_to_final_output.jsx"),
  preserve: true,
)
FileUtils.cp(
  File.join(RUNTIME_DIR, "inject_content_to_final_output.config.json"),
  File.join(OUTPUT_JOB_ROOT, "inject_content_to_final_output.config.json"),
  preserve: true,
)
FileUtils.cp(SOURCE_AI, File.join(input_dir, "base_templete.ai"), preserve: true)
FileUtils.cp(SOURCE_AI, File.join(input_dir, "final_templete.ai"), preserve: true)

property = read_json(SOURCE_REFERENCE_PROPERTY)
display_map = property.fetch("displayTextMap")
layout_directives = property.fetch("layoutDirectives", {})
# 過去ランタイム向けの存在しないpoint2 no-opは、strict 14枠契約では
# prepared metadataだけを変えてしまうため除去する。行数条件はそのまま残す。
layout_directives["textBounds"] = {}
layout_directives["linkedObjects"] = {}
property["layoutDirectives"] = layout_directives
join_nonempty(
  display_map,
  "completion_date_and_is_it_done",
  %w[completion_date is_it_done],
  "",
)
join_nonempty(display_map, "route_display", %w[railway line], "")
point_values = [
  display_map.delete("point2").to_s,
  display_map.delete("point3").to_s,
].reject(&:empty?)
display_map["point2_point3_display"] = if point_values.empty?
  display_map["point2_point3_display"].to_s
else
  point_values.join("・")
end
write_json(File.join(input_dir, "property_input.json"), property)

adjusted = read_json(File.join(BUNDLE_DIR, "adjusted_text_bounds.json"))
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
write_json(
  File.join(input_dir, "adjusted_text_bounds.template.json"),
  read_json(File.join(BUNDLE_DIR, "adjusted_text_bounds.json")),
)

source_image_config = read_json(File.join(BUNDLE_DIR, "image_replace.config.json"))
write_json(
  File.join(input_dir, "image_replace.config.json"),
  {
    "embedAfterRelink" => true,
    "fitMode" => "cover",
    "preserveRotation" => true,
    "alignAnchor" => "LEFT_TOP",
    "protectedCandidates" => source_image_config.fetch("protectedCandidates", []),
    "rules" => [],
  },
)

runtime_config_path = File.join(
  OUTPUT_JOB_ROOT,
  "inject_content_to_final_output.config.json",
)
runtime_config = read_json(runtime_config_path)
runtime_config.fetch("planReplace")["enabled"] = false
runtime_config.fetch("bandReplace")["enabled"] = false
runtime_config.fetch("qrReplace")["enabled"] = false
write_json(runtime_config_path, runtime_config)

relative_job_root = Pathname(OUTPUT_JOB_ROOT).relative_path_from(Pathname(ROOT)).to_s
relative_source_ai = Pathname(SOURCE_AI).relative_path_from(Pathname(ROOT)).to_s
report_path = File.join(
  "work/normal-03-2026.07.24.1-dev-candidate/evidence/source-faithful-local-runtime",
  "#{output_job_set}-run-report.json",
)
write_json(
  File.join(OUTPUT_JOB_ROOT, "run.config.json"),
  {
    "jsx" => File.join(relative_job_root, "inject_content_to_final_output.jsx"),
    "reportJson" => report_path,
    "requireInputUnchanged" => false,
    "jobs" => [
      {
        "id" => "source-reference",
        "sourceAi" => relative_source_ai,
        "inputAi" => File.join(relative_job_root, "input/final_templete.ai"),
        "outputAi" => File.join(relative_job_root, "output/final_output.ai"),
        "config" => File.join(
          relative_job_root,
          "inject_content_to_final_output.config.json",
        ),
      },
    ],
  },
)

puts "normal-03 source-reference local job prepared: #{OUTPUT_JOB_ROOT}"
