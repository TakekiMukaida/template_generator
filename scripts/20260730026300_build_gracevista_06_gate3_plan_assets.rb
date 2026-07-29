#!/usr/bin/env ruby
# frozen_string_literal: true

require "digest"
require "fileutils"
require "json"
require "open3"
require "pathname"
require_relative "../lib/residential_flyer_local"

ROOT = Pathname(__dir__).parent
VERSION = ENV.fetch("GRACEVISTA_VERSION", "2026.07.30.2")
OUTPUT_DIR = ROOT.join(
  "work/gracevista-6-#{VERSION}-candidate/evidence/gate3/assets",
)
PORTRAIT = OUTPUT_DIR.join("plan-portrait.ai")
LANDSCAPE = OUTPUT_DIR.join("plan-landscape.ai")
JSX = ROOT.join(
  "scripts/20260730026200_build_gracevista_06_gate3_plan_assets.jsx",
)

def snapshot
  stdout, stderr, status = Open3.capture3(
    "osascript",
    "-e",
    'tell application id "com.adobe.illustrator" to do javascript ' \
      '"\"COUNT=\"+app.documents.length"',
  )
  raise "Illustrator snapshot failed: #{stderr}" unless status.success?

  stdout.strip
end

abort("Illustrator has open documents") unless snapshot == "COUNT=0"
FileUtils.mkdir_p(OUTPUT_DIR)
unless PORTRAIT.file? && LANDSCAPE.file?
  escaped_jsx = ResidentialFlyerLocal.escape_apple_script_string(JSX.expand_path)
  arguments = [
    PORTRAIT.file? ? "" : PORTRAIT.expand_path.to_s,
    LANDSCAPE.file? ? "" : LANDSCAPE.expand_path.to_s,
  ].map do |path|
    %("#{ResidentialFlyerLocal.escape_apple_script_string(path)}")
  end
  apple_script = <<~APPLESCRIPT
    with timeout of 900 seconds
      tell application id "com.adobe.illustrator" to do javascript \
        (POSIX file "#{escaped_jsx}") with arguments {#{arguments.join(', ')}}
    end timeout
  APPLESCRIPT
  stdout, stderr, status = Open3.capture3("osascript", "-e", apple_script)
  abort("plan asset build failed: #{stdout}\n#{stderr}") unless status.success?
end
abort("Illustrator leaked documents") unless snapshot == "COUNT=0"
abort("portrait asset missing") unless PORTRAIT.file?
abort("landscape asset missing") unless LANDSCAPE.file?
summary = {
  "schemaVersion" => 1,
  "status" => "pass",
  "strokeProfile" => {
    "outerPt" => 1,
    "internalPt" => 0.5,
    "purpose" =>
      "realistic plan line weights that exercise contain placement " \
      "without synthetic thick-stroke inflation",
  },
  "portrait" => {
    "path" => PORTRAIT.to_s,
    "sha256" => Digest::SHA256.file(PORTRAIT).hexdigest,
    "sizeBytes" => PORTRAIT.size,
    "artboard" => "595x842",
  },
  "landscape" => {
    "path" => LANDSCAPE.to_s,
    "sha256" => Digest::SHA256.file(LANDSCAPE).hexdigest,
    "sizeBytes" => LANDSCAPE.size,
    "artboard" => "842x595",
  },
  "illustratorOpenDocumentsBefore" => 0,
  "illustratorOpenDocumentsAfter" => 0,
  "releaseReady" => false,
}
OUTPUT_DIR.join("plan-assets-summary.json").write(
  "#{JSON.pretty_generate(summary)}\n",
)
puts JSON.pretty_generate(summary)
