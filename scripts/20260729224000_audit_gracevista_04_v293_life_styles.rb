#!/usr/bin/env ruby
# frozen_string_literal: true

# frozen sourceとimmutable v293の生活情報文字属性を保存なしで比較する。

require "digest"
require "fileutils"
require "json"
require "open3"
require "pathname"
require_relative "../lib/residential_flyer_local"

ROOT = Pathname(__dir__).parent
SOURCE_AI = Pathname(
  "/Users/takekimukaida/Documents/Internship/AITech/auto-flyer/" \
    "templete_generator/work/uncommitted-template-source-archive-20260729/" \
    "templates/gracevista-4/2026.07.23.1/base_templete.ai",
)
SOURCE_SHA =
  "97a881dfef377e34c82b5ae1f5fea56b52261a375932e5ab47ed57989de01780"
VERSION = ENV.fetch("GRACEVISTA_VERSION", "2026.07.29.3")
CANDIDATE_AI =
  ROOT.join("templates/gracevista-4", VERSION, "base_templete.ai")
CANDIDATE_SHA = ENV.fetch(
  "GRACEVISTA_AI_SHA256",
  "ec9406da10921759309af747719135cfb9e8b2ef504747e8c840887bdfe50adb",
)
JSX_PATH =
  ROOT.join("scripts/20260729222000_audit_gracevista_04_life_source_styles.jsx")
OUTPUT_PATH = ROOT.join(
  "work/gracevista-4-#{VERSION}-candidate/evidence/gate1/" \
    "source-candidate-life-style-audit.json",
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

def audit(jsx_path, ai_path)
  escaped_jsx =
    ResidentialFlyerLocal.escape_apple_script_string(jsx_path.expand_path)
  escaped_ai =
    ResidentialFlyerLocal.escape_apple_script_string(ai_path.expand_path)
  apple_script = <<~APPLESCRIPT
    with timeout of 900 seconds
      tell application id "com.adobe.illustrator" to do javascript \
        (POSIX file "#{escaped_jsx}") with arguments {"#{escaped_ai}"}
    end timeout
  APPLESCRIPT
  stdout, stderr, status = Open3.capture3("osascript", "-e", apple_script)
  raise "Illustrator audit failed: #{[stdout, stderr].join("\n")}" unless
    status.success?

  JSON.parse(stdout.strip)
end

abort("source SHA mismatch") unless sha256(SOURCE_AI) == SOURCE_SHA
abort("candidate SHA mismatch") unless sha256(CANDIDATE_AI) == CANDIDATE_SHA
abort("Illustrator has open user documents") unless illustrator_count.zero?

report = {
  "schemaVersion" => 1,
  "sourceAiSha256Before" => sha256(SOURCE_AI),
  "candidateAiSha256Before" => sha256(CANDIDATE_AI),
  "source" => audit(JSX_PATH, SOURCE_AI),
  "candidate" => audit(JSX_PATH, CANDIDATE_AI),
  "sourceAiSha256After" => sha256(SOURCE_AI),
  "candidateAiSha256After" => sha256(CANDIDATE_AI),
  "illustratorOpenDocumentsAfter" => illustrator_count,
  "sourceChangedDuringDiagnostics" => false,
  "releaseReady" => false,
}
abort("source changed during audit") unless
  report["sourceAiSha256After"] == SOURCE_SHA
abort("candidate changed during audit") unless
  report["candidateAiSha256After"] == CANDIDATE_SHA
abort("Illustrator document leak") unless
  report["illustratorOpenDocumentsAfter"].zero?

FileUtils.mkdir_p(OUTPUT_PATH.dirname)
OUTPUT_PATH.write("#{JSON.pretty_generate(report)}\n")
puts JSON.pretty_generate(report)
