#!/usr/bin/env ruby
# frozen_string_literal: true

# gracevista-5 v291の同一SHA reopened Gate 1監査・exportをlocal Illustratorで実行する。

require "digest"
require "fileutils"
require "json"
require "open3"
require "pathname"
require_relative "../lib/residential_flyer_local"

ROOT = Pathname(__dir__).parent
VERSION = ENV.fetch("GRACEVISTA_VERSION", "2026.07.29.2")
AI_SHA256 = ENV.fetch(
  "GRACEVISTA_AI_SHA",
  "1693c3de53e075c90208c9f9da7ac62de53eccd01e625276d6d38b2980e39a30",
)
PREDECESSOR_AI = Pathname(
  "/Users/takekimukaida/Documents/Internship/AITech/auto-flyer/" \
    "templete_generator/work/uncommitted-template-source-archive-20260729/" \
    "templates/gracevista-5/2026.07.22.1/base_templete.ai",
)
PREDECESSOR_SHA256 =
  "cb50d61ad7d2d10c90e23ca4dba05d69a9a46465faff3ae47b94d783df4be83c"
SOURCE_DIR = ROOT.join("templates", "gracevista-5", VERSION)
EVIDENCE_DIR = ROOT.join(
  "work",
  "gracevista-5-#{VERSION}-candidate",
  "evidence",
  "gate1",
)
INPUT_AI = EVIDENCE_DIR.join("input", "candidate.ai")
STATIC_AUDIT_JSX = ROOT.join("scripts", "20260724_audit_gracevista_02_strict_structure.jsx")
LAYER_AUDIT_JSX = ROOT.join("scripts", "20260724_audit_gracevista_02_strict_layers.jsx")
EQUIPMENT_AUDIT_JSX = Pathname(
  "/Users/takekimukaida/Documents/Internship/AITech/auto-flyer/" \
    "templete_generator/work/gracevista-equipment-20260720/" \
    "audit_gracevista_equipment_contract.jsx",
)
BOUNDS_EXPORT_JSX = ROOT.join("scripts", "export_text_bounds.jsx")
METADATA_EXPORT_JSX = ROOT.join("scripts", "export_text_frame_metadata.jsx")
PDF_EXPORT_JSX = ROOT.join("scripts", "export_ai_reference_pdf.jsx")

def write_json(path, payload)
  FileUtils.mkdir_p(path.dirname)
  path.write("#{JSON.pretty_generate(payload)}\n")
end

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
  count = Integer(lines.shift.to_s.delete_prefix("count="))
  {
    "count" => count,
    "documents" => lines.reject(&:empty?).map do |line|
      path, saved = line.split("|saved=", 2)
      {"path" => path, "saved" => saved == "true"}
    end,
  }
end

def run_jsx(jsx_path, arguments, source_ai, timeout: 900)
  before = illustrator_snapshot
  raise "Illustrator has open documents before #{jsx_path}: #{before}" unless
    before.fetch("count").zero?
  source_sha_before = sha256(source_ai)
  escaped_jsx =
    ResidentialFlyerLocal.escape_apple_script_string(jsx_path.expand_path)
  escaped_arguments = arguments.map do |argument|
    %("#{ResidentialFlyerLocal.escape_apple_script_string(Pathname(argument).expand_path)}")
  end
  apple_script = <<~APPLESCRIPT
    with timeout of #{timeout} seconds
      tell application id "com.adobe.illustrator" to do javascript \
        (POSIX file "#{escaped_jsx}") with arguments {#{escaped_arguments.join(', ')}}
    end timeout
  APPLESCRIPT
  stdout, stderr, status = Open3.capture3("osascript", "-e", apple_script)
  after = illustrator_snapshot
  source_sha_after = sha256(source_ai)
  raise "Illustrator leaked a document after #{jsx_path}: #{after}" unless
    after.fetch("count").zero?
  raise "source changed during #{jsx_path}" unless source_sha_before == source_sha_after
  unless status.success?
    raise "Illustrator JSX failed #{jsx_path}: #{[stdout, stderr].join("\n")}"
  end
  {
    "jsx" => jsx_path.to_s,
    "result" => stdout.strip,
    "stderr" => stderr.strip,
    "openDocumentsBefore" => before,
    "openDocumentsAfter" => after,
    "sourceAiSha256Before" => source_sha_before,
    "sourceAiSha256After" => source_sha_after,
  }
end

source_ai = SOURCE_DIR.join("base_templete.ai")
abort("candidate SHA mismatch") unless sha256(source_ai) == AI_SHA256
abort("predecessor SHA mismatch") unless sha256(PREDECESSOR_AI) == PREDECESSOR_SHA256
abort("Gate 1 evidence already exists: #{EVIDENCE_DIR}") if EVIDENCE_DIR.exist?
abort("Illustrator has open user documents") unless
  illustrator_snapshot.fetch("count").zero?

FileUtils.mkdir_p(INPUT_AI.dirname)
FileUtils.cp(source_ai, INPUT_AI, preserve: true)
text_targets = JSON.parse(
  SOURCE_DIR.join("gate1.config.json").read,
).fetch("textTargets")
author_config = EVIDENCE_DIR.join("author.config.json")
write_json(
  author_config,
  {
    "textLayer" => "テキスト",
    "planSourceLayer" => "間取り",
    "allowPlanSourceLayer" => true,
    "planCleanupLayer" => "図面",
    "textTargets" => text_targets.map { |name| {"name" => name} },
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
calls = []
calls << run_jsx(STATIC_AUDIT_JSX, [static_config], source_ai)

layer_output = EVIDENCE_DIR.join("strict-layers.json")
calls << run_jsx(
  LAYER_AUDIT_JSX,
  [INPUT_AI, layer_output, AI_SHA256],
  source_ai,
)

equipment_output = EVIDENCE_DIR.join("equipment-audit.json")
calls << run_jsx(
  EQUIPMENT_AUDIT_JSX,
  [
    INPUT_AI,
    SOURCE_DIR.join("equipment_slot_contract.json"),
    equipment_output,
  ],
  source_ai,
)

export_dir = EVIDENCE_DIR.join("derived", "export")
bounds_config = EVIDENCE_DIR.join("export-bounds.config.json")
write_json(
  bounds_config,
  {
    "inputAi" => INPUT_AI.to_s,
    "outputJson" => export_dir.join("base_text_bounds.json").to_s,
    "targetLayer" => "__text_bounds_debug__",
    "requireName" => true,
    "layoutPolicyJson" =>
      SOURCE_DIR.join("text_layout_policy.config.json").to_s,
    "logFile" => export_dir.join("export-bounds.log").to_s,
    "closeDocumentAfterExport" => true,
    "quitAppAtEnd" => false,
  },
)
calls << run_jsx(BOUNDS_EXPORT_JSX, [bounds_config], source_ai)

metadata_config = EVIDENCE_DIR.join("export-metadata.config.json")
write_json(
  metadata_config,
  {
    "inputAi" => INPUT_AI.to_s,
    "outputJson" =>
      export_dir.join("base_templete_text_frame_metadata.json").to_s,
    "includeContents" => true,
    "includeCharacterSizeList" => true,
    "includeCharacterColorList" => true,
    "closeDocumentAfterExport" => true,
    "quitAppAtEnd" => false,
    "logFile" => export_dir.join("export-metadata.log").to_s,
  },
)
calls << run_jsx(METADATA_EXPORT_JSX, [metadata_config], source_ai)

pdf_config = EVIDENCE_DIR.join("clean-pdf.config.json")
write_json(
  pdf_config,
  {
    "inputAi" => INPUT_AI.to_s,
    "outputPdf" => EVIDENCE_DIR.join("visual", "candidate-clean.pdf").to_s,
  },
)
calls << run_jsx(PDF_EXPORT_JSX, [pdf_config], source_ai)

abort("source AI changed during Gate 1") unless sha256(source_ai) == AI_SHA256
abort("predecessor changed during Gate 1") unless
  sha256(PREDECESSOR_AI) == PREDECESSOR_SHA256
abort("temporary AI changed during read-only audits") unless sha256(INPUT_AI) == AI_SHA256

reports = [static_output, layer_output, equipment_output].to_h do |path|
  [path.basename.to_s, JSON.parse(path.read)]
end
failed_reports = reports.select { |_name, report| report["status"] != "pass" }
abort("Gate 1 audit failed: #{failed_reports.keys.join(', ')}") unless failed_reports.empty?

metadata = JSON.parse(
  export_dir.join("base_templete_text_frame_metadata.json").read,
)
font_inventory = metadata.fetch("textFrames").flat_map do |frame|
  frame.fetch("characterFontList", frame.fetch("fontNames", []))
end.compact.uniq.sort
summary = {
  "schemaVersion" => 1,
  "status" => "pass",
  "version" => VERSION,
  "sourceAi" => source_ai.to_s,
  "sourceAiSha256Before" => AI_SHA256,
  "sourceAiSha256After" => sha256(source_ai),
  "predecessorAiSha256Before" => PREDECESSOR_SHA256,
  "predecessorAiSha256After" => sha256(PREDECESSOR_AI),
  "temporaryInputAi" => INPUT_AI.to_s,
  "temporaryInputAiSha256" => sha256(INPUT_AI),
  "illustratorOpenDocumentsBefore" => {"count" => 0, "documents" => []},
  "illustratorOpenDocumentsAfter" => illustrator_snapshot,
  "calls" => calls,
  "reports" => reports.transform_values { |report| report["status"] },
  "fontInventory" => font_inventory,
  "sourceChangedDuringDiagnostics" => false,
  "releaseReady" => false,
}
write_json(EVIDENCE_DIR.join("gate1-illustrator-summary.json"), summary)
puts JSON.pretty_generate(summary)
