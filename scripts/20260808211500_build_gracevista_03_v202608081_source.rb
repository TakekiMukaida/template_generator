#!/usr/bin/env ruby
# frozen_string_literal: true

# gracevista-3の既存STATIC_PASS AIから設備10件対応の新release unitを作る。

require "digest"
require "fileutils"
require "json"
require "open3"
require "pathname"
require_relative "../lib/residential_flyer_local"

ROOT = Pathname(__dir__).parent
VERSION = "2026.08.08.1"
INPUT_AI = ROOT.join("templates/gracevista-3/2026.07.29.13/base_templete.ai")
INPUT_SHA = "0c2c1249015dbae9ce05884c03902728902bf64435311fdd6fc6f80b70725abd"
PIPE_UPDATE_SHA = "0ac531144b9162afb211a02862209d55645272b871bf3aba7deb4b291d824761"
PIPE_UPDATE_AI = Pathname(ENV.fetch("GRACEVISTA_PIPE_UPDATE_SOURCE")).expand_path
OUTPUT_AI = ROOT.join("templates/gracevista-3", VERSION, "base_templete.ai")
WORK_DIR = ROOT.join("work", "gracevista-3-#{VERSION}-candidate")
CONFIG_PATH = WORK_DIR.join("authoring", "build-equipment.config.json")
REPORT_PATH = WORK_DIR.join("evidence", "authoring", "build-equipment-report.json")
SUMMARY_PATH = WORK_DIR.join("evidence", "authoring", "summary.json")
JSX_PATH = ROOT.join(
  "scripts/20260808211000_build_gracevista_03_v202608081_equipment.jsx",
)
EXCHANGE_COMPONENT_IDS = %w[
  system_kitchen
  unit_bath
  washstand
  toilet
  fittings
  dishwasher
  pipe_update
].freeze
SEVEN_ITEM_SLOTS = [
  ["new_exchange.layout.7.item.01", 605.0, -428.322],
  ["new_exchange.layout.7.item.02", 628.5, -428.322],
  ["new_exchange.layout.7.item.03", 652.0, -428.322],
  ["new_exchange.layout.7.item.04", 675.5, -428.322],
  ["new_exchange.layout.7.item.05", 609.564, -457.849],
  ["new_exchange.layout.7.item.06", 639.798, -457.849],
  ["new_exchange.layout.7.item.07", 670.032, -457.849],
].map do |name, center_x, center_y|
  {
    "name" => name,
    "center" => {"x" => center_x, "y" => center_y},
    "width" => 22.0,
    "height" => 22.0,
  }
end.freeze

def sha256(path)
  Digest::SHA256.file(path).hexdigest
end

def illustrator_count
  stdout, stderr, status = Open3.capture3(
    "osascript",
    "-e",
    'tell application id "com.adobe.illustrator" to return count documents',
  )
  raise "Illustrator snapshot failed: #{stderr}" unless status.success?

  Integer(stdout.strip)
end

def run_jsx(jsx_path, config_path)
  escaped_jsx = ResidentialFlyerLocal.escape_apple_script_string(jsx_path.expand_path)
  escaped_config = ResidentialFlyerLocal.escape_apple_script_string(config_path.expand_path)
  apple_script = <<~APPLESCRIPT
    with timeout of 900 seconds
      tell application id "com.adobe.illustrator" to do javascript \
        (POSIX file "#{escaped_jsx}") with arguments {"#{escaped_config}"}
    end timeout
  APPLESCRIPT
  stdout, stderr, status = Open3.capture3("osascript", "-e", apple_script)
  return stdout.strip if status.success?

  raise "Illustrator authoring failed: #{[stdout, stderr].join("\n")}"
end

abort("input SHA mismatch") unless INPUT_AI.file? && sha256(INPUT_AI) == INPUT_SHA
abort("pipe_update SHA mismatch") unless
  PIPE_UPDATE_AI.file? && sha256(PIPE_UPDATE_AI) == PIPE_UPDATE_SHA
abort("output already exists") if OUTPUT_AI.exist?
abort("report already exists") if REPORT_PATH.exist?
abort("Illustrator has open user documents") unless illustrator_count.zero?

FileUtils.mkdir_p(CONFIG_PATH.dirname)
FileUtils.mkdir_p(OUTPUT_AI.dirname)
CONFIG_PATH.write(
  "#{JSON.pretty_generate(
    {
      "inputAi" => INPUT_AI.to_s,
      "pipeUpdateSourceAi" => PIPE_UPDATE_AI.to_s,
      "outputAi" => OUTPUT_AI.to_s,
      "reportJson" => REPORT_PATH.to_s,
      "layers" => {
        "library" => "__equipment_library__",
        "slots" => "__equipment_slots__",
        "output" => "__equipment_output__",
      },
      "baseRenderLayer" => "テキスト",
      "pipeUpdateLibraryCenter" => {"x" => 900.0, "y" => -100.0},
      "exchangeComponentIds" => EXCHANGE_COMPONENT_IDS,
      "compactVariantSuffix" => "__layout_7_compact",
      "compactScalePercent" => 70.0,
      "sevenItemSlots" => SEVEN_ITEM_SLOTS,
    },
  )}\n",
)
run_jsx(JSX_PATH, CONFIG_PATH)

abort("Illustrator document leak") unless illustrator_count.zero?
abort("candidate missing") unless OUTPUT_AI.file? && OUTPUT_AI.size.positive?
abort("report missing") unless REPORT_PATH.file?
abort("input changed") unless sha256(INPUT_AI) == INPUT_SHA
abort("pipe_update source changed") unless sha256(PIPE_UPDATE_AI) == PIPE_UPDATE_SHA
report = JSON.parse(REPORT_PATH.read)
abort("authoring report failed") unless report.fetch("status") == "pass"

summary = {
  "schemaVersion" => 1,
  "status" => "pass",
  "version" => VERSION,
  "inputAi" => INPUT_AI.to_s,
  "inputAiSha256Before" => INPUT_SHA,
  "inputAiSha256After" => sha256(INPUT_AI),
  "pipeUpdateSourceAi" => PIPE_UPDATE_AI.to_s,
  "pipeUpdateSourceAiSha256Before" => PIPE_UPDATE_SHA,
  "pipeUpdateSourceAiSha256After" => sha256(PIPE_UPDATE_AI),
  "candidateAi" => OUTPUT_AI.to_s,
  "candidateAiSha256" => sha256(OUTPUT_AI),
  "candidateAiSizeBytes" => OUTPUT_AI.size,
  "illustratorOpenDocumentsBefore" => 0,
  "illustratorOpenDocumentsAfter" => 0,
  "saveCount" => 1,
  "reopened" => true,
  "sourceChangedDuringDiagnostics" => false,
  "releaseReady" => false,
}
SUMMARY_PATH.write("#{JSON.pretty_generate(summary)}\n")
puts JSON.pretty_generate(summary)
