#!/usr/bin/env ruby
# frozen_string_literal: true

# normal-03 2026.07.27.1の正本候補からboundsとmetadataを安全に再出力する。

require "fileutils"
require "json"

ROOT = File.expand_path("..", __dir__)
ACTIVE_VERSION = ENV.fetch("NORMAL03_ACTIVE_VERSION", "2026.07.26.6")
VERSION = ENV.fetch("NORMAL03_VERSION", "2026.07.27.1")
SOURCE_DIR = File.join(ROOT, "templates", "normal-03", VERSION)
ACTIVE_AI = File.join(
  ROOT,
  "templates",
  "normal-03",
  ACTIVE_VERSION,
  "base_templete.ai",
)
DERIVED_DIR = File.join(
  ROOT,
  "work",
  "normal-03-#{VERSION}-candidate",
  "derived",
)

def write_json(path, payload)
  File.write(path, "#{JSON.pretty_generate(payload)}\n")
end

abort("candidate AI is missing") unless
  File.file?(File.join(SOURCE_DIR, "base_templete.ai"))
abort("active AI is missing") unless File.file?(ACTIVE_AI)
abort("refusing to overwrite derived directory: #{DERIVED_DIR}") if
  File.exist?(DERIVED_DIR)

FileUtils.mkdir_p(DERIVED_DIR)
bounds_config = File.join(DERIVED_DIR, "export-text-bounds.config.json")
metadata_config = File.join(
  DERIVED_DIR,
  "export-text-frame-metadata.config.json",
)
write_json(
  bounds_config,
  {
    "inputAi" => File.join(SOURCE_DIR, "base_templete.ai"),
    "outputJson" => File.join(DERIVED_DIR, "base_text_bounds.json"),
    "layoutPolicyJson" =>
      File.join(SOURCE_DIR, "text_layout_policy.config.json"),
    "targetLayer" => "__text_bounds_debug__",
    "requireName" => true,
    "closeDocumentAfterExport" => true,
    "quitAppAtEnd" => false,
    "logFile" => File.join(DERIVED_DIR, "export-text-bounds.log"),
  },
)
write_json(
  metadata_config,
  {
    "inputAi" => File.join(SOURCE_DIR, "base_templete.ai"),
    "outputJson" =>
      File.join(DERIVED_DIR, "base_templete_text_frame_metadata.json"),
    "includeContents" => true,
    "includeCharacterSizeList" => true,
    "includeCharacterColorList" => true,
    "closeDocumentAfterExport" => true,
    "quitAppAtEnd" => false,
    "logFile" =>
      File.join(DERIVED_DIR, "export-text-frame-metadata.log"),
  },
)
write_json(
  File.join(DERIVED_DIR, "run-static-exports.config.json"),
  {
    "jsx" => "scripts/export_text_bounds.jsx",
    "reportJson" =>
      "work/normal-03-#{VERSION}-candidate/derived/" \
      "run-static-exports.report.json",
    "requireInputUnchanged" => true,
    "settleBetweenJobsMs" => 500,
    "jobs" => [
      {
        "id" => "normal-03-#{VERSION}-text-bounds",
        "sourceAi" => ACTIVE_AI,
        "inputAi" => File.join(SOURCE_DIR, "base_templete.ai"),
        "outputAi" => File.join(DERIVED_DIR, "base_text_bounds.json"),
        "arguments" => [bounds_config],
      },
      {
        "id" => "normal-03-#{VERSION}-text-frame-metadata",
        "jsx" => "scripts/export_text_frame_metadata.jsx",
        "sourceAi" => ACTIVE_AI,
        "inputAi" => File.join(SOURCE_DIR, "base_templete.ai"),
        "outputAi" =>
          File.join(DERIVED_DIR, "base_templete_text_frame_metadata.json"),
        "arguments" => [metadata_config],
      },
    ],
  },
)

puts "normal-03 #{VERSION} static export jobs prepared"
puts "derived directory: #{DERIVED_DIR}"
