#!/usr/bin/env ruby
# frozen_string_literal: true

# Failed v292からgracevista-3 2026.07.29.4を1回保存し、再open検査する。

require "digest"
require "fileutils"
require "json"
require "open3"
require "pathname"
require_relative "../lib/residential_flyer_local"

ROOT = Pathname(__dir__).parent
VERSION = "2026.07.29.4"
PREDECESSOR_AI = Pathname(
  "/Users/takekimukaida/Documents/Internship/AITech/auto-flyer/" \
    "templete_generator/work/uncommitted-template-source-archive-20260729/" \
    "templates/gracevista-3/2026.07.23.1/base_templete.ai",
)
PREDECESSOR_SHA256 =
  "07df8799f6846b84ccce477c73456fa152b85d59a9890c96b6f3cb300c579005"
INPUT_AI = ROOT.join("templates", "gracevista-3", "2026.07.29.2", "base_templete.ai")
INPUT_SHA256 =
  "bb67e872a3fe7ed042c0dc58a6998c14f9593be5a6181ad4314357b0dfa33a5b"
OUTPUT_AI = ROOT.join("templates", "gracevista-3", VERSION, "base_templete.ai")
WORK_DIR = ROOT.join("work", "gracevista-3-#{VERSION}-candidate")
CONFIG_PATH = WORK_DIR.join("authoring", "repair-life-styles.config.json")
REPORT_PATH = WORK_DIR.join("evidence", "authoring", "repair-life-styles-report.json")
JSX_PATH = ROOT.join(
  "scripts",
  "20260729164000_repair_gracevista_03_v294_life_styles.jsx",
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

abort("frozen predecessor SHA mismatch") unless
  PREDECESSOR_AI.file? && sha256(PREDECESSOR_AI) == PREDECESSOR_SHA256
abort("input SHA mismatch") unless INPUT_AI.file? && sha256(INPUT_AI) == INPUT_SHA256
abort("output already exists: #{OUTPUT_AI}") if OUTPUT_AI.exist?
abort("report already exists: #{REPORT_PATH}") if REPORT_PATH.exist?
abort("Illustrator has open user documents") unless illustrator_count.zero?

FileUtils.mkdir_p(CONFIG_PATH.dirname)
FileUtils.mkdir_p(OUTPUT_AI.dirname)
CONFIG_PATH.write(
  "#{JSON.pretty_generate(
    {
      "frozenSourceAi" => PREDECESSOR_AI.to_s,
      "inputAi" => INPUT_AI.to_s,
      "outputAi" => OUTPUT_AI.to_s,
      "reportJson" => REPORT_PATH.to_s,
    },
  )}\n",
)
run_jsx(JSX_PATH, CONFIG_PATH)

abort("Illustrator document leak") unless illustrator_count.zero?
abort("output missing") unless OUTPUT_AI.file? && OUTPUT_AI.size.positive?
abort("authoring report missing") unless REPORT_PATH.file?
abort("frozen predecessor changed") unless sha256(PREDECESSOR_AI) == PREDECESSOR_SHA256
abort("input v292 changed") unless sha256(INPUT_AI) == INPUT_SHA256

summary = {
  "schemaVersion" => 1,
  "status" => "pass",
  "version" => VERSION,
  "frozenSourceAi" => PREDECESSOR_AI.to_s,
  "frozenSourceAiSha256Before" => PREDECESSOR_SHA256,
  "frozenSourceAiSha256After" => sha256(PREDECESSOR_AI),
  "inputAi" => INPUT_AI.to_s,
  "inputAiSha256Before" => INPUT_SHA256,
  "inputAiSha256After" => sha256(INPUT_AI),
  "outputAi" => OUTPUT_AI.to_s,
  "outputAiSha256" => sha256(OUTPUT_AI),
  "illustratorOpenDocumentsBefore" => 0,
  "illustratorOpenDocumentsAfter" => 0,
  "sourceChangedDuringDiagnostics" => false,
  "releaseReady" => false,
}
summary_path = WORK_DIR.join("evidence", "authoring", "summary.json")
summary_path.write("#{JSON.pretty_generate(summary)}\n")
puts JSON.pretty_generate(summary)
