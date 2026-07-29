#!/usr/bin/env ruby
# frozen_string_literal: true

# Frozen predecessorからgracevista-3 2026.07.29.1のAIを1回保存し、再open検査する。

require "digest"
require "fileutils"
require "json"
require "open3"
require "pathname"
require_relative "../lib/residential_flyer_local"

ROOT = Pathname(__dir__).parent
VERSION = "2026.07.29.1"
PREDECESSOR_DIR = Pathname(
  "/Users/takekimukaida/Documents/Internship/AITech/auto-flyer/" \
    "templete_generator/work/uncommitted-template-source-archive-20260729/" \
    "templates/gracevista-3/2026.07.23.1",
)
PREDECESSOR_SHA256 =
  "07df8799f6846b84ccce477c73456fa152b85d59a9890c96b6f3cb300c579005"
CANDIDATE_DIR = ROOT.join("templates", "gracevista-3", VERSION)
WORK_DIR = ROOT.join("work", "gracevista-3-#{VERSION}-candidate")
CONFIG_PATH = WORK_DIR.join("authoring", "repair.config.json")
REPORT_PATH = WORK_DIR.join("evidence", "authoring", "repair-report.json")
OUTPUT_AI = CANDIDATE_DIR.join("base_templete.ai")
JSX_PATH = ROOT.join(
  "scripts",
  "20260729161000_repair_gracevista_03_v291_life_information.jsx",
)

def sha256(path)
  Digest::SHA256.file(path).hexdigest
end

def illustrator_snapshot
  javascript = <<~JAVASCRIPT.gsub("\n", "")
    (function(){
      var value="count="+app.documents.length;
      for(var i=0;i<app.documents.length;i++){
        var documentRef=app.documents[i];
        var path="";
        try{path=documentRef.fullName.fsName;}catch(error){}
        value+=String.fromCharCode(10)+path+"|saved="+documentRef.saved;
      }
      return value;
    })()
  JAVASCRIPT
  apple_script = <<~APPLESCRIPT
    tell application id "com.adobe.illustrator"
      set resultText to do javascript "#{javascript.gsub('"', '\\"')}"
      return resultText
    end tell
  APPLESCRIPT
  stdout, stderr, status = Open3.capture3("osascript", "-e", apple_script)
  raise "Illustrator snapshot failed: #{stderr}" unless status.success?

  lines = stdout.lines.map(&:strip)
  count_match = /\Acount=(\d+)\z/.match(lines.shift.to_s)
  raise "unexpected Illustrator snapshot output: #{stdout}" unless count_match

  count = Integer(count_match[1])
  documents = lines.reject(&:empty?).map do |line|
    path, saved = line.split("|saved=", 2)
    {"path" => path, "saved" => saved == "true"}
  end
  {"count" => count, "documents" => documents}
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
  return stdout if status.success?

  raise "Illustrator authoring failed: #{[stdout, stderr].join("\n")}"
end

source_ai = PREDECESSOR_DIR.join("base_templete.ai")
abort("predecessor AI is missing") unless source_ai.file?
abort("predecessor AI SHA mismatch") unless sha256(source_ai) == PREDECESSOR_SHA256
abort("candidate AI already exists: #{OUTPUT_AI}") if OUTPUT_AI.exist?
abort("authoring report already exists: #{REPORT_PATH}") if REPORT_PATH.exist?

before = illustrator_snapshot
abort("Illustrator has user documents open: #{before}") unless before.fetch("count").zero?

FileUtils.mkdir_p(CANDIDATE_DIR)
FileUtils.mkdir_p(CONFIG_PATH.dirname)
config = {
  "inputAi" => source_ai.to_s,
  "outputAi" => OUTPUT_AI.to_s,
  "reportJson" => REPORT_PATH.to_s,
  "nameOffsetXPt" => 8.0,
  "distanceOffsetXPt" => 12.0,
  "nameBoundsPt" => {
    "left" => 557.625,
    "top" => -143.625,
    "right" => 665.375,
    "bottom" => -268.375,
  },
  "distanceBoundsPt" => {
    "left" => 561.625,
    "top" => -155.625,
    "right" => 665.375,
    "bottom" => -280.375,
  },
}
CONFIG_PATH.write("#{JSON.pretty_generate(config)}\n")
run_jsx(JSX_PATH, CONFIG_PATH)

after = illustrator_snapshot
abort("Illustrator document leak: #{after}") unless after.fetch("count").zero?
abort("candidate AI was not created") unless OUTPUT_AI.file? && OUTPUT_AI.size.positive?
abort("authoring report was not created") unless REPORT_PATH.file?
abort("predecessor changed during authoring") unless
  sha256(source_ai) == PREDECESSOR_SHA256

summary = {
  "schemaVersion" => 1,
  "version" => VERSION,
  "predecessorAi" => source_ai.to_s,
  "predecessorAiSha256Before" => PREDECESSOR_SHA256,
  "predecessorAiSha256After" => sha256(source_ai),
  "candidateAi" => OUTPUT_AI.to_s,
  "candidateAiSha256" => sha256(OUTPUT_AI),
  "illustratorBefore" => before,
  "illustratorAfter" => after,
  "sourceChangedDuringDiagnostics" => false,
  "releaseReady" => false,
}
WORK_DIR.join("evidence", "authoring", "summary.json").write(
  "#{JSON.pretty_generate(summary)}\n",
)
puts JSON.pretty_generate(summary)
