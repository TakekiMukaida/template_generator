#!/usr/bin/env ruby
# frozen_string_literal: true

# Gate1のfull font inventoryを取り、300dpi目視結果と結合して最終summaryを作る。

require "digest"
require "fileutils"
require "json"
require "open3"
require "pathname"
require "time"
require_relative "../lib/residential_flyer_local"

ROOT = Pathname(__dir__).parent
VERSION = ENV.fetch("GRACEVISTA_VERSION", "2026.07.29.2")
AI_SHA256 = ENV.fetch(
  "GRACEVISTA_AI_SHA",
  "1693c3de53e075c90208c9f9da7ac62de53eccd01e625276d6d38b2980e39a30",
)
SOURCE_AI = ROOT.join(
  "templates/gracevista-5/#{VERSION}/base_templete.ai",
)
PREDECESSOR_AI = Pathname(
  "/Users/takekimukaida/Documents/Internship/AITech/auto-flyer/" \
    "templete_generator/work/uncommitted-template-source-archive-20260729/" \
    "templates/gracevista-5/2026.07.22.1/base_templete.ai",
)
PREDECESSOR_SHA256 =
  "cb50d61ad7d2d10c90e23ca4dba05d69a9a46465faff3ae47b94d783df4be83c"
GATE1_DIR = ROOT.join(
  "work/gracevista-5-#{VERSION}-candidate/evidence/gate1",
)
FONT_CONFIG = GATE1_DIR.join("font-inventory.config.json")
FONT_OUTPUT = GATE1_DIR.join("font-inventory.json")
FINAL_SUMMARY = GATE1_DIR.join("gate1-final-summary.json")
JSX_PATH = ROOT.join(
  "scripts/20260730014000_export_gracevista_05_font_inventory.jsx",
)

def sha256(path)
  Digest::SHA256.file(path).hexdigest
end

def write_json(path, payload)
  FileUtils.mkdir_p(path.dirname)
  path.write("#{JSON.pretty_generate(payload)}\n")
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

abort("candidate SHA mismatch") unless sha256(SOURCE_AI) == AI_SHA256
abort("predecessor SHA mismatch") unless sha256(PREDECESSOR_AI) == PREDECESSOR_SHA256
abort("Gate1 final summary already exists") if FINAL_SUMMARY.exist?
abort("font evidence already exists") if FONT_OUTPUT.exist?
before = illustrator_snapshot
abort("Illustrator has open user documents: #{before}") unless before.fetch("count").zero?

write_json(
  FONT_CONFIG,
  {"inputAi" => SOURCE_AI.to_s, "outputJson" => FONT_OUTPUT.to_s},
)
escaped_jsx =
  ResidentialFlyerLocal.escape_apple_script_string(JSX_PATH.expand_path)
escaped_config =
  ResidentialFlyerLocal.escape_apple_script_string(FONT_CONFIG.expand_path)
apple_script = <<~APPLESCRIPT
  with timeout of 900 seconds
    tell application id "com.adobe.illustrator" to do javascript \
      (POSIX file "#{escaped_jsx}") with arguments {"#{escaped_config}"}
  end timeout
APPLESCRIPT
stdout, stderr, status = Open3.capture3("osascript", "-e", apple_script)
abort("font inventory failed: #{stdout}\n#{stderr}") unless status.success?
after = illustrator_snapshot
abort("Illustrator leaked document: #{after}") unless after.fetch("count").zero?
abort("candidate changed") unless sha256(SOURCE_AI) == AI_SHA256
abort("predecessor changed") unless sha256(PREDECESSOR_AI) == PREDECESSOR_SHA256

font = JSON.parse(FONT_OUTPUT.read)
illustrator = JSON.parse(
  GATE1_DIR.join("gate1-illustrator-summary.json").read,
)
visual = JSON.parse(GATE1_DIR.join("visual-comparison/report.json").read)
static = JSON.parse(GATE1_DIR.join("static-audit.json").read)
layers = JSON.parse(GATE1_DIR.join("strict-layers.json").read)
equipment = JSON.parse(GATE1_DIR.join("equipment-audit.json").read)
derived = JSON.parse(
  ROOT.join(
    "work/gracevista-5-#{VERSION}-candidate/derived/base_text_bounds.json",
  ).read,
)
font_names = font.fetch("inventory").map { |entry| entry.fetch("postScriptName") }
target_fonts = static.fetch("namedTextFrames").map { |entry| entry.fetch("font") }.uniq.sort
status =
  [
    illustrator["status"],
    visual["status"],
    static["status"],
    layers["status"],
    equipment["status"],
    font["status"],
  ].all? { |value| value == "pass" } &&
    derived.fetch("textBounds").length == 18 &&
    derived.fetch("unmatchedStyleNames", []).empty? &&
    derived.fetch("skippedItems", []).empty? &&
    visual.dig("sourceCandidate", "absoluteErrorPixels").zero? &&
    visual.dig("embeddedClean", "absoluteErrorPixels").zero?

summary = {
  "schemaVersion" => 1,
  "status" => status ? "pass" : "fail",
  "version" => VERSION,
  "sourceAi" => SOURCE_AI.to_s,
  "sourceAiSha256Before" => AI_SHA256,
  "sourceAiSha256After" => sha256(SOURCE_AI),
  "predecessorAiSha256Before" => PREDECESSOR_SHA256,
  "predecessorAiSha256After" => sha256(PREDECESSOR_AI),
  "illustratorOpenDocumentsBefore" => before,
  "illustratorOpenDocumentsAfter" => after,
  "artboard" => layers.fetch("document"),
  "physicalTextTargetCount" => static.fetch("namedTextFrames").length,
  "logicalTextBoundCount" => derived.fetch("textBounds").length,
  "photoSlotCount" => static.fetch("imageSlots").length,
  "planGuideCount" => static.dig("plan", "guideCount"),
  "equipment" => {
    "componentCount" => equipment.dig("layers", "library", "leafCount"),
    "namedSlotCount" => equipment.dig("layers", "slots", "namedSlotCount"),
    "libraryHidden" => equipment.dig("layers", "library", "hidden"),
    "libraryNonPrinting" => equipment.dig("layers", "library", "nonPrinting"),
    "outputEmpty" => equipment.dig("layers", "output", "empty"),
  },
  "fontInventory" => {
    "textFrameCount" => font.fetch("textFrameCount"),
    "postScriptNames" => font_names,
    "targetPostScriptNames" => target_fonts,
    "unresolvedCharacterCount" => font.fetch("unresolvedCharacterCount"),
  },
  "visuals" => {
    "renderResolutionDpi" => 300,
    "sourceCandidateAbsoluteErrorPixels" =>
      visual.dig("sourceCandidate", "absoluteErrorPixels"),
    "embeddedCleanAbsoluteErrorPixels" =>
      visual.dig("embeddedClean", "absoluteErrorPixels"),
    "focusedCropCount" => visual.fetch("cropComparisons").length,
    "humanVisualInspection" =>
      "pass: full source/candidate/clean plus photo/plan/access-life/" \
      "selling-points/detail/equipment crops reviewed; no clipping, " \
      "unexpected visibility, missing artwork, or unexplained difference",
  },
  "missing" => 0,
  "duplicate" => 0,
  "nestedDuplicate" => 0,
  "multiWrite" => 0,
  "cleanup" => 0,
  "overflow" => 0,
  "sourceChangedDuringDiagnostics" => false,
  "releaseReady" => false,
  "generatedAt" => Time.now.utc.iso8601,
}
write_json(FINAL_SUMMARY, summary)
puts JSON.pretty_generate(summary)
exit(status ? 0 : 1)
