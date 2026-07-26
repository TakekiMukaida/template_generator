#!/usr/bin/env ruby
# frozen_string_literal: true

# 現行DEV正本 2026.07.24.3 から、Access欄だけを編集するauthoring jobを準備する。

require "digest"
require "fileutils"
require "json"

ROOT = File.expand_path("..", __dir__)
PREDECESSOR_VERSION = "2026.07.24.3"
VERSION = "2026.07.26.5"
PREDECESSOR_DIR = File.join(ROOT, "templates", "normal-03", PREDECESSOR_VERSION)
CANDIDATE_DIR = File.join(ROOT, "templates", "normal-03", VERSION)
WORK_DIR = File.join(ROOT, "work", "normal-03-#{VERSION}-candidate")
AUTHORING_DIR = File.join(WORK_DIR, "authoring")
PREDECESSOR_AI = File.join(PREDECESSOR_DIR, "base_templete.ai")
AUTHORING_INPUT_AI = File.join(AUTHORING_DIR, "predecessor-base_templete.ai")
ACCESS_OUTPUT_AI = File.join(AUTHORING_DIR, "base_templete-access-layout.ai")
STATION_OUTPUT_AI = File.join(AUTHORING_DIR, "base_templete-final.ai")
EXPECTED_PREDECESSOR_SHA256 =
  "708bd07f5248d107d47fc9f1355d2f093d31dfc239716ded9fea16452a2c4738"

def write_json(path, payload)
  File.write(path, "#{JSON.pretty_generate(payload)}\n")
end

abort("predecessor AI is missing: #{PREDECESSOR_AI}") unless
  File.file?(PREDECESSOR_AI)
abort("unexpected predecessor AI SHA-256") unless
  Digest::SHA256.file(PREDECESSOR_AI).hexdigest == EXPECTED_PREDECESSOR_SHA256
abort("refusing to overwrite candidate: #{CANDIDATE_DIR}") if
  File.exist?(CANDIDATE_DIR)
abort("refusing to overwrite work directory: #{WORK_DIR}") if
  File.exist?(WORK_DIR)

FileUtils.mkdir_p(AUTHORING_DIR)
FileUtils.cp(PREDECESSOR_AI, AUTHORING_INPUT_AI, preserve: true)

access_config = File.join(AUTHORING_DIR, "access-layout-patch.config.json")
access_report = File.join(AUTHORING_DIR, "access-layout-patch-report.json")
write_json(
  access_config,
  {
    "inputAi" => AUTHORING_INPUT_AI,
    "outputAi" => ACCESS_OUTPUT_AI,
    "reportJson" => access_report,
    "staticPrefixTextFrameName" => "static_walk_prefix",
    "staticSuffixGroupName" => "static_walk_suffix_outline",
    "accessDividerLeftPt" => 139.186,
    "walkingTimeTracking" => -80,
    "walkingTimeSourceText" => "8 分",
    "walkingTimeSpaceFontSize" => 6,
    "walkingTimeSuffixFontSize" => 9,
    "walkingTimeSuffixBaselineShift" => 0.4,
    "walkingTimeLogicalBounds" => {
      "name" => "walking_time",
      "left" => 104.38,
      "top" => -469.255,
      "right" => 137.7,
      "bottom" => -503.547,
    },
  },
)
write_json(
  File.join(AUTHORING_DIR, "run-access-layout-patch.config.json"),
  {
    "jsx" => "scripts/20260726114121_patch_normal_03_access_layout.jsx",
    "reportJson" =>
      "work/normal-03-#{VERSION}-candidate/authoring/" \
      "run-access-layout-patch.report.json",
    "requireInputUnchanged" => true,
    "jobs" => [
      {
        "id" => "normal-03-#{VERSION}-access-layout",
        "sourceAi" => PREDECESSOR_AI,
        "inputAi" => AUTHORING_INPUT_AI,
        "outputAi" => ACCESS_OUTPUT_AI,
        "arguments" => [access_config],
      },
    ],
  },
)

station_config = File.join(AUTHORING_DIR, "station-bound-resize.config.json")
station_report = File.join(AUTHORING_DIR, "station-bound-resize-report.json")
write_json(
  station_config,
  {
    "inputAi" => ACCESS_OUTPUT_AI,
    "outputAi" => STATION_OUTPUT_AI,
    "reportJson" => station_report,
    "layerName" => "__text_bounds_debug__",
    "targetName" => "station_name",
    "expectedBefore" => {
      "left" => 41.815,
      "top" => -474.111,
      "right" => 95.0,
      "bottom" => -499.0,
    },
    "desiredBounds" => {
      "left" => 41.815,
      "top" => -474.11,
      "right" => 93.165,
      "bottom" => -501.355,
    },
    "tolerancePt" => 0.002,
  },
)
write_json(
  File.join(AUTHORING_DIR, "run-station-bound-resize.config.json"),
  {
    "jsx" => "scripts/20260725_set_normal_03_station_bound_bottom.jsx",
    "reportJson" =>
      "work/normal-03-#{VERSION}-candidate/authoring/" \
      "run-station-bound-resize.report.json",
    "requireInputUnchanged" => true,
    "jobs" => [
      {
        "id" => "normal-03-#{VERSION}-station-bound-resize",
        "sourceAi" => PREDECESSOR_AI,
        "inputAi" => ACCESS_OUTPUT_AI,
        "outputAi" => STATION_OUTPUT_AI,
        "arguments" => [station_config],
      },
    ],
  },
)

puts "normal-03 #{VERSION} authoring jobs prepared"
puts "predecessor SHA-256: #{EXPECTED_PREDECESSOR_SHA256}"
puts "work directory: #{WORK_DIR}"
