#!/usr/bin/env ruby
# frozen_string_literal: true

# normal-03の徒歩・駅名fixtureへ独立した字形監査configを追加する。

require "json"
require "pathname"

ROOT = Pathname(__dir__).parent
VERSION = ENV.fetch("NORMAL03_VERSION")
JOBS = ROOT.join(
  "work",
  "normal-03-#{VERSION}-candidate",
  ENV.fetch("NORMAL03_ACCESS_OUTPUT_VARIANT", "local-layout-jobs"),
)
ACTIVE_AI = ROOT.join(
  "templates",
  "normal-03",
  ENV.fetch("NORMAL03_ACTIVE_VERSION", "2026.07.26.6"),
  "base_templete.ai",
)
FIXTURE_IDS = %w[
  walk-8-station-3
  walk-10-station-4
  walk-12-station-5
  walk-19-station-4
  walk-99-station-5
].freeze

def write_json(path, payload)
  path.write("#{JSON.pretty_generate(payload)}\n")
end

abort("active AI is missing: #{ACTIVE_AI}") unless ACTIVE_AI.file?
FIXTURE_IDS.each do |case_id|
  job = JOBS.join(case_id)
  output = job.join("output")
  input_ai = output.join("final_output.ai")
  output_json = output.join("glyph-audit-station-outline-r3.json")
  report_json = output.join("glyph-audit-station-outline-r3-run.json")
  config_path = job.join("run-glyph-audit-station-outline-r3.config.json")

  abort("fixture output AI is missing: #{input_ai}") unless input_ai.file?
  abort("refusing to overwrite glyph output: #{output_json}") if
    output_json.exist?
  abort("refusing to overwrite glyph report: #{report_json}") if
    report_json.exist?
  abort("refusing to overwrite glyph config: #{config_path}") if
    config_path.exist?

  write_json(
    config_path,
    {
      "jsx" => "scripts/20260726115800_audit_normal_03_access_glyphs.jsx",
      "reportJson" => report_json.relative_path_from(ROOT).to_s,
      "requireInputUnchanged" => true,
      "jobs" => [
        {
          "id" => "#{case_id}-glyph-audit",
          "sourceAi" => ACTIVE_AI.relative_path_from(ROOT).to_s,
          "inputAi" => input_ai.relative_path_from(ROOT).to_s,
          "outputAi" => output_json.relative_path_from(ROOT).to_s,
          "arguments" => [
            input_ai.relative_path_from(ROOT).to_s,
            output_json.relative_path_from(ROOT).to_s,
          ],
        },
      ],
    },
  )
end

puts "normal-03 #{VERSION} Access glyph audits prepared"
puts "fixtures=#{FIXTURE_IDS.length}"
