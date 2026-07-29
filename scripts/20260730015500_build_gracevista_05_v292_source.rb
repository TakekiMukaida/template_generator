#!/usr/bin/env ruby
# frozen_string_literal: true

# failed immutable v291からv292を1回保存し、新runtime pinへ結び直す。

require "digest"
require "fileutils"
require "json"
require "open3"
require "pathname"
require_relative "../lib/residential_flyer_local"

ROOT = Pathname(__dir__).parent
VERSION = ENV.fetch("GRACEVISTA_VERSION", "2026.07.29.2")
INPUT_VERSION = ENV.fetch("GRACEVISTA_INPUT_VERSION", "2026.07.29.1")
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
  "1460b85814bf3afb978a0dbb16165f719780b86fe6b9517fe68b193d1d9df9e8",
)
OUTPUT_AI = ROOT.join("templates/gracevista-5", VERSION, "base_templete.ai")
WORK_DIR = ROOT.join("work", "gracevista-5-#{VERSION}-candidate")
CONFIG_PATH = WORK_DIR.join("authoring", "runtime-repin.config.json")
REPORT_PATH = WORK_DIR.join("evidence/authoring/runtime-repin-report.json")
SUMMARY_PATH = WORK_DIR.join("evidence/authoring/summary.json")
JSX_PATH = ROOT.join("scripts/20260729233500_repin_gracevista_04_v296_source.jsx")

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
    "documents" => lines.reject(&:empty?).map do |line|
      path, saved = line.split("|saved=", 2)
      {"path" => path, "saved" => saved == "true"}
    end,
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
  return stdout.strip if status.success?

  raise "Illustrator authoring failed: #{[stdout, stderr].join("\n")}"
end

abort("frozen source SHA mismatch") unless sha256(FROZEN_SOURCE_AI) == FROZEN_SOURCE_SHA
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
    },
  )}\n",
)
run_jsx(JSX_PATH, CONFIG_PATH)

after = illustrator_snapshot
abort("Illustrator document leak: #{after}") unless after.fetch("count").zero?
abort("output missing") unless OUTPUT_AI.file? && OUTPUT_AI.size.positive?
abort("authoring report missing") unless REPORT_PATH.file?
abort("frozen source changed") unless sha256(FROZEN_SOURCE_AI) == FROZEN_SOURCE_SHA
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
  "illustratorOpenDocumentsBefore" => before,
  "illustratorOpenDocumentsAfter" => after,
  "sourceChangedDuringDiagnostics" => false,
  "releaseReady" => false,
}
FileUtils.mkdir_p(SUMMARY_PATH.dirname)
SUMMARY_PATH.write("#{JSON.pretty_generate(summary)}\n")
puts JSON.pretty_generate(summary)
