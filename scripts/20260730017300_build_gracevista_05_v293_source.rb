#!/usr/bin/env ruby
# frozen_string_literal: true

# failed immutable v292からhidden equipment slotだけを分離してv293をsave-onceする。

require "digest"
require "fileutils"
require "json"
require "open3"
require "pathname"
require_relative "../lib/residential_flyer_local"

ROOT = Pathname(__dir__).parent
VERSION = ENV.fetch("GRACEVISTA_VERSION", "2026.07.29.3")
INPUT_VERSION = ENV.fetch("GRACEVISTA_INPUT_VERSION", "2026.07.29.2")
REPAIR_MODE = ENV.fetch("GRACEVISTA_REPAIR_MODE", "layout2-separation")
FROZEN_SOURCE_AI = Pathname(
  "/Users/takekimukaida/Documents/Internship/AITech/auto-flyer/" \
    "templete_generator/work/uncommitted-template-source-archive-20260729/" \
    "templates/gracevista-5/2026.07.22.1/base_templete.ai",
)
FROZEN_SOURCE_SHA =
  "cb50d61ad7d2d10c90e23ca4dba05d69a9a46465faff3ae47b94d783df4be83c"
INPUT_AI =
  ROOT.join("templates/gracevista-5", INPUT_VERSION, "base_templete.ai")
INPUT_SHA = ENV.fetch(
  "GRACEVISTA_INPUT_SHA",
  "1693c3de53e075c90208c9f9da7ac62de53eccd01e625276d6d38b2980e39a30",
)
OUTPUT_AI = ROOT.join("templates/gracevista-5", VERSION, "base_templete.ai")
WORK_DIR = ROOT.join("work", "gracevista-5-#{VERSION}-candidate")
CONFIG_PATH = WORK_DIR.join("authoring/slot-repair.config.json")
REPORT_PATH = WORK_DIR.join("evidence/authoring/slot-repair-report.json")
SUMMARY_PATH = WORK_DIR.join("evidence/authoring/summary.json")
JSX_PATH =
  ROOT.join("scripts/20260729235000_repair_gracevista_04_v297_slots.jsx")
MOVES =
  if REPAIR_MODE == "single-flooring-up"
    [
      {
        "name" => "new_replace.layout.1.item.01",
        "expectedCenterX" => 708.0,
        "targetCenterX" => 708.0,
        "expectedCenterY" => -359.0,
        "targetCenterY" => -358.0,
      },
    ]
  else
    [
      {
        "name" => "new_replace.layout.2.item.01",
        "expectedCenterX" => 691.906,
        "targetCenterX" => 689.906,
      },
      {
        "name" => "new_replace.layout.2.item.02",
        "expectedCenterX" => 724.258,
        "targetCenterX" => 726.258,
      },
    ]
  end.freeze

def sha256(path)
  Digest::SHA256.file(path).hexdigest
end

def illustrator_snapshot
  javascript =
    '(function(){var v=["count="+app.documents.length];' \
    'for(var i=0;i<app.documents.length;i++){var d=app.documents[i],p="";' \
    'try{p=d.fullName.fsName;}catch(e){}v.push(p+"|saved="+d.saved);}' \
    'return v.join(String.fromCharCode(10));})()'
  escaped = javascript.gsub("\\", "\\\\\\\\").gsub('"', '\\"')
  stdout, stderr, status = Open3.capture3(
    "osascript", "-e",
    "tell application id \"com.adobe.illustrator\" to do javascript \"#{escaped}\"",
  )
  raise "Illustrator snapshot failed: #{stderr}" unless status.success?
  lines = stdout.lines.map(&:strip)
  {
    "count" => Integer(lines.shift.to_s.delete_prefix("count=")),
    "documents" => lines.reject(&:empty?).map do |line|
      path, saved = line.split("|saved=", 2)
      {"path" => path, "saved" => saved == "true"}
    end,
  }
end

def run_jsx(jsx_path, config_path)
  jsx = ResidentialFlyerLocal.escape_apple_script_string(jsx_path.expand_path)
  config = ResidentialFlyerLocal.escape_apple_script_string(config_path.expand_path)
  apple_script = <<~APPLESCRIPT
    with timeout of 900 seconds
      tell application id "com.adobe.illustrator" to do javascript \
        (POSIX file "#{jsx}") with arguments {"#{config}"}
    end timeout
  APPLESCRIPT
  stdout, stderr, status = Open3.capture3("osascript", "-e", apple_script)
  return stdout.strip if status.success?

  raise "Illustrator authoring failed: #{stdout}\n#{stderr}"
end

abort("frozen source SHA mismatch") unless
  sha256(FROZEN_SOURCE_AI) == FROZEN_SOURCE_SHA
abort("input SHA mismatch") unless sha256(INPUT_AI) == INPUT_SHA
abort("output already exists") if OUTPUT_AI.exist?
before = illustrator_snapshot
abort("Illustrator has open user documents: #{before}") unless before.fetch("count").zero?

FileUtils.mkdir_p(CONFIG_PATH.dirname)
FileUtils.mkdir_p(OUTPUT_AI.dirname)
CONFIG_PATH.write(
  "#{JSON.pretty_generate(
    {
      "inputAi" => INPUT_AI.to_s,
      "outputAi" => OUTPUT_AI.to_s,
      "reportJson" => REPORT_PATH.to_s,
      "moves" => MOVES,
    },
  )}\n",
)
run_jsx(JSX_PATH, CONFIG_PATH)

after = illustrator_snapshot
abort("Illustrator document leak: #{after}") unless after.fetch("count").zero?
abort("output missing") unless OUTPUT_AI.file? && OUTPUT_AI.size.positive?
abort("authoring report missing") unless REPORT_PATH.file?
abort("frozen source changed") unless
  sha256(FROZEN_SOURCE_AI) == FROZEN_SOURCE_SHA
abort("input changed") unless sha256(INPUT_AI) == INPUT_SHA

summary = {
  "schemaVersion" => 1,
  "status" => "pass",
  "version" => VERSION,
  "frozenSourceAiSha256Before" => FROZEN_SOURCE_SHA,
  "frozenSourceAiSha256After" => sha256(FROZEN_SOURCE_AI),
  "inputAiSha256Before" => INPUT_SHA,
  "inputAiSha256After" => sha256(INPUT_AI),
  "outputAi" => OUTPUT_AI.to_s,
  "outputAiSha256" => sha256(OUTPUT_AI),
  "intentionalAiChange" =>
    REPAIR_MODE,
  "illustratorOpenDocumentsBefore" => before,
  "illustratorOpenDocumentsAfter" => after,
  "sourceChangedDuringDiagnostics" => false,
  "releaseReady" => false,
}
FileUtils.mkdir_p(SUMMARY_PATH.dirname)
SUMMARY_PATH.write("#{JSON.pretty_generate(summary)}\n")
puts JSON.pretty_generate(summary)
