#!/usr/bin/env ruby
# frozen_string_literal: true

require "digest"
require "fileutils"
require "json"
require "open3"
require "pathname"
require_relative "../lib/residential_flyer_local"

ROOT = Pathname(__dir__).parent
VERSION = ENV.fetch("GRACEVISTA_VERSION", "2026.07.30.1")
SOURCE_AI = Pathname(
  "/Users/takekimukaida/Documents/Internship/AITech/auto-flyer/" \
    "templete_generator/work/uncommitted-template-source-archive-20260729/" \
    "templates/gracevista-7/2026.07.23.1/base_templete.ai",
)
SOURCE_SHA =
  "14aa03d5928485472c236e45c9b4766a5404d555e93664f481e8e45200e00332"
WORK_DIR = ROOT.join("work/gracevista-7-#{VERSION}-candidate")
FINAL_BUILD = ENV.fetch("GRACEVISTA_FINAL_BUILD", "0") == "1"
EVIDENCE_DIR =
  if FINAL_BUILD
    WORK_DIR.join("evidence/source-repair-final")
  else
    WORK_DIR.join(
      "evidence/source-repair-probe-3-fixed-decoration-isolation",
    )
  end
OUTPUT_AI =
  if FINAL_BUILD
    ROOT.join("templates/gracevista-7", VERSION, "base_templete.ai")
  else
    EVIDENCE_DIR.join("probe.ai")
  end
REPORT = EVIDENCE_DIR.join("repair-report.json")
CONFIG = EVIDENCE_DIR.join("repair.config.json")
JSX = ROOT.join("scripts/20260730032000_repair_gracevista_07_v301_source.jsx")

def sha256(path)
  Digest::SHA256.file(path).hexdigest
end

def illustrator_documents
  code = "(function(){return 'COUNT='+app.documents.length;})()"
  escaped = code.gsub("\\", "\\\\\\\\").gsub('"', '\\"')
  stdout, stderr, status = Open3.capture3(
    "osascript", "-e",
    "tell application id \"com.adobe.illustrator\" to do javascript \"#{escaped}\"",
  )
  raise "Illustrator snapshot failed: #{stderr}" unless status.success?

  stdout.strip
end

abort("source SHA mismatch") unless sha256(SOURCE_AI) == SOURCE_SHA
abort("probe evidence already exists") if EVIDENCE_DIR.exist?
abort("Illustrator has open documents") unless illustrator_documents == "COUNT=0"
FileUtils.mkdir_p(EVIDENCE_DIR)
config = {
  "inputAi" => SOURCE_AI.to_s,
  "outputAi" => OUTPUT_AI.to_s,
  "reportJson" => REPORT.to_s,
  "lifeNameOffsetXPt" => 4.855,
  "lifeDistanceOffsetXPt" => 13.442,
  "featureBodyOffsetXPt" => 5.716,
  "featureSecondLineIndentPt" => 2.496,
  "lifeNameBoundsPt" => {
    "left" => 189.0, "top" => -326.0, "right" => 295.0, "bottom" => -421.0,
  },
  "lifeDistanceBoundsPt" => {
    "left" => 197.0, "top" => -336.0, "right" => 295.0, "bottom" => -431.0,
  },
  "fourthPointBoundsPt" => {
    "left" => 737.0, "top" => -444.0, "right" => 823.0, "bottom" => -468.0,
  },
  "fifthPointBoundsPt" => {
    "left" => 737.0, "top" => -466.0, "right" => 823.0, "bottom" => -482.0,
  },
}
CONFIG.write("#{JSON.pretty_generate(config)}\n")
jsx_path = ResidentialFlyerLocal.escape_apple_script_string(JSX.expand_path)
config_path = ResidentialFlyerLocal.escape_apple_script_string(CONFIG.expand_path)
script = <<~APPLESCRIPT
  with timeout of 900 seconds
    tell application id "com.adobe.illustrator" to do javascript \
      (POSIX file "#{jsx_path}") with arguments {"#{config_path}"}
  end timeout
APPLESCRIPT
stdout, stderr, status = Open3.capture3("osascript", "-e", script)
abort("source repair probe failed: #{stdout}\n#{stderr}") unless status.success?
abort("Illustrator leaked a document") unless illustrator_documents == "COUNT=0"
abort("source changed during probe") unless sha256(SOURCE_AI) == SOURCE_SHA

summary = {
  "status" => "pass",
  "sourceAiSha256Before" => SOURCE_SHA,
  "sourceAiSha256After" => sha256(SOURCE_AI),
  "probeAiSha256" => sha256(OUTPUT_AI),
  "probeAiSizeBytes" => OUTPUT_AI.size,
  "sourceChangedDuringDiagnostics" => false,
  "repair" => JSON.parse(REPORT.read),
  "releaseReady" => false,
}
EVIDENCE_DIR.join("summary.json").write("#{JSON.pretty_generate(summary)}\n")
puts JSON.pretty_generate(
  "status" => summary.fetch("status"),
  "probeAiSha256" => summary.fetch("probeAiSha256"),
  "probeAiSizeBytes" => summary.fetch("probeAiSizeBytes"),
  "sourceChangedDuringDiagnostics" =>
    summary.fetch("sourceChangedDuringDiagnostics"),
  "reopenedFrames" => summary.dig("repair", "reopenedFrames"),
)
