#!/usr/bin/env ruby
# frozen_string_literal: true

# normal-03 2026.07.27.1のAccess fixture結果を集約する。

require "digest"
require "json"
require "pathname"

ROOT = Pathname(__dir__).parent
VERSION = ENV.fetch("NORMAL03_VERSION", "2026.07.27.1")
CANDIDATE = ROOT / "work/normal-03-#{VERSION}-candidate"
JOBS = CANDIDATE / ENV.fetch(
  "NORMAL03_ACCESS_OUTPUT_VARIANT",
  "local-layout-jobs-r2",
)
EVIDENCE = CANDIDATE / "evidence/source-parity-recovery"
REPORT = EVIDENCE / "access-fixture-report.json"
SOURCE_AI = ROOT / "templates/normal-03/2026.07.26.6/base_templete.ai"
SOURCE_AI_SHA256 =
  "1a81e5b50266865e4b57e2f833a5aca4d1469527e3ee9b3689684f55f8182ad0"
CANDIDATE_AI = ROOT /
  "templates/normal-03/#{VERSION}/base_templete.ai"
CANDIDATE_AI_SHA256 =
  "97eb6cb45eaba8477d06d24be0f6d1a059fc972ebe7638b3bf8b5f896d1f6589"
FIXTURE_IDS = %w[
  walk-8-station-3
  walk-10-station-4
  walk-12-station-5
  walk-19-station-4
  walk-99-station-5
].freeze

def read_json(path)
  JSON.parse(path.read)
end

def relative(path)
  path.relative_path_from(ROOT).to_s
end

def runtime_lines(output, marker)
  (output / "inject_content_to_final_output.log")
    .read
    .split(/\r\n?|\n/)
    .grep(marker)
end

abort("source AI changed") unless
  Digest::SHA256.file(SOURCE_AI).hexdigest == SOURCE_AI_SHA256
abort("candidate AI changed") unless
  Digest::SHA256.file(CANDIDATE_AI).hexdigest == CANDIDATE_AI_SHA256

warnings = []
errors = []
fallbacks = []
overflows = []
fixtures = FIXTURE_IDS.map do |case_id|
  output = JOBS / case_id / "output"
  glyphs = read_json(output / "glyph-audit-station-outline-r3.json")
  adjusted = read_json(output / "adjusted_text_bounds.json")
  run_report = read_json(
    output / "glyph-audit-station-outline-r3-run.json",
  )
  walking_time = adjusted.fetch("items").fetch("walking_time")
  station_name = adjusted.fetch("items").fetch("station_name")
  walking_glyphs = glyphs.fetch("walkingTime")
  station_glyphs = glyphs.fetch("stationName")

  warnings.concat(
    runtime_lines(output, /\[WARN\]/).map { |line| "#{case_id}: #{line}" },
  )
  errors.concat(
    runtime_lines(output, /\[ERROR\]/).map { |line| "#{case_id}: #{line}" },
  )
  fallbacks.concat(
    runtime_lines(output, /\[FALLBACK\]/i).map do |line|
      "#{case_id}: #{line}"
    end,
  )
  unless walking_time.fetch("fits") && station_name.fetch("fits")
    overflows << {
      "id" => case_id,
      "walkingTimeFits" => walking_time.fetch("fits"),
      "stationNameFits" => station_name.fetch("fits"),
    }
  end
  glyph_job = run_report.fetch("jobs").fetch(0)
  abort("glyph source changed: #{case_id}") unless
    glyph_job.fetch("sourceSha256Before") == SOURCE_AI_SHA256 &&
      glyph_job.fetch("sourceSha256After") == SOURCE_AI_SHA256 &&
      glyph_job.fetch("inputChanged") == false

  {
    "id" => case_id,
    "walkingTime" => {
      "finalText" => walking_time.fetch("finalText"),
      "fits" => walking_time.fetch("fits"),
      "fontSize" => walking_time.fetch("fontSize"),
      "numericBounds" => walking_glyphs.fetch("numericBounds"),
      "suffixBounds" => walking_glyphs.fetch("suffixBounds"),
      "numericSuffixBottomDelta" =>
        walking_glyphs.fetch("numericSuffixBottomDelta"),
      "staticWalkPrefixCount" =>
        walking_glyphs.fetch("staticWalkPrefixCount"),
      "staticWalkSuffixCount" =>
        walking_glyphs.fetch("staticWalkSuffixCount"),
    },
    "stationName" => {
      "finalText" => station_name.fetch("finalText"),
      "fits" => station_name.fetch("fits"),
      "fontSize" => station_name.fetch("fontSize"),
      "characterCount" => station_glyphs.fetch("characterCount"),
      "opticalBottom" => station_glyphs.fetch("opticalBottom"),
    },
    "pdf" => relative(output / "final_output.pdf"),
    "accessCrop300Dpi" => relative(
      EVIDENCE / case_id / "access-300dpi.png",
    ),
  }
end

source_optical_bottom = fixtures
  .find { |fixture| fixture.fetch("id") == "walk-8-station-3" }
  .dig("stationName", "opticalBottom")
station_failures = fixtures.filter_map do |fixture|
  actual = fixture.dig("stationName", "opticalBottom")
  delta = actual - source_optical_bottom
  next if delta.abs <= 0.4

  {
    "id" => fixture.fetch("id"),
    "sourceOpticalBottom" => source_optical_bottom,
    "actualOpticalBottom" => actual,
    "deltaPt" => delta,
  }
end

status = [
  warnings,
  errors,
  fallbacks,
  overflows,
  station_failures,
].all?(&:empty?) ? "pass" : "fail"
REPORT.write(
  "#{JSON.pretty_generate(
    "status" => status,
    "version" => VERSION,
    "candidateAiSha256" => CANDIDATE_AI_SHA256,
    "sourceAiSha256" => SOURCE_AI_SHA256,
    "sourceAiUnchanged" => true,
    "fixtures" => fixtures,
    "warnings" => warnings,
    "errors" => errors,
    "fallbacks" => fallbacks,
    "overflows" => overflows,
    "stationOpticalAlignmentFailures" => station_failures,
  )}\n",
)

puts "normal-03 #{VERSION} Access fixture report status=#{status}"
puts "fixtures=#{fixtures.length}"
