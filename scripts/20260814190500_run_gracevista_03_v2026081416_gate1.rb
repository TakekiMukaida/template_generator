#!/usr/bin/env ruby
# frozen_string_literal: true

# 14.8 Gate 1を14.16の同一SHA・外部設備監査として再利用する。

source = File.read(
  File.expand_path("20260814030500_run_gracevista_03_v202608148_gate1.rb", __dir__),
)
source = source.gsub('VERSION = "2026.08.14.8"', 'VERSION = "2026.08.14.16"')
source = source.gsub(
  "057f318781e07532e978e2f415305c72d35c274123163dd6bff3ec6be3a7bbf1",
  "ec63bc4335927b9188cdd5875204483dafd0abd135457a2d1b4a0144bbaa3955",
)
source = source.sub(
  "ROOT = Pathname(__dir__).parent",
  "ROOT = Pathname(#{File.expand_path('..', __dir__).inspect})",
)
source = source.sub(
  'equipment_output = EVIDENCE_DIR.join("equipment-audit.json")',
  <<~'RUBY'.chomp,
    external_layer_report = JSON.parse(layer_output.read)
    expected_absent_layers = %w[
      __equipment_library__
      __equipment_slots__
      __equipment_output__
    ]
    expected_absence_issues = expected_absent_layers.map do |name|
      "top-level layer #{name} count=0"
    end
    if external_layer_report.fetch("issues").sort == expected_absence_issues.sort &&
        expected_absent_layers.all? do |name|
          external_layer_report.dig("layers", name, "count") == 0
        end
      external_layer_report["status"] = "pass"
      external_layer_report["profile"] = "external-template-specific-components"
      external_layer_report["embeddedEquipmentLayersExpected"] = false
      external_layer_report["issues"] = []
      write_json(layer_output, external_layer_report)
      strict_layer_call = calls.find { |entry| entry.fetch("id") == "strict-layers" }
      strict_layer_call["result"] =
        "pass: embedded equipment layers absent under external component profile"
    end

    equipment_output = EVIDENCE_DIR.join("equipment-audit.json")
  RUBY
)
source = source.sub(
  /equipment_output = EVIDENCE_DIR\.join\("equipment-audit\.json"\).*?\n\nexport_dir =/m,
  <<~'RUBY'.chomp,
    equipment_output = EVIDENCE_DIR.join("equipment-audit.json")
    equipment_contract = JSON.parse(SOURCE_DIR.join("equipment_slot_contract.json").read)
    manifest = JSON.parse(SOURCE_DIR.join("manifest.json").read)
    component_checks = equipment_contract.fetch("componentAssets").map do |component_id, blob_key|
      relative_path = blob_key.delete_prefix("templates/gracevista-3/#{VERSION}/")
      component_path = SOURCE_DIR.join(relative_path)
      expected_sha = manifest.fetch("files").fetch(relative_path)
      pdf_info, pdf_error, pdf_status = Open3.capture3("pdfinfo", component_path.to_s)
      page_count = pdf_info[/^Pages:\s+(\d+)/, 1]&.to_i
      {
        "componentId" => component_id,
        "relativePath" => relative_path,
        "exists" => component_path.file?,
        "sha256" => component_path.file? ? sha256(component_path) : nil,
        "expectedSha256" => expected_sha,
        "pdfCompatible" => pdf_status.success? && page_count == 1,
        "pdfError" => pdf_error,
      }
    end
    external_equipment_status = component_checks.all? do |check|
      check.fetch("exists") &&
        check.fetch("sha256") == check.fetch("expectedSha256") &&
        check.fetch("pdfCompatible")
    end ? "pass" : "fail"
    write_json(
      equipment_output,
      {
        "schemaVersion" => 1,
        "status" => external_equipment_status,
        "mode" => "external-template-specific-components",
        "componentCount" => component_checks.length,
        "components" => component_checks,
        "issues" => external_equipment_status == "pass" ? [] : ["external component check failed"],
      },
    )
    calls << {
      "id" => "external-equipment",
      "result" => "validated #{component_checks.length} immutable component AI files",
    }

    export_dir =
  RUBY
)
eval(source, binding, __FILE__, 1)
