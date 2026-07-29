#!/usr/bin/env ruby
# frozen_string_literal: true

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
    "templates/gracevista-7/2026.07.23.1/base_templete.ai",
)
SOURCE_SHA =
  "14aa03d5928485472c236e45c9b4766a5404d555e93664f481e8e45200e00332"
JSX = ROOT.join("scripts/20260730033000_audit_gracevista_07_source_styles.jsx")
OUTPUT = ROOT.join(
  "work/gracevista-7-2026.07.30.1-candidate/evidence/source-style-audit.json",
)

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
abort("style evidence already exists") if OUTPUT.exist?
abort("Illustrator has open documents") unless illustrator_documents == "COUNT=0"
jsx_path = ResidentialFlyerLocal.escape_apple_script_string(JSX.expand_path)
source_path = ResidentialFlyerLocal.escape_apple_script_string(SOURCE_AI.expand_path)
script = <<~APPLESCRIPT
  with timeout of 900 seconds
    tell application id "com.adobe.illustrator" to do javascript \
      (POSIX file "#{jsx_path}") with arguments {"#{source_path}"}
  end timeout
APPLESCRIPT
stdout, stderr, status = Open3.capture3("osascript", "-e", script)
abort("source style audit failed: #{stderr}") unless status.success?
abort("Illustrator leaked a document") unless illustrator_documents == "COUNT=0"
abort("source changed during style audit") unless sha256(SOURCE_AI) == SOURCE_SHA
payload = JSON.parse(stdout)
payload["sourceAiSha256Before"] = SOURCE_SHA
payload["sourceAiSha256After"] = sha256(SOURCE_AI)
payload["sourceChangedDuringDiagnostics"] = false
FileUtils.mkdir_p(OUTPUT.dirname)
OUTPUT.write("#{JSON.pretty_generate(payload)}\n")
puts JSON.pretty_generate(payload)
