#!/usr/bin/env ruby
# frozen_string_literal: true

require "digest"
require "json"
require "pathname"

ROOT = Pathname(__dir__).parent
VERSION = ENV.fetch("NORMAL03_VERSION", "2026.07.26.1")
CANDIDATE = ROOT / "work/normal-03-#{VERSION}-candidate"
JOBS = CANDIDATE / ENV.fetch(
  "NORMAL03_ACCESS_OUTPUT_VARIANT",
  "access-layout-jobs",
)
EVIDENCE = CANDIDATE / "evidence/access-layout"
GLYPH_AUDIT_REVISION = "station-outline-r3"
REPORT = EVIDENCE / "fixture-report-#{GLYPH_AUDIT_REVISION}.json"
SOURCE_BUNDLE = ROOT / ENV.fetch(
  "NORMAL03_SOURCE_BUNDLE",
  "work/normal-03-#{VERSION}-candidate/source-bundle",
)
SOURCE_SHA256 = ENV.fetch(
  "NORMAL03_ACCESS_SOURCE_SHA256",
  "11f5ff08c70252171cbd1e1d48513977fb389db2ece239d709d80bf136be4846",
)
STATION_OPTICAL_BOTTOM_TOLERANCE_PT = ENV.fetch(
  "NORMAL03_STATION_OPTICAL_BOTTOM_TOLERANCE_PT",
  "0.4",
).to_f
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

def access_overflow(item)
  return {} if item["fits"] == true && item["warning"].nil?

  item
    .dig("validation", "overflow")
    .to_h
    .slice("left", "top", "right", "bottom")
    .select { |_key, value| value.to_f.abs > 0.001 }
end

warnings = []
errors = []
fallbacks = []
overflows = []
fixtures = FIXTURE_IDS.map do |case_id|
  job = JOBS / case_id
  output = job / "output"
  glyphs = read_json(
    output / "glyph-audit-#{GLYPH_AUDIT_REVISION}.json",
  )
  adjusted = read_json(output / "adjusted_text_bounds.json")
  run_report = read_json(output / "guarded-run-report.json").fetch("jobs").first
  walking_item = adjusted.fetch("items").fetch("walking_time")
  station_item = adjusted.fetch("items").fetch("station_name")
  walking_glyphs = glyphs.fetch("walkingTime")
  station_glyphs = glyphs.fetch("stationName")
  log_lines = (output / "inject_content_to_final_output.log")
    .read
    .split(/\r\n?|\n/)

  warnings.concat(
    log_lines.grep(/\[WARN\]/).map { |line| "#{case_id}: #{line}" },
  )
  errors.concat(
    log_lines.grep(/\[ERROR\]/).map { |line| "#{case_id}: #{line}" },
  )
  fallbacks.concat(
    log_lines.grep(/\[FALLBACK\]/i).map { |line| "#{case_id}: #{line}" },
  )
  numeric_bounds = walking_glyphs.fetch("numericBounds").merge(
    "left" => walking_glyphs.dig("framePosition", "x"),
  )
  {
    "walking_time" => walking_item,
    "station_name" => station_item,
  }.each do |name, item|
    overflow = access_overflow(item)
    overflows << {"id" => case_id, "target" => name, "overflow" => overflow} unless
      overflow.empty?
  end

  raise "source SHA mismatch: #{case_id}" unless
    run_report.fetch("sourceSha256Before") == SOURCE_SHA256 &&
      run_report.fetch("sourceSha256After") == SOURCE_SHA256

  {
    "id" => case_id,
    "walkingTime" => {
      "finalText" => walking_item.fetch("finalText"),
      "fits" => walking_item.fetch("fits"),
      "fontSize" => walking_item.fetch("fontSize"),
      "numericBounds" => numeric_bounds,
      "numericInkBounds" => walking_glyphs.fetch("numericBounds"),
      "suffixBounds" => walking_glyphs.fetch("suffixBounds"),
      "numericSuffixBottomDelta" =>
        walking_glyphs.fetch("numericSuffixBottomDelta"),
      "staticWalkPrefixCount" =>
        walking_glyphs.fetch("staticWalkPrefixCount"),
      "staticWalkSuffixCount" =>
        walking_glyphs.fetch("staticWalkSuffixCount"),
    },
    "stationName" => {
      "finalText" => station_item.fetch("finalText"),
      "characterCount" => station_glyphs.fetch("characterCount"),
      "fits" => station_item.fetch("fits"),
      "fontSize" => station_item.fetch("fontSize"),
      "measurementMode" => station_glyphs.fetch("measurementMode"),
      "inkBounds" => station_glyphs.fetch("inkBounds"),
      "opticalBottom" => station_glyphs.fetch("opticalBottom"),
    },
    "pdf" => relative(output / "final_output.pdf"),
    "accessCrop300Dpi" => relative(EVIDENCE / case_id / "access-300dpi.png"),
  }
end

source_station_bottom = fixtures
  .find { |fixture| fixture.fetch("id") == "walk-8-station-3" }
  .fetch("stationName")
  .fetch("opticalBottom")
station_optical_alignment_failures = fixtures.filter_map do |fixture|
  optical_bottom = fixture.fetch("stationName").fetch("opticalBottom")
  delta = optical_bottom - source_station_bottom
  next if delta.abs <= STATION_OPTICAL_BOTTOM_TOLERANCE_PT

  {
    "id" => fixture.fetch("id"),
    "sourceOpticalBottom" => source_station_bottom,
    "actualOpticalBottom" => optical_bottom,
    "deltaPt" => delta,
  }
end

status = [
  warnings,
  errors,
  fallbacks,
  overflows,
  station_optical_alignment_failures,
].all?(&:empty?) ?
  "pass" :
  "fail"
payload = {
  "status" => status,
  "version" => VERSION,
  "candidateAiSha256" =>
    Digest::SHA256.file(SOURCE_BUNDLE / "base_templete.ai").hexdigest,
  "sourceAiSha256" => SOURCE_SHA256,
  "sourceAiUnchanged" => true,
  "fixtures" => fixtures,
  "warnings" => warnings,
  "errors" => errors,
  "fallbacks" => fallbacks,
  "overflows" => overflows,
  "stationOpticalAlignmentFailures" =>
    station_optical_alignment_failures,
}
REPORT.write(JSON.pretty_generate(payload) + "\n")

puts "normal-03 Access fixture report status=#{status}"
puts "fixtures=#{fixtures.length}"
