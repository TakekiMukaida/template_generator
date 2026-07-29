#!/usr/bin/env ruby
# frozen_string_literal: true

# gracevista-05の凍結predecessorを一時コピーだけで再監査する。

require "digest"
require "fileutils"
require "json"
require "open3"
require "pathname"
require_relative "../lib/residential_flyer_local"

ROOT = Pathname(__dir__).parent
SOURCE_DIR = Pathname(
  "/Users/takekimukaida/Documents/Internship/AITech/auto-flyer/" \
    "templete_generator/work/uncommitted-template-source-archive-20260729/" \
    "templates/gracevista-5/2026.07.22.1",
)
SOURCE_AI = SOURCE_DIR.join("base_templete.ai")
SOURCE_SHA256 =
  "cb50d61ad7d2d10c90e23ca4dba05d69a9a46465faff3ae47b94d783df4be83c"
EVIDENCE_DIR = ROOT.join(
  "work",
  "gracevista-5-2026.07.29.1-candidate",
  "evidence",
  "diagnostic-predecessor-#{ENV.fetch('GRACEVISTA_DIAGNOSTIC_RUN', '2')}",
)
INPUT_AI = EVIDENCE_DIR.join("input", "predecessor.ai")
STATIC_AUDIT_JSX = ROOT.join("scripts", "20260724_audit_gracevista_02_strict_structure.jsx")
METADATA_EXPORT_JSX = ROOT.join("scripts", "export_text_frame_metadata.jsx")

TEXT_TARGETS = %w[
  room_name
  property_type
  completion_date_status_inline
  detail
  price
  room_size
  room_type
  secondary_walking_time
  secondary_station_name
  primary_access_time
  station_name
  route_display
  life_information_name
  life_information_distance
  point1
  point2
  point3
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
  javascript = <<~JAVASCRIPT.gsub("\n", " ")
    var rows = [];
    for (var index = 0; index < app.documents.length; index++) {
      var documentItem = app.documents[index];
      var path = "<unsaved>";
      try { path = documentItem.fullName.fsName; } catch (error) {}
      rows.push(path + "|saved=" + documentItem.saved);
    }
    rows.join("\\n");
  JAVASCRIPT
  stdout, stderr, status = Open3.capture3(
    "osascript",
    "-e",
    %(tell application id "com.adobe.illustrator" to do javascript "#{ResidentialFlyerLocal.escape_apple_script_string(javascript)}"),
  )
  raise "Illustrator document snapshot failed: #{stderr}" unless status.success?

  stdout.lines.map(&:strip).reject(&:empty?)
end

def run_jsx(jsx_path, arguments, source_ai, allow_failure: false)
  before_documents = illustrator_documents
  raise "Illustrator has open user documents: #{before_documents.join(', ')}" unless
    before_documents.empty?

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
  after_documents = illustrator_documents
  source_sha_after = sha256(source_ai)
  raise "Illustrator leaked a document: #{after_documents.join(', ')}" unless
    after_documents.empty?
  raise "source AI changed during diagnostic" unless source_sha_before == source_sha_after
  unless status.success? || allow_failure
    raise "Illustrator JSX failed #{jsx_path}: #{[stdout, stderr].join("\n")}"
  end

  {
    "status" => status.success? ? "pass" : "fail",
    "jsx" => jsx_path.to_s,
    "arguments" => arguments.map(&:to_s),
    "stdout" => stdout.strip,
    "stderr" => stderr.strip,
    "openDocumentsBefore" => before_documents,
    "openDocumentsAfter" => after_documents,
    "sourceSha256Before" => source_sha_before,
    "sourceSha256After" => source_sha_after,
  }
end

abort("predecessor SHA mismatch") unless sha256(SOURCE_AI) == SOURCE_SHA256
abort("diagnostic evidence already exists: #{EVIDENCE_DIR}") if EVIDENCE_DIR.exist?
abort("Illustrator has open user documents") unless illustrator_documents.empty?

FileUtils.mkdir_p(INPUT_AI.dirname)
FileUtils.cp(SOURCE_AI, INPUT_AI, preserve: true)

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
  run_jsx(STATIC_AUDIT_JSX, [static_config], SOURCE_AI, allow_failure: true),
]
static_report = JSON.parse(static_output.read)
metadata = JSON.parse(metadata_output.read)
named_frames = static_report.fetch("namedTextFrames")
selling_points = named_frames.select do |frame|
  %w[point1 point2 point3 extra_point].include?(frame.fetch("name"))
end
summary = {
  "schemaVersion" => 1,
  "status" => static_report["status"],
  "sourceAi" => SOURCE_AI.to_s,
  "sourceAiSha256Before" => SOURCE_SHA256,
  "sourceAiSha256After" => sha256(SOURCE_AI),
  "temporaryInputAi" => INPUT_AI.to_s,
  "temporaryInputAiSha256" => sha256(INPUT_AI),
  "textTargetNames" => named_frames.map { |frame| frame.fetch("name") },
  "sellingPointFrames" => selling_points,
  "metadataTextFrameCount" => metadata.fetch("textFrames").length,
  "calls" => calls,
  "sourceChangedDuringDiagnostics" => false,
  "releaseReady" => false,
}
write_json(EVIDENCE_DIR.join("summary.json"), summary)
puts JSON.pretty_generate(summary)
exit(summary["status"] == "pass" ? 0 : 1)
