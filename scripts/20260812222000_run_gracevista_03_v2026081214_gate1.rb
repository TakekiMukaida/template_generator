#!/usr/bin/env ruby
# frozen_string_literal: true

# gracevista-3の同一SHA Gate 1監査とstrict exporterを実行する。

require "digest"
require "fileutils"
require "json"
require "open3"
require "pathname"

ROOT = Pathname(__dir__).parent
VERSION = ENV.fetch("GRACEVISTA_VERSION", "2026.08.12.14")
SOURCE = ROOT.join("templates/gracevista-3", VERSION)
EVIDENCE = ROOT.join("work/gracevista-3-#{VERSION}-candidate/evidence/gate1")
INPUT = EVIDENCE.join("input/candidate.ai")
AI_SHA256 = JSON.parse(SOURCE.join("manifest.json").read)
  .dig("files", "base_templete.ai")
STATIC_AUDIT = ROOT.join("scripts/20260724_audit_gracevista_02_strict_structure.jsx")
BOUNDS_EXPORT = ROOT.join("scripts/export_text_bounds.jsx")
METADATA_EXPORT = ROOT.join("scripts/export_text_frame_metadata.jsx")
PDF_EXPORT = ROOT.join("scripts/export_ai_reference_pdf.jsx")
TEXT_NAMES = JSON.parse(SOURCE.join("gate1.config.json").read).fetch("textTargets")

def write_json(path, payload)
  FileUtils.mkdir_p(path.dirname)
  path.write("#{JSON.pretty_generate(payload)}\n")
end

def sha256(path)
  Digest::SHA256.file(path).hexdigest
end

def illustrator_document_count
  stdout, stderr, status = Open3.capture3(
    "osascript",
    "-e",
    'tell application id "com.adobe.illustrator" to return count documents',
  )
  raise "Illustrator document snapshot failed: #{stderr}" unless status.success?

  Integer(stdout.strip)
end

def escape_apple_script(value)
  value.to_s.gsub("\\", "\\\\").gsub('"', '\\"')
end

def run_jsx(jsx_path, arguments)
  escaped_jsx = escape_apple_script(jsx_path.expand_path)
  escaped_arguments = arguments.map do |argument|
    %("#{escape_apple_script(Pathname(argument).expand_path)}")
  end
  apple_script = <<~APPLESCRIPT
    with timeout of 900 seconds
      tell application id "com.adobe.illustrator" to do javascript \
        (POSIX file "#{escaped_jsx}") with arguments {#{escaped_arguments.join(', ')}}
    end timeout
  APPLESCRIPT
  stdout, stderr, status = Open3.capture3("osascript", "-e", apple_script)
  return stdout.strip if status.success?

  raise "Illustrator JSX failed #{jsx_path}: #{[stdout, stderr].join("\n")}"
end

abort("source AI SHA mismatch") unless
  sha256(SOURCE.join("base_templete.ai")) == AI_SHA256
abort("Gate 1 evidence already exists: #{EVIDENCE}") if EVIDENCE.exist?
abort("Illustrator has open user documents") unless illustrator_document_count.zero?

FileUtils.mkdir_p(INPUT.dirname)
FileUtils.cp(SOURCE.join("base_templete.ai"), INPUT, preserve: true)
author_config = EVIDENCE.join("author.config.json")
write_json(
  author_config,
  {
    "textLayer" => "テキスト",
    "textLayerByName" => {"detail" => "__dynamic_text_detail_output__"},
    "planSourceLayer" => "間取り",
    "planCleanupLayer" => "図面",
    "allowPlanSourceLayer" => true,
    "textTargets" => TEXT_NAMES.map { |name| {"name" => name} },
    "roomNameTargets" => [],
    "imageSlots" => [{"name" => "img_living"}],
    "fixedTextTargets" => [],
  },
)

static_config = EVIDENCE.join("static-audit.config.json")
static_output = EVIDENCE.join("static-audit.json")
write_json(
  static_config,
  {
    "inputAi" => INPUT.to_s,
    "authorConfig" => author_config.to_s,
    "outputJson" => static_output.to_s,
    "imageLayer" => "背景",
    "fixedEquipmentLayer" => "リフォームコンテンツ",
  },
)
calls = [
  {
    "id" => "static-structure",
    "result" => run_jsx(STATIC_AUDIT, [static_config]),
  },
]

export_directory = EVIDENCE.join("derived/export")
bounds_config = EVIDENCE.join("export-bounds.config.json")
write_json(
  bounds_config,
  {
    "inputAi" => INPUT.to_s,
    "outputJson" => export_directory.join("base_text_bounds.json").to_s,
    "targetLayer" => "__text_bounds_debug__",
    "requireName" => true,
    "layoutPolicyJson" => SOURCE.join("text_layout_policy.config.json").to_s,
    "logFile" => export_directory.join("export-bounds.log").to_s,
    "closeDocumentAfterExport" => true,
    "quitAppAtEnd" => false,
  },
)
calls << {
  "id" => "export-bounds",
  "result" => run_jsx(BOUNDS_EXPORT, [bounds_config]),
}

metadata_config = EVIDENCE.join("export-metadata.config.json")
write_json(
  metadata_config,
  {
    "inputAi" => INPUT.to_s,
    "outputJson" =>
      export_directory.join("base_templete_text_frame_metadata.json").to_s,
    "includeContents" => true,
    "includeCharacterSizeList" => true,
    "includeCharacterColorList" => true,
    "closeDocumentAfterExport" => true,
    "quitAppAtEnd" => false,
    "logFile" => export_directory.join("export-metadata.log").to_s,
  },
)
calls << {
  "id" => "export-metadata",
  "result" => run_jsx(METADATA_EXPORT, [metadata_config]),
}

pdf_config = EVIDENCE.join("clean-pdf.config.json")
write_json(
  pdf_config,
  {
    "inputAi" => INPUT.to_s,
    "outputPdf" => EVIDENCE.join("visual/candidate-clean.pdf").to_s,
  },
)
calls << {
  "id" => "clean-pdf",
  "result" => run_jsx(PDF_EXPORT, [pdf_config]),
}

abort("Illustrator leaked a document") unless illustrator_document_count.zero?
abort("source AI changed during Gate 1") unless
  sha256(SOURCE.join("base_templete.ai")) == AI_SHA256
abort("temporary AI changed during read-only audits") unless sha256(INPUT) == AI_SHA256
static_report = JSON.parse(static_output.read)
abort("Gate 1 static audit failed") unless static_report.fetch("status") == "pass"
exported_bounds = JSON.parse(export_directory.join("base_text_bounds.json").read)
exported_names = exported_bounds.fetch("textBounds").map { |entry| entry.fetch("name") }
abort("exported bounds mismatch") unless exported_names.sort == TEXT_NAMES.sort
abort("unexpected unmatched styles") unless
  exported_bounds.fetch("unmatchedStyleNames", []).empty?
abort("unexpected skipped items") unless exported_bounds.fetch("skippedItems", []).empty?

summary = {
  "schemaVersion" => 1,
  "status" => "pass",
  "version" => VERSION,
  "sourceAiSha256Before" => AI_SHA256,
  "sourceAiSha256After" => sha256(SOURCE.join("base_templete.ai")),
  "temporaryInputAiSha256" => sha256(INPUT),
  "illustratorOpenDocumentsBefore" => 0,
  "illustratorOpenDocumentsAfter" => 0,
  "calls" => calls,
  "reports" => {"static-audit.json" => static_report.fetch("status")},
  "textBoundCount" => exported_names.length,
  "fixedEquipmentLayer" => "リフォームコンテンツ",
  "sourceChangedDuringDiagnostics" => false,
  "releaseReady" => false,
}
write_json(EVIDENCE.join("gate1-illustrator-summary.json"), summary)
puts JSON.pretty_generate(summary)
