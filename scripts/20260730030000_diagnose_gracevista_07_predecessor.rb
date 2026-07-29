#!/usr/bin/env ruby
# frozen_string_literal: true

# gracevista-07の凍結predecessorを一時コピーだけで再監査する。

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
    "templates/gracevista-7/2026.07.23.1",
)
SOURCE_AI = SOURCE_DIR.join("base_templete.ai")
SOURCE_SHA256 =
  "14aa03d5928485472c236e45c9b4766a5404d555e93664f481e8e45200e00332"
EVIDENCE_DIR = ROOT.join(
  "work/gracevista-7-#{VERSION}-candidate/evidence/" \
    "diagnostic-predecessor-attempt-2-full-red",
)
INPUT_AI = EVIDENCE_DIR.join("input/predecessor.ai")
STATIC_AUDIT_JSX =
  ROOT.join("scripts/20260724_audit_gracevista_02_strict_structure.jsx")
LAYER_AUDIT_JSX =
  ROOT.join("scripts/20260724_audit_gracevista_02_strict_layers.jsx")
EQUIPMENT_AUDIT_JSX = Pathname(
  "/Users/takekimukaida/Documents/Internship/AITech/auto-flyer/" \
    "templete_generator/work/gracevista-equipment-20260720/" \
    "audit_gracevista_equipment_contract.jsx",
)
METADATA_EXPORT_JSX = ROOT.join("scripts/export_text_frame_metadata.jsx")
BOUNDS_EXPORT_JSX = ROOT.join("scripts/export_text_bounds.jsx")
TEXT_TARGETS = %w[
  room_name room_number renovation_summary_inline detail price room_size
  room_type walking_time station_name route_display life_information_full
  point1 point2 point3 feature_points_full
].freeze
TEXT_LAYER_BY_NAME = {
  "renovation_summary_inline" => "背景",
}.freeze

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

def run_jsx(jsx_path, arguments, source_ai, allow_failure: false)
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
  unless status.success? || allow_failure
    raise "Illustrator JSX failed: #{stdout}\n#{stderr}"
  end

  {
    "jsx" => jsx_path.to_s,
    "success" => status.success?,
    "exitStatus" => status.exitstatus,
    "result" => stdout.strip,
    "stderr" => stderr.strip,
    "openDocumentsBefore" => before,
    "openDocumentsAfter" => after,
    "sourceSha256Before" => source_sha_before,
    "sourceSha256After" => source_sha_after,
  }
end

abort("predecessor SHA mismatch") unless sha256(SOURCE_AI) == SOURCE_SHA256
abort("diagnostic evidence already exists") if EVIDENCE_DIR.exist?
abort("Illustrator has open user documents") unless
  illustrator_documents == ["COUNT=0"]
FileUtils.mkdir_p(INPUT_AI.dirname)
FileUtils.cp(SOURCE_AI, INPUT_AI, preserve: true)

author_config = EVIDENCE_DIR.join("author.config.json")
write_json(
  author_config,
  {
    "textLayer" => "テキスト",
    "textLayerByName" => TEXT_LAYER_BY_NAME,
    "planSourceLayer" => "Layer 1",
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
bounds_config = EVIDENCE_DIR.join("bounds.config.json")
bounds_output = EVIDENCE_DIR.join("base_text_bounds.json")
write_json(
  bounds_config,
  {
    "inputAi" => INPUT_AI.to_s,
    "outputJson" => bounds_output.to_s,
    "targetLayer" => "__text_bounds_debug__",
    "requireName" => true,
    "layoutPolicyJson" => SOURCE_DIR.join("text_layout_policy.config.json").to_s,
    "logFile" => EVIDENCE_DIR.join("bounds.log").to_s,
    "closeDocumentAfterExport" => true,
    "quitAppAtEnd" => false,
  },
)
layer_output = EVIDENCE_DIR.join("strict-layers.json")
equipment_output = EVIDENCE_DIR.join("equipment-audit.json")
calls = [
  run_jsx(METADATA_EXPORT_JSX, [metadata_config], SOURCE_AI),
  run_jsx(BOUNDS_EXPORT_JSX, [bounds_config], SOURCE_AI),
  run_jsx(
    STATIC_AUDIT_JSX,
    [static_config],
    SOURCE_AI,
    allow_failure: true,
  ),
  run_jsx(
    LAYER_AUDIT_JSX,
    [INPUT_AI, layer_output, SOURCE_SHA256],
    SOURCE_AI,
    allow_failure: true,
  ),
  run_jsx(
    EQUIPMENT_AUDIT_JSX,
    [INPUT_AI, SOURCE_DIR.join("equipment_slot_contract.json"), equipment_output],
    SOURCE_AI,
    allow_failure: true,
  ),
]

static_report = JSON.parse(static_output.read)
layer_report = JSON.parse(layer_output.read)
equipment_report = JSON.parse(equipment_output.read)
metadata = JSON.parse(metadata_output.read)
point_names = %w[point1 point2 point3 feature_points_full]
selling_points = metadata.fetch("textFrames").select do |frame|
  point_names.include?(frame.fetch("name", ""))
end
life_frame = metadata.fetch("textFrames").select do |frame|
  frame.fetch("name", "") == "life_information_full"
end
summary = {
  "schemaVersion" => 1,
  "status" =>
    [static_report, layer_report, equipment_report].all? do |report|
      report.fetch("status") == "pass"
    end ? "pass" : "fail",
  "sourceAi" => SOURCE_AI.to_s,
  "sourceAiSha256Before" => SOURCE_SHA256,
  "sourceAiSha256After" => sha256(SOURCE_AI),
  "temporaryInputAi" => INPUT_AI.to_s,
  "temporaryInputAiSha256" => sha256(INPUT_AI),
  "namedTextFrames" =>
    metadata.fetch("textFrames").select do |frame|
      TEXT_TARGETS.include?(frame.fetch("name", ""))
    end,
  "sellingPointFrames" => selling_points,
  "lifeInformationFrames" => life_frame,
  "reports" => {
    "static" => static_report.fetch("status"),
    "layers" => layer_report.fetch("status"),
    "equipment" => equipment_report.fetch("status"),
  },
  "calls" => calls,
  "sourceChangedDuringDiagnostics" => false,
  "releaseReady" => false,
}
write_json(EVIDENCE_DIR.join("summary.json"), summary)
puts JSON.pretty_generate(summary)
exit(summary["status"] == "pass" ? 0 : 1)
