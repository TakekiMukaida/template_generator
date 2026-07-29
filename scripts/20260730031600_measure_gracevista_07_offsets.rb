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
JSX = ROOT.join("scripts/20260730031500_measure_gracevista_07_offsets.jsx")
OUTPUT = ROOT.join(
  "work/gracevista-7-2026.07.30.1-candidate/evidence/" \
    "source-glyph-offsets-derived.json",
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
abort("glyph evidence already exists") if OUTPUT.exist?
abort("Illustrator has open documents") unless illustrator_documents == "COUNT=0"
FileUtils.mkdir_p(OUTPUT.dirname)
jsx_path = ResidentialFlyerLocal.escape_apple_script_string(JSX.expand_path)
arguments = [SOURCE_AI, OUTPUT].map do |path|
  %("#{ResidentialFlyerLocal.escape_apple_script_string(path.expand_path)}")
end
script = <<~APPLESCRIPT
  with timeout of 900 seconds
    tell application id "com.adobe.illustrator" to do javascript \
      (POSIX file "#{jsx_path}") with arguments {#{arguments.join(', ')}}
  end timeout
APPLESCRIPT
stdout, stderr, status = Open3.capture3("osascript", "-e", script)
abort("glyph measurement failed: #{stdout}\n#{stderr}") unless status.success?
abort("Illustrator leaked a document") unless illustrator_documents == "COUNT=0"
abort("source changed during measurement") unless sha256(SOURCE_AI) == SOURCE_SHA

result = JSON.parse(OUTPUT.read)
result["sourceAiSha256Before"] = SOURCE_SHA
result["sourceAiSha256After"] = sha256(SOURCE_AI)
result["sourceChangedDuringDiagnostics"] = false
OUTPUT.write("#{JSON.pretty_generate(result)}\n")
puts JSON.pretty_generate(
  "status" => result.fetch("status"),
  "life" =>
    result.dig("frames", "life_information_full", "lineMeasurements").map do |line|
      {
        "lineIndex" => line.fetch("lineIndex"),
        "text" => line.fetch("sourceText"),
        "glyphLefts" =>
          line.fetch("leafBoundsLeftToRight").map { |leaf| leaf.fetch("left") },
      }
    end,
  "feature" =>
    result.dig("frames", "feature_points_full", "lineMeasurements").map do |line|
      {
        "lineIndex" => line.fetch("lineIndex"),
        "text" => line.fetch("sourceText"),
        "glyphLefts" =>
          line.fetch("leafBoundsLeftToRight").map { |leaf| leaf.fetch("left") },
      }
    end,
  "derived" =>
    result.fetch("frames").transform_values do |frame|
      frame.fetch("derivedMeasurements", {}).transform_values do |measurement|
        {
          "text" => measurement.fetch("sourceText"),
          "glyphLefts" =>
            measurement.fetch("leafBoundsLeftToRight").map do |leaf|
              leaf.fetch("left")
            end,
        }
      end
    end,
)
