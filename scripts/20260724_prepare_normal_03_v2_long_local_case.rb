#!/usr/bin/env ruby
# frozen_string_literal: true

# DEV APIで失敗した長文payloadを、2026.07.24.2候補へそのまま適用するローカルケースを作る。

require "digest"
require "fileutils"
require "json"
require "time"

ROOT = File.expand_path("..", __dir__)
RESIDENTIAL_ROOT = File.expand_path("../residential-flyer", ROOT)
WORK_ROOT = File.join(ROOT, "work", "normal-03-2026.07.24.2-dev-candidate")
SOURCE_CASE = File.join(
  ROOT,
  "work",
  "normal-03-2026.07.24.1-dev-candidate",
  "jobs-local-source-faithful-v3-profile-split22",
  "all-points",
)
OUTPUT_CASE = File.join(
  WORK_ROOT,
  "local-jobs",
  ENV.fetch("NORMAL03_V2_LOCAL_CASE_ID", "long-multiline"),
)
FAILED_JOB = "/tmp/normal03-v1-long-failed-job.json"
SOURCE_AI = File.join(
  ROOT,
  "templates",
  "normal-03",
  "2026.07.24.2",
  "base_templete.ai",
)
DERIVED = File.join(WORK_ROOT, "derived", "adjusted_text_bounds.json")
RUNTIME_JSX = File.join(
  RESIDENTIAL_ROOT,
  "packages",
  "backend",
  "illustrator",
  "dist",
  "inject_content_to_final_output.jsx",
)

def read_json(path)
  JSON.parse(File.read(path))
end

abort("source case is missing: #{SOURCE_CASE}") unless Dir.exist?(SOURCE_CASE)
abort("refusing to overwrite: #{OUTPUT_CASE}") if File.exist?(OUTPUT_CASE)
[FAILED_JOB, SOURCE_AI, DERIVED, RUNTIME_JSX].each do |path|
  abort("missing required file: #{path}") unless File.file?(path)
end

FileUtils.mkdir_p(File.join(OUTPUT_CASE, "input"))
Dir.children(File.join(SOURCE_CASE, "input")).each do |entry|
  next if %w[
    adjusted_text_bounds.json
    adjusted_text_bounds.template.json
    base_templete.ai
    final_templete.ai
  ].include?(entry)

  FileUtils.cp_r(
    File.join(SOURCE_CASE, "input", entry),
    File.join(OUTPUT_CASE, "input", entry),
    preserve: true,
  )
end
FileUtils.cp(
  File.join(SOURCE_CASE, "inject_content_to_final_output.config.json"),
  File.join(OUTPUT_CASE, "inject_content_to_final_output.config.json"),
  preserve: true,
)
FileUtils.cp(RUNTIME_JSX, File.join(OUTPUT_CASE, "inject_content_to_final_output.jsx"))
FileUtils.cp(SOURCE_AI, File.join(OUTPUT_CASE, "input", "base_templete.ai"))
FileUtils.cp(SOURCE_AI, File.join(OUTPUT_CASE, "input", "final_templete.ai"))

job = read_json(FAILED_JOB)
abort("failed job identity mismatch") unless
  job["id"] == "019f930a-4088-7f3f-a154-e9601e8fd72b" &&
  job["status"] == "failed"
payload = job.fetch("request_payload")
derived = read_json(DERIVED)
%w[
  textBounds
  equipmentIconLayoutProfile
  propertyVersionOutlineContract
  canonicalRenderContract
  fixedTextClearanceContract
].each do |key|
  payload[key] = derived.fetch(key)
end
payload["sourceAi"] = SOURCE_AI
payload["generatedAt"] = Time.now.utc.iso8601
payload["normal03V2RegressionSourceJob"] = job.fetch("id")
payload["normal03V2SourceAiSha256"] = Digest::SHA256.file(SOURCE_AI).hexdigest
File.write(
  File.join(OUTPUT_CASE, "input", "adjusted_text_bounds.json"),
  "#{JSON.pretty_generate(payload)}\n",
)
FileUtils.mkdir_p(File.join(OUTPUT_CASE, "output"))

puts "normal-03 v2 long local case prepared: #{OUTPUT_CASE}"
puts "point text length: #{payload.dig("displayTextMap", "point2_point3_display").to_s.length}"
puts "point bound height: #{
  payload.fetch("textBounds").find do |entry|
    entry.fetch("name") == "point2_point3_display"
  end.fetch("height")
}"
