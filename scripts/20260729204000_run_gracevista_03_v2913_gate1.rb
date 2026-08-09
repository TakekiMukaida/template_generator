#!/usr/bin/env ruby
# frozen_string_literal: true

# gracevista-3 v2913の同一SHA reopened Gate 1監査・exportをlocal Illustratorで実行する。

require "digest"
require "fileutils"
require "json"
require "open3"
require "pathname"
require_relative "../lib/residential_flyer_local"

ROOT = Pathname(__dir__).parent
VERSION = ENV.fetch("GRACEVISTA_VERSION", "2026.07.29.13")
AI_SHA256 = ENV.fetch(
  "GRACEVISTA_AI_SHA256",
  "0c2c1249015dbae9ce05884c03902728902bf64435311fdd6fc6f80b70725abd",
)
SOURCE_DIR = ROOT.join("templates", "gracevista-3", VERSION)
EVIDENCE_DIR = ROOT.join(
  "work",
  "gracevista-3-#{VERSION}-candidate",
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

def illustrator_count
  stdout, stderr, status = Open3.capture3(
    "osascript",
    "-e",
    'tell application id "com.adobe.illustrator" to return count documents',
  )
  raise "Illustrator document snapshot failed: #{stderr}" unless status.success?

  Integer(stdout.strip)
end

def run_jsx(jsx_path, arguments, timeout: 900)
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
  return stdout.strip if status.success?

  raise "Illustrator JSX failed #{jsx_path}: #{[stdout, stderr].join("\n")}"
end

source_ai = SOURCE_DIR.join("base_templete.ai")
abort("candidate SHA mismatch") unless sha256(source_ai) == AI_SHA256
abort("Gate 1 evidence already exists: #{EVIDENCE_DIR}") if EVIDENCE_DIR.exist?
abort("Illustrator has open user documents") unless illustrator_count.zero?

FileUtils.mkdir_p(INPUT_AI.dirname)
FileUtils.cp(source_ai, INPUT_AI, preserve: true)
author_config = EVIDENCE_DIR.join("author.config.json")
write_json(
  author_config,
  {
    "textLayer" => "テキスト",
    "textLayerByName" => {
      "detail" => "__dynamic_text_detail_output__",
    },
    "planSourceLayer" => "間取り",
    "planCleanupLayer" => "図面",
    "textTargets" => %w[
      room_name
      renovation_summary_inline
      detail
      price
      room_size
      room_type
      walking_time
      station_name
      route_display
      life_information_name
      life_information_distance
      point1
      point2
      point3
    ].map { |name| {"name" => name} },
    "roomNameTargets" => [],
    "imageSlots" => [{"name" => "img_living"}],
    "fixedTextTargets" => [
      {"name" => "station_name_suffix", "token" => "駅"},
      {"name" => "life_information_bullets_fixed", "token" => "■"},
    ],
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
calls << {
  "id" => "static-structure",
  "result" => run_jsx(STATIC_AUDIT_JSX, [static_config]),
}

layer_output = EVIDENCE_DIR.join("strict-layers.json")
calls << {
  "id" => "strict-layers",
  "result" => run_jsx(LAYER_AUDIT_JSX, [INPUT_AI, layer_output, AI_SHA256]),
}

equipment_output = EVIDENCE_DIR.join("equipment-audit.json")
equipment_contract = JSON.parse(
  SOURCE_DIR.join("equipment_slot_contract.json").read,
)
equipment_contract.fetch("groups").each_value do |group|
  additional_component_ids = group.fetch("variants", {}).flat_map do |variant_id, variant|
    variant.fetch("componentIds", []).map do |component_id|
      "#{component_id}__#{variant_id}"
    end
  end
  group["orderedItemComponentIds"] =
    (group.fetch("orderedItemComponentIds") + additional_component_ids).uniq
end
equipment_audit_contract = EVIDENCE_DIR.join("equipment-audit-contract.json")
write_json(equipment_audit_contract, equipment_contract)
calls << {
  "id" => "equipment",
  "result" => run_jsx(
    EQUIPMENT_AUDIT_JSX,
    [
      INPUT_AI,
      equipment_audit_contract,
      equipment_output,
    ],
  ),
}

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
calls << {
  "id" => "export-bounds",
  "result" => run_jsx(BOUNDS_EXPORT_JSX, [bounds_config]),
}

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
calls << {
  "id" => "export-metadata",
  "result" => run_jsx(METADATA_EXPORT_JSX, [metadata_config]),
}

pdf_config = EVIDENCE_DIR.join("clean-pdf.config.json")
write_json(
  pdf_config,
  {
    "inputAi" => INPUT_AI.to_s,
    "outputPdf" => EVIDENCE_DIR.join("visual", "candidate-clean.pdf").to_s,
  },
)
calls << {
  "id" => "clean-pdf",
  "result" => run_jsx(PDF_EXPORT_JSX, [pdf_config]),
}

abort("Illustrator leaked a document") unless illustrator_count.zero?
abort("source AI changed during Gate 1") unless sha256(source_ai) == AI_SHA256
abort("temporary AI changed during read-only audits") unless sha256(INPUT_AI) == AI_SHA256

reports = [static_output, layer_output, equipment_output].to_h do |path|
  [path.basename.to_s, JSON.parse(path.read)]
end
failed_reports = reports.select { |_name, report| report["status"] != "pass" }
abort("Gate 1 audit failed: #{failed_reports.keys.join(', ')}") unless failed_reports.empty?

summary = {
  "schemaVersion" => 1,
  "status" => "pass",
  "version" => VERSION,
  "sourceAi" => source_ai.to_s,
  "sourceAiSha256Before" => AI_SHA256,
  "sourceAiSha256After" => sha256(source_ai),
  "temporaryInputAi" => INPUT_AI.to_s,
  "temporaryInputAiSha256" => sha256(INPUT_AI),
  "illustratorOpenDocumentsBefore" => 0,
  "illustratorOpenDocumentsAfter" => 0,
  "calls" => calls,
  "reports" => reports.transform_values { |report| report["status"] },
  "sourceChangedDuringDiagnostics" => false,
  "releaseReady" => false,
}
write_json(EVIDENCE_DIR.join("gate1-illustrator-summary.json"), summary)
puts JSON.pretty_generate(summary)
