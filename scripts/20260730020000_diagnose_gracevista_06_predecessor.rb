#!/usr/bin/env ruby
# frozen_string_literal: true

# gracevista-06の凍結predecessorを一時コピーだけで再監査する。

require "digest"
require "fileutils"
require "json"
require "open3"
require "pathname"
require_relative "../lib/residential_flyer_local"

ROOT = Pathname(__dir__).parent
VERSION = "2026.07.30.1"
SOURCE_DIR = Pathname(
  "/Users/takekimukaida/Documents/Internship/AITech/auto-flyer/" \
    "templete_generator/work/uncommitted-template-source-archive-20260729/" \
    "templates/gracevista-6/2026.07.22.1",
)
SOURCE_AI = SOURCE_DIR.join("base_templete.ai")
SOURCE_SHA256 =
  "6c5df513d34bf0273f75c3e69886a1f8592099fc8f1806de1f05ce311e44d2fd"
EVIDENCE_DIR = ROOT.join(
  "work/gracevista-6-#{VERSION}-candidate/evidence/diagnostic-predecessor",
)
INPUT_AI = EVIDENCE_DIR.join("input/predecessor.ai")
STATIC_AUDIT_JSX =
  ROOT.join("scripts/20260724_audit_gracevista_02_strict_structure.jsx")
METADATA_EXPORT_JSX = ROOT.join("scripts/export_text_frame_metadata.jsx")
TEXT_TARGETS = %w[
  room_name property_type completion_date_status_inline detail price
  room_size room_type walking_time station_name route_display
  life_information_name life_information_distance point1 point2 point3
  extra_point
].freeze

def sha256(path)
  Digest::SHA256.file(path).hexdigest
end

def write_json(path, payload)
  FileUtils.mkdir_p(path.dirname)
  path.write("#{JSON.pretty_generate(payload)}\n")
end

def illustrator_documents
  javascript = <<~JAVASCRIPT.gsub("\n", "")
    (function(){
      var rows=["COUNT="+app.documents.length];
      for(var index=0;index<app.documents.length;index++){
        var documentItem=app.documents[index],path="<unsaved>";
        try{path=documentItem.fullName.fsName;}catch(error){}
        rows.push(path+"|saved="+documentItem.saved);
      }
      return rows.join(String.fromCharCode(10));
    })()
  JAVASCRIPT
  escaped = javascript.gsub("\\", "\\\\\\\\").gsub('"', '\\"')
  stdout, stderr, status = Open3.capture3(
    "osascript",
    "-e",
    "tell application id \"com.adobe.illustrator\" to do javascript \"#{escaped}\"",
  )
  raise "Illustrator document snapshot failed: #{stderr}" unless status.success?

  stdout.lines.map(&:strip).reject(&:empty?)
end

def run_jsx(jsx_path, arguments, source_ai)
  before = illustrator_documents
  raise "Illustrator has open user documents: #{before}" unless before == ["COUNT=0"]
  source_sha_before = sha256(source_ai)
  escaped_jsx =
    ResidentialFlyerLocal.escape_apple_script_string(jsx_path.expand_path)
  escaped_arguments = arguments.map do |argument|
    %("#{ResidentialFlyerLocal.escape_apple_script_string(Pathname(argument).expand_path)}")
  end
  apple_script = <<~APPLESCRIPT
    with timeout of 900 seconds
      tell application id "com.adobe.illustrator" to do javascript \
        (POSIX file "#{escaped_jsx}") with arguments {#{escaped_arguments.join(', ')}}
    end timeout
  APPLESCRIPT
  stdout, stderr, status = Open3.capture3("osascript", "-e", apple_script)
  after = illustrator_documents
  source_sha_after = sha256(source_ai)
  raise "Illustrator leaked a document: #{after}" unless after == ["COUNT=0"]
  raise "source AI changed during diagnostic" unless source_sha_before == source_sha_after
  raise "Illustrator JSX failed: #{stdout}\n#{stderr}" unless status.success?

  {
    "jsx" => jsx_path.to_s,
    "result" => stdout.strip,
    "stderr" => stderr.strip,
    "openDocumentsBefore" => before,
    "openDocumentsAfter" => after,
    "sourceSha256Before" => source_sha_before,
    "sourceSha256After" => source_sha_after,
  }
end

abort("predecessor SHA mismatch") unless sha256(SOURCE_AI) == SOURCE_SHA256
abort("Illustrator has open user documents") unless
  illustrator_documents == ["COUNT=0"]
FileUtils.mkdir_p(INPUT_AI.dirname)
if INPUT_AI.exist?
  abort("diagnostic input SHA mismatch") unless sha256(INPUT_AI) == SOURCE_SHA256
else
  FileUtils.cp(SOURCE_AI, INPUT_AI, preserve: true)
end

author_config = EVIDENCE_DIR.join("author.config.json")
write_json(
  author_config,
  {
    "textLayer" => "テキスト",
    "planSourceLayer" => "間取り",
    "allowPlanSourceLayer" => true,
    "planCleanupLayer" => "図面",
    "textTargets" => TEXT_TARGETS.map { |name| {"name" => name} },
    "roomNameTargets" => [],
    "imageSlots" => [{"name" => "img_living"}],
    "fixedTextTargets" => [],
  },
)
static_config = EVIDENCE_DIR.join("static-audit.config.json")
static_output = EVIDENCE_DIR.join("static-audit.json")
write_json(
  static_config,
  {
    "inputAi" => INPUT_AI.to_s,
    "authorConfig" => author_config.to_s,
    "outputJson" => static_output.to_s,
    "imageLayer" => "背景",
    "fixedEquipmentLayer" => "改修済み設備",
  },
)
metadata_config = EVIDENCE_DIR.join("metadata.config.json")
metadata_output = EVIDENCE_DIR.join("text-frame-metadata.json")
write_json(
  metadata_config,
  {
    "inputAi" => INPUT_AI.to_s,
    "outputJson" => metadata_output.to_s,
    "includeContents" => true,
    "includeCharacterSizeList" => true,
    "includeCharacterColorList" => true,
    "closeDocumentAfterExport" => true,
    "quitAppAtEnd" => false,
    "logFile" => EVIDENCE_DIR.join("metadata.log").to_s,
  },
)
calls = [
  run_jsx(METADATA_EXPORT_JSX, [metadata_config], SOURCE_AI),
  run_jsx(STATIC_AUDIT_JSX, [static_config], SOURCE_AI),
]
static_report = JSON.parse(static_output.read)
metadata = JSON.parse(metadata_output.read)
selling_points = metadata.fetch("textFrames").select do |frame|
  %w[point1 point2 point3 extra_point].include?(frame.fetch("name", ""))
end
summary = {
  "schemaVersion" => 1,
  "status" => static_report.fetch("status"),
  "sourceAi" => SOURCE_AI.to_s,
  "sourceAiSha256Before" => SOURCE_SHA256,
  "sourceAiSha256After" => sha256(SOURCE_AI),
  "temporaryInputAi" => INPUT_AI.to_s,
  "temporaryInputAiSha256" => sha256(INPUT_AI),
  "sellingPointFrames" => selling_points,
  "calls" => calls,
  "sourceChangedDuringDiagnostics" => false,
  "releaseReady" => false,
}
write_json(EVIDENCE_DIR.join("summary.json"), summary)
puts JSON.pretty_generate(summary)
exit(summary["status"] == "pass" ? 0 : 1)
