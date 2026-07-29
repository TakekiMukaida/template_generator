#!/usr/bin/env ruby
# frozen_string_literal: true

# v2910 exact SHAからdetail AREATEXTのnative output layerだけを追加したimmutable successorを作る。

require "digest"
require "fileutils"
require "json"
require "open3"
require "pathname"
require_relative "../lib/residential_flyer_local"

ROOT = Pathname(__dir__).parent
VERSION = "2026.07.29.11"
INPUT_AI = ROOT.join("templates/gracevista-3/2026.07.29.10/base_templete.ai")
INPUT_SHA = "b94c5e5615aa0f47967042767b3ce06a6eb9e1e8788bdda2868e825aae15f7a7"
FROZEN_AI = Pathname(
  "/Users/takekimukaida/Documents/Internship/AITech/auto-flyer/" \
    "templete_generator/work/uncommitted-template-source-archive-20260729/" \
    "templates/gracevista-3/2026.07.23.1/base_templete.ai",
)
FROZEN_SHA = "07df8799f6846b84ccce477c73456fa152b85d59a9890c96b6f3cb300c579005"
OUTPUT_AI = ROOT.join("templates/gracevista-3", VERSION, "base_templete.ai")
WORK_DIR = ROOT.join("work", "gracevista-3-#{VERSION}-candidate")
CONFIG_PATH = WORK_DIR.join("authoring", "detail-output-layer.config.json")
REPORT_PATH = WORK_DIR.join("evidence", "authoring", "detail-output-layer-report.json")
SUMMARY_PATH = WORK_DIR.join("evidence", "authoring", "summary.json")
JSX_PATH = ROOT.join(
  "scripts/20260729185000_repair_gracevista_03_v2911_detail_output_layer.jsx",
)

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
abort("frozen SHA mismatch") unless FROZEN_AI.file? && sha256(FROZEN_AI) == FROZEN_SHA
abort("output already exists") if OUTPUT_AI.exist?
abort("report already exists") if REPORT_PATH.exist?
abort("Illustrator has open user documents") unless illustrator_count.zero?

FileUtils.mkdir_p(CONFIG_PATH.dirname)
FileUtils.mkdir_p(OUTPUT_AI.dirname)
CONFIG_PATH.write(
  "#{JSON.pretty_generate(
    {
      "inputAi" => INPUT_AI.to_s,
      "outputAi" => OUTPUT_AI.to_s,
      "reportJson" => REPORT_PATH.to_s,
      "outputLayerName" => "__dynamic_text_detail_output__",
    },
  )}\n",
)
run_jsx(JSX_PATH, CONFIG_PATH)

abort("Illustrator document leak") unless illustrator_count.zero?
abort("candidate missing") unless OUTPUT_AI.file? && OUTPUT_AI.size.positive?
abort("report missing") unless REPORT_PATH.file?
abort("input changed") unless sha256(INPUT_AI) == INPUT_SHA
abort("frozen changed") unless sha256(FROZEN_AI) == FROZEN_SHA
report = JSON.parse(REPORT_PATH.read)
abort("authoring report failed") unless report.fetch("status") == "pass"
summary = {
  "schemaVersion" => 1,
  "status" => "pass",
  "version" => VERSION,
  "inputAi" => INPUT_AI.to_s,
  "inputAiSha256Before" => INPUT_SHA,
  "inputAiSha256After" => sha256(INPUT_AI),
  "frozenSourceAi" => FROZEN_AI.to_s,
  "frozenSourceAiSha256Before" => FROZEN_SHA,
  "frozenSourceAiSha256After" => sha256(FROZEN_AI),
  "candidateAi" => OUTPUT_AI.to_s,
  "candidateAiSha256" => sha256(OUTPUT_AI),
  "illustratorOpenDocumentsBefore" => 0,
  "illustratorOpenDocumentsAfter" => 0,
  "saveCount" => 1,
  "reopened" => true,
  "sourceChangedDuringDiagnostics" => false,
  "releaseReady" => false,
}
SUMMARY_PATH.write("#{JSON.pretty_generate(summary)}\n")
puts JSON.pretty_generate(summary)
