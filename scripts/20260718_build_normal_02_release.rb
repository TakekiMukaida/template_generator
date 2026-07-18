#!/usr/bin/env ruby
# frozen_string_literal: true

require "digest"
require "fileutils"
require "json"
require "open3"
require "pathname"

ROOT = Pathname.new(__dir__).parent.expand_path
VERSION = "2026.07.18.1"
BUNDLE_DIR = ROOT.join("templates/normal-02", VERSION)
WORK_DIR = ROOT.join("work/normal-02", VERSION)
SOURCE_DIR = ROOT.join("output/normal_02_release_v3")
SOURCE_AI = SOURCE_DIR.join("base_templete.ai")
SOURCE_BOUNDS = SOURCE_DIR.join("base_text_bounds.json")
POLICY_PATH = BUNDLE_DIR.join("text_layout_policy.config.json")
PATCH_SCRIPT = ROOT.join("scripts/20260718_patch_normal_02_18_key_contract.jsx")
EXPORT_SCRIPT = ROOT.join("scripts/export_text_bounds.jsx")
CANONICAL_KEYS = %w[
  property_version
  property_type
  is_it_done
  completion_date
  price
  room_size
  room_type
  life_information_distance
  life_information_name
  walking_time
  station_name
  line
  railway
  detail
  point3
  point2
  point1
  room_name
].freeze
EXPECTED_SOURCE_SHA256 = "6862d30120fb747fd5afd86bd2bbdbff6381a4786411d415e85f2fabdb6ef2ce"

def run_illustrator(script, arguments:, timeout_seconds: 600)
  encoded_arguments = arguments.map do |value|
    escaped = value.to_s.gsub("\\", "\\\\").gsub('"', '\\"')
    %Q{"#{escaped}"}
  end.join(", ")
  escaped_script = script.to_s.gsub("\\", "\\\\").gsub('"', '\\"')
  apple_script = <<~APPLESCRIPT
    with timeout of #{Integer(timeout_seconds)} seconds
      tell application id "com.adobe.illustrator" to do javascript (POSIX file "#{escaped_script}") with arguments {#{encoded_arguments}}
    end timeout
  APPLESCRIPT
  stdout, stderr, status = Open3.capture3("osascript", "-e", apple_script)
  return stdout if status.success?

  details = [stdout, stderr].reject(&:empty?).join("\n")
  raise "Illustrator script failed: #{script}\n#{details}"
end

def read_json(path)
  JSON.parse(path.read)
end

abort("missing source AI: #{SOURCE_AI}") unless SOURCE_AI.file?
abort("missing source bounds: #{SOURCE_BOUNDS}") unless SOURCE_BOUNDS.file?
abort("missing policy: #{POLICY_PATH}") unless POLICY_PATH.file?
actual_source_sha = Digest::SHA256.file(SOURCE_AI).hexdigest
abort("unexpected source AI SHA-256: #{actual_source_sha}") unless actual_source_sha == EXPECTED_SOURCE_SHA256

BUNDLE_DIR.mkpath
WORK_DIR.join("input").mkpath
WORK_DIR.join("output/build").mkpath

source_bounds = read_json(SOURCE_BOUNDS)
slots_by_name = source_bounds.fetch("textBounds").to_h do |entry|
  bounds = entry.fetch("bounds")
  [
    entry.fetch("name"),
    {
      "name" => entry.fetch("name"),
      "left" => bounds.fetch("left"),
      "top" => bounds.fetch("top"),
      "right" => bounds.fetch("right"),
      "bottom" => bounds.fetch("bottom"),
    },
  ]
end
missing_slots = CANONICAL_KEYS - slots_by_name.keys
abort("missing canonical slots: #{missing_slots.join(', ')}") unless missing_slots.empty?

patch_config = {
  "inputAi" => SOURCE_AI.to_s,
  "outputAi" => BUNDLE_DIR.join("base_templete.ai").to_s,
  "thumbnailJpeg" => BUNDLE_DIR.join("thumbnail.jpg").to_s,
  "logFile" => WORK_DIR.join("output/build/patch_normal_02.log").to_s,
  "textLayerName" => "テキスト",
  "backgroundLayerName" => "背景_固定テキスト",
  "textBoundsLayerName" => "__text_bounds_debug__",
  "planBoundsLayerName" => "__plan_bounds_debug__",
  "canonicalNames" => CANONICAL_KEYS,
  "textSlots" => CANONICAL_KEYS.map { |name| slots_by_name.fetch(name) },
  "planBounds" => {
    "name" => "plan",
    "left" => 506,
    "top" => -96,
    "right" => 642,
    "bottom" => -408,
  },
  "fixedWalkPrefix" => {
    "sourceName" => "static_walk_prefix",
    "targetName" => "walking_time_prefix_static",
  },
  "virtualFrames" => [
    {
      "name" => "property_version",
      "source" => "point1",
      "contents" => "Renovation",
      "bounds" => slots_by_name.fetch("property_version"),
    },
    {
      "name" => "is_it_done",
      "source" => "completion_date",
      "contents" => "完了予定",
      "bounds" => slots_by_name.fetch("is_it_done"),
    },
    {
      "name" => "line",
      "source" => "railway",
      "contents" => "南北線",
      "bounds" => slots_by_name.fetch("line"),
    },
    {
      "name" => "point3",
      "source" => "point2",
      "contents" => "宅配ボックス付き",
      "bounds" => slots_by_name.fetch("point3"),
    },
  ],
}
patch_config_path = WORK_DIR.join("input/patch.config.json")
patch_config_path.write(JSON.pretty_generate(patch_config) + "\n")

run_illustrator(PATCH_SCRIPT, arguments: [patch_config_path])

export_config = {
  "inputAi" => BUNDLE_DIR.join("base_templete.ai").to_s,
  "outputJson" => WORK_DIR.join("output/build/base_text_bounds.json").to_s,
  "layoutPolicyJson" => POLICY_PATH.to_s,
  "targetLayer" => "__text_bounds_debug__",
  "requireName" => true,
  "logFile" => WORK_DIR.join("output/build/export_text_bounds.log").to_s,
  "closeDocumentAfterExport" => true,
  "quitAppAtEnd" => false,
}
export_config_path = WORK_DIR.join("input/export_text_bounds.config.json")
export_config_path.write(JSON.pretty_generate(export_config) + "\n")
run_illustrator(EXPORT_SCRIPT, arguments: [export_config_path])

candidate = read_json(Pathname.new(export_config.fetch("outputJson")))
entries = candidate.fetch("textBounds")
names = entries.map { |entry| entry.fetch("name") }
abort("candidate canonical keys mismatch: #{names.inspect}") unless names.sort == CANONICAL_KEYS.sort
abort("candidate skipped bounds: #{candidate.dig('summary', 'skippedCount')}") unless candidate.dig("summary", "skippedCount").zero?
abort("candidate unmatched styles: #{candidate.fetch('unmatchedStyleNames').inspect}") unless candidate.fetch("unmatchedStyleNames").empty?

puts "normal-02 build complete"
puts "- bundle: #{BUNDLE_DIR}"
puts "- canonical frames: #{names.length}"
puts "- source AI SHA-256: #{actual_source_sha}"
