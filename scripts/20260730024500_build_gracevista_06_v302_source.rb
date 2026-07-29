#!/usr/bin/env ruby
# frozen_string_literal: true

# Frozen predecessorからgracevista-06の指定versionを1回保存し、再open検査する。

require "digest"
require "fileutils"
require "json"
require "open3"
require "pathname"
require_relative "../lib/residential_flyer_local"

ROOT = Pathname(__dir__).parent
VERSION = ENV.fetch("GRACEVISTA_VERSION", "2026.07.30.2")
PREDECESSOR_DIR = Pathname(
  "/Users/takekimukaida/Documents/Internship/AITech/auto-flyer/" \
    "templete_generator/work/uncommitted-template-source-archive-20260729/" \
    "templates/gracevista-6/2026.07.22.1",
)
PREDECESSOR_SHA256 =
  "6c5df513d34bf0273f75c3e69886a1f8592099fc8f1806de1f05ce311e44d2fd"
CANDIDATE_DIR = ROOT.join("templates/gracevista-6", VERSION)
WORK_DIR = ROOT.join("work/gracevista-6-#{VERSION}-candidate")
CONFIG_PATH = WORK_DIR.join("authoring/repair.config.json")
REPORT_PATH = WORK_DIR.join("evidence/authoring/repair-report.json")
OUTPUT_AI = CANDIDATE_DIR.join("base_templete.ai")
JSX_PATH = ROOT.join(
  "scripts",
  ENV.fetch(
    "GRACEVISTA_REPAIR_JSX",
    "20260730024000_repair_gracevista_06_v302_source.jsx",
  ),
)

def sha256(path)
  Digest::SHA256.file(path).hexdigest
end

def illustrator_snapshot
  javascript = <<~JAVASCRIPT.gsub("\n", "")
    (function(){
      var values=["count="+app.documents.length];
      for(var i=0;i<app.documents.length;i++){
        var d=app.documents[i],p="";
        try{p=d.fullName.fsName;}catch(error){}
        values.push(p+"|saved="+d.saved);
      }
      return values.join(String.fromCharCode(10));
    })()
  JAVASCRIPT
  escaped = javascript.gsub("\\", "\\\\\\\\").gsub('"', '\\"')
  stdout, stderr, status = Open3.capture3(
    "osascript",
    "-e",
    "tell application id \"com.adobe.illustrator\" to do javascript \"#{escaped}\"",
  )
  raise "Illustrator snapshot failed: #{stderr}" unless status.success?
  lines = stdout.lines.map(&:strip)
  {
    "count" => Integer(lines.shift.to_s.delete_prefix("count=")),
    "documents" => lines.reject(&:empty?),
  }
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
  raise "Illustrator authoring failed: #{stdout}\n#{stderr}" unless status.success?

  stdout.strip
end

source_ai = PREDECESSOR_DIR.join("base_templete.ai")
abort("predecessor AI SHA mismatch") unless sha256(source_ai) == PREDECESSOR_SHA256
abort("candidate AI already exists: #{OUTPUT_AI}") if OUTPUT_AI.exist?
abort("authoring report already exists: #{REPORT_PATH}") if REPORT_PATH.exist?
before = illustrator_snapshot
abort("Illustrator has user documents open: #{before}") unless before["count"].zero?
FileUtils.mkdir_p(CANDIDATE_DIR)
FileUtils.mkdir_p(CONFIG_PATH.dirname)
CONFIG_PATH.write(
  "#{JSON.pretty_generate(
    {
      "inputAi" => source_ai.to_s,
      "outputAi" => OUTPUT_AI.to_s,
      "reportJson" => REPORT_PATH.to_s,
    },
  )}\n",
)
run_result = run_jsx(JSX_PATH, CONFIG_PATH)
after = illustrator_snapshot
abort("Illustrator document leak: #{after}") unless after["count"].zero?
abort("candidate AI was not created") unless OUTPUT_AI.file? && OUTPUT_AI.size.positive?
abort("authoring report was not created") unless REPORT_PATH.file?
abort("predecessor changed during authoring") unless
  sha256(source_ai) == PREDECESSOR_SHA256
report = JSON.parse(REPORT_PATH.read)
abort("authoring report failed") unless
  report["status"] == "pass" &&
  report["saveCount"] == 1 &&
  report["closedAfterSave"] &&
  report["reopened"] &&
  report.dig("trafficGroup", "layerOrderChanged") == false
summary = {
  "schemaVersion" => 1,
  "version" => VERSION,
  "predecessorAi" => source_ai.to_s,
  "predecessorAiSha256Before" => PREDECESSOR_SHA256,
  "predecessorAiSha256After" => sha256(source_ai),
  "candidateAi" => OUTPUT_AI.to_s,
  "candidateAiSha256" => sha256(OUTPUT_AI),
  "candidateSizeBytes" => OUTPUT_AI.size,
  "illustratorBefore" => before,
  "illustratorAfter" => after,
  "jsxResult" => run_result,
  "sourceChangedDuringDiagnostics" => false,
  "releaseReady" => false,
}
FileUtils.mkdir_p(WORK_DIR.join("evidence/authoring"))
WORK_DIR.join("evidence/authoring/summary.json").write(
  "#{JSON.pretty_generate(summary)}\n",
)
puts JSON.pretty_generate(summary)
