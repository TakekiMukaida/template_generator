#!/usr/bin/env ruby
# frozen_string_literal: true

# failed immutable v291からv292を1回保存し、再open検査する。

require "digest"
require "fileutils"
require "json"
require "open3"
require "pathname"
require_relative "../lib/residential_flyer_local"

ROOT = Pathname(__dir__).parent
VERSION = "2026.07.29.2"
FROZEN_SOURCE_AI = Pathname(
  "/Users/takekimukaida/Documents/Internship/AITech/auto-flyer/" \
    "templete_generator/work/uncommitted-template-source-archive-20260729/" \
    "templates/gracevista-4/2026.07.23.1/base_templete.ai",
)
FROZEN_SOURCE_SHA =
  "97a881dfef377e34c82b5ae1f5fea56b52261a375932e5ab47ed57989de01780"
INPUT_AI = ROOT.join("templates/gracevista-4/2026.07.29.1/base_templete.ai")
INPUT_SHA =
  "ecc8286a76e081dd48f02aadccd71d0c21a887903fd504fccea4f11c6b37a97b"
OUTPUT_AI = ROOT.join("templates/gracevista-4", VERSION, "base_templete.ai")
WORK_DIR = ROOT.join("work", "gracevista-4-#{VERSION}-candidate")
CONFIG_PATH = WORK_DIR.join("authoring", "repair-life-style.config.json")
REPORT_PATH = WORK_DIR.join("evidence", "authoring", "repair-life-style-report.json")
SUMMARY_PATH = WORK_DIR.join("evidence", "authoring", "summary.json")
JSX_PATH = ROOT.join(
  "scripts",
  "20260729220500_repair_gracevista_04_v292_life_style.jsx",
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
  escaped_jsx =
    ResidentialFlyerLocal.escape_apple_script_string(jsx_path.expand_path)
  escaped_config =
    ResidentialFlyerLocal.escape_apple_script_string(config_path.expand_path)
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

abort("frozen source SHA mismatch") unless
  FROZEN_SOURCE_AI.file? && sha256(FROZEN_SOURCE_AI) == FROZEN_SOURCE_SHA
abort("input SHA mismatch") unless INPUT_AI.file? && sha256(INPUT_AI) == INPUT_SHA
abort("output already exists") if OUTPUT_AI.exist?
abort("authoring report already exists") if REPORT_PATH.exist?
abort("Illustrator has open user documents") unless illustrator_count.zero?

FileUtils.mkdir_p(CONFIG_PATH.dirname)
FileUtils.mkdir_p(OUTPUT_AI.dirname)
CONFIG_PATH.write(
  "#{JSON.pretty_generate(
    {
      "inputAi" => INPUT_AI.to_s,
      "outputAi" => OUTPUT_AI.to_s,
      "reportJson" => REPORT_PATH.to_s,
      "nameXPt" => 43.662,
      "distanceXPt" => 68.662,
    },
  )}\n",
)
run_jsx(JSX_PATH, CONFIG_PATH)

abort("Illustrator document leak") unless illustrator_count.zero?
abort("output missing") unless OUTPUT_AI.file? && OUTPUT_AI.size.positive?
abort("authoring report missing") unless REPORT_PATH.file?
abort("frozen source changed") unless sha256(FROZEN_SOURCE_AI) == FROZEN_SOURCE_SHA
abort("input changed") unless sha256(INPUT_AI) == INPUT_SHA

summary = {
  "schemaVersion" => 1,
  "status" => "pass",
  "version" => VERSION,
  "frozenSourceAi" => FROZEN_SOURCE_AI.to_s,
  "frozenSourceAiSha256Before" => FROZEN_SOURCE_SHA,
  "frozenSourceAiSha256After" => sha256(FROZEN_SOURCE_AI),
  "inputAi" => INPUT_AI.to_s,
  "inputAiSha256Before" => INPUT_SHA,
  "inputAiSha256After" => sha256(INPUT_AI),
  "outputAi" => OUTPUT_AI.to_s,
  "outputAiSha256" => sha256(OUTPUT_AI),
  "illustratorOpenDocumentsBefore" => 0,
  "illustratorOpenDocumentsAfter" => 0,
  "sourceChangedDuringDiagnostics" => false,
  "releaseReady" => false,
}
FileUtils.mkdir_p(SUMMARY_PATH.dirname)
SUMMARY_PATH.write("#{JSON.pretty_generate(summary)}\n")
puts JSON.pretty_generate(summary)
