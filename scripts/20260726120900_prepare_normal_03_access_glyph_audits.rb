#!/usr/bin/env ruby
# frozen_string_literal: true

require "json"
require "pathname"

ROOT = Pathname(__dir__).parent
JOBS = ROOT / ENV.fetch(
  "NORMAL03_ACCESS_JOBS",
  "work/normal-03-2026.07.26.1-candidate/access-layout-jobs",
)
AUDIT_REVISION = ENV.fetch(
  "NORMAL03_ACCESS_AUDIT_REVISION",
  "station-outline-r3",
)
SOURCE_AI = ENV.fetch(
  "NORMAL03_ACCESS_SOURCE_AI",
  "work/normal-03-2026.07.25.21-candidate/source-bundle/base_templete.ai",
)

def write_json(path, value)
  path.write(JSON.pretty_generate(value) + "\n")
end

job_directories = JOBS.children.select(&:directory?).sort
job_directories.each do |job|
  case_id = job.basename.to_s
  output = job / "output"
  next unless (output / "final_output.ai").file?

  config_path = job / "run-glyph-audit-#{AUDIT_REVISION}.config.json"
  next if config_path.file?

  relative_job = job.relative_path_from(ROOT).to_s
  write_json(
    config_path,
    {
      "jsx" => "scripts/20260726115800_audit_normal_03_access_glyphs.jsx",
      "reportJson" =>
        "#{relative_job}/output/glyph-audit-#{AUDIT_REVISION}-run.json",
      "requireInputUnchanged" => true,
      "jobs" => [
        {
          "id" => "#{case_id}-glyph-audit",
          "sourceAi" => SOURCE_AI,
          "inputAi" => "#{relative_job}/output/final_output.ai",
          "outputAi" =>
            "#{relative_job}/output/glyph-audit-#{AUDIT_REVISION}.json",
          "arguments" => [
            "#{relative_job}/output/final_output.ai",
            "#{relative_job}/output/glyph-audit-#{AUDIT_REVISION}.json",
          ],
        },
      ],
    },
  )
end

puts "prepared glyph audit configs for completed Access jobs"
