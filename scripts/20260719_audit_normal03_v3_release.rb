#!/usr/bin/env ruby
# frozen_string_literal: true

require "digest"
require "json"
require "open3"
require "pathname"

bundle = Pathname.new(ARGV.fetch(0)).expand_path
source_commit = ARGV[1]
evidence = bundle.join("evidence")
issues = []
checks = {}

def read_json(path)
  JSON.parse(path.read)
end

def add_issue(issues, condition, message)
  issues << message unless condition
end

base_ai_sha = Digest::SHA256.file(bundle.join("base_templete.ai")).hexdigest
checks["baseAiSha256"] = base_ai_sha

gate = read_json(evidence.join("gate1-static-illustrator-audit.json"))
add_issue(issues, gate["status"] == "pass" && gate["issues"] == [], "Gate 1 failed")
add_issue(issues, gate["totalCanonicalContractCount"] == 18, "canonical contract count is not 18")
add_issue(issues, gate.dig("textContract", "namedBoundsCount") == 17, "named TextFrame bounds count is not 17")
add_issue(issues, gate.dig("photoContract", "expectedCount") == 4, "photo contract count is not 4")
add_issue(issues, gate.dig("planContract", "count") == 1, "plan contract count is not 1")
checks["gate1"] = gate.slice("status", "totalCanonicalContractCount", "issues")

quality = read_json(evidence.join("final-2026.07.19.3", "source-quality-audit.json"))
fixed_contract = read_json(bundle.join("fixed_raster_contract.json"))
fixed_names = quality.fetch("rasterCandidates").map { |record| record.fetch("name") }.grep(/^fixed_/).sort
contract_names = fixed_contract.fetch("items").map { |record| record.fetch("id") }.sort
add_issue(issues, quality["status"] == "pass", "source quality audit failed")
add_issue(issues, quality.fetch("sourceHanSansJPFrames").empty?, "SourceHanSansJP remains in final source")
add_issue(issues, fixed_names == contract_names, "fixed raster audit does not match contract")
checks["sourceQuality"] = {
  "status" => quality["status"],
  "sourceHanSansJPFrameCount" => quality.fetch("sourceHanSansJPFrames").length,
  "fixedRasterNames" => fixed_names,
}

fixture_names = %w[short-detail source-265 dev-294 long-detail]
text_fixture_checks = {}
fixture_names.each do |name|
  run = read_json(evidence.join("text-fixtures", name, "run-report.json"))
  adjusted = read_json(evidence.join("text-fixtures", name, "output", "adjusted_text_bounds.json"))
  fit_failures = adjusted.fetch("items").filter_map { |key, item| key unless item["fits"] == true }
  add_issue(issues, run["status"] == "pass" && run["warningFree"] == true, "text fixture #{name} failed")
  add_issue(issues, run.dig("template", "baseAiSha256") == base_ai_sha, "text fixture #{name} used another AI")
  add_issue(issues, run.dig("text", "issues") == [], "text fixture #{name} has text issues")
  add_issue(issues, fit_failures.empty?, "text fixture #{name} has fits=false: #{fit_failures.join(', ')}")
  text_fixture_checks[name] = {
    "status" => run["status"],
    "warningFree" => run["warningFree"],
    "fitFailures" => fit_failures,
  }
end

comparison = read_json(evidence.join("final-2026.07.19.3", "field-comparison.json"))
detail_checks = {}
comparison.fetch("fixtures").each do |name, fixture|
  detail = fixture.dig("fields", "detail")
  render = fixture.fetch("detailRender")
  add_issue(issues, detail["fits"] == true, "detail #{name} does not fit")
  add_issue(issues, detail.fetch("finalFontSize").between?(5.5, 7), "detail #{name} is outside 5.5-7 pt")
  add_issue(issues, detail["leading"] == 8, "detail #{name} leading is not 8 pt")
  add_issue(issues, render["fullTextRendered"] == true, "detail #{name} is not fully rendered")
  add_issue(issues, render["pdftotextStderr"].empty?, "detail #{name} pdftotext warning")
  detail_checks[name] = {
    "characterCount" => detail["characterCount"],
    "fontSize" => detail["finalFontSize"],
    "leading" => detail["leading"],
    "actualWrappedLineCount" => render["actualWrappedLineCount"],
    "fits" => detail["fits"],
    "fullTextRendered" => render["fullTextRendered"],
  }
end

dev_fields = comparison.dig("fixtures", "dev-294", "fields")
add_issue(issues, dev_fields.dig("room_size", "fits") == true, "DEV room_size still fails")
add_issue(issues, dev_fields.dig("room_size", "finalFontSize") == 22.506, "DEV room_size size changed")
add_issue(issues, dev_fields.dig("railway", "finalFontSize") == dev_fields.dig("line", "finalFontSize"), "route sizes differ")
add_issue(issues, dev_fields.dig("point2", "finalFontSize") == dev_fields.dig("point3", "finalFontSize"), "point sizes differ")
add_issue(issues, dev_fields.dig("station_name", "finalFontSize") > comparison.dig("baseline", "fields", "station_name", "finalFontSize"), "station name was not enlarged")
checks["textFixtures"] = text_fixture_checks
checks["detailFixtures"] = detail_checks
checks["devTypography"] = {
  "roomSize" => dev_fields.dig("room_size", "finalFontSize"),
  "railway" => dev_fields.dig("railway", "finalFontSize"),
  "line" => dev_fields.dig("line", "finalFontSize"),
  "point2" => dev_fields.dig("point2", "finalFontSize"),
  "point3" => dev_fields.dig("point3", "finalFontSize"),
  "stationName" => dev_fields.dig("station_name", "finalFontSize"),
}

equipment = read_json(evidence.join("equipment-fixtures-final", "run-report.json"))
expected_equipment = {
  "source-reference" => 12,
  "normal" => 8,
  "long-text-empty" => 3,
  "empty" => 0,
  "equipment-seven" => 13,
}
actual_equipment = {}
equipment.fetch("cases").each do |record|
  actual_equipment[record.fetch("kind")] = record.dig("audit", "componentCount")
  cleanup = record.dig("audit", "cleanup") || {}
  add_issue(issues, record["status"] == "pass" && record["warningFree"] == true, "equipment #{record['kind']} failed")
  add_issue(issues, cleanup["libraryRemoved"] == true && cleanup["slotsRemoved"] == true, "equipment #{record['kind']} cleanup failed")
end
add_issue(issues, equipment["status"] == "pass", "equipment aggregate failed")
add_issue(issues, actual_equipment == expected_equipment, "equipment fixture counts differ")
add_issue(issues, equipment.dig("baseAi", "sha256") == base_ai_sha, "equipment fixtures used another AI")
checks["equipment"] = { "status" => equipment["status"], "counts" => actual_equipment }

property = read_json(evidence.join("property-version-final", "run-report.json"))
property_checks = {}
property.fetch("cases").each do |record|
  cleanup = record.dig("audit", "cleanup") || {}
  add_issue(issues, record["status"] == "pass" && record["warningFree"] == true, "property #{record['caseKey']} failed")
  %w[libraryRemoved slotsRemoved sourceReferenceRemoved slotGuideRemoved].each do |key|
    add_issue(issues, cleanup[key] == true, "property #{record['caseKey']} cleanup #{key} failed")
  end
  add_issue(issues, cleanup["libraryVariantsRemoved"] == { "RENOVATION" => 0, "REFORM" => 0 }, "property #{record['caseKey']} variants remain")
  property_checks[record.fetch("caseKey")] = {
    "status" => record["status"],
    "outputItemCount" => record.dig("audit", "outputItemCount"),
    "cleanup" => cleanup,
  }
end
add_issue(issues, property["status"] == "pass", "property aggregate failed")
add_issue(issues, property.dig("baseAi", "sha256") == base_ai_sha, "property fixtures used another AI")
checks["propertyVersion"] = property_checks

unaffected = read_json(evidence.join("comparison-source-final", "unaffected-regions.json"))
unaffected.each do |name, record|
  next if name == "schemaVersion"
  add_issue(issues, record["withinRasterTolerance"] == true, "unaffected region #{name} changed")
end
checks["unaffectedVisualRegions"] = unaffected

baseline_warning = evidence.join("baseline-2026.07.19.2", "local-raster.stderr.log").read.lines.map(&:strip).reject(&:empty?)
add_issue(issues, baseline_warning == ["Syntax Warning: Invalid Font Weight"], "baseline font warning evidence changed")
stderr_violations = Dir.glob(evidence.join("**", "*.stderr.log").to_s).sort.reject do |path|
  path.include?("/baseline-2026.07.19.2/")
end.select { |path| File.size(path).positive? }
add_issue(issues, stderr_violations.empty?, "non-empty final stderr: #{stderr_violations.join(', ')}")

diagnostic_pattern = /\[(?:WARN|ERROR)\]|fallback|missing=(?!0\b)|cleanup.*failed|fits=false/i
diagnostic_lines = {}
Dir.glob(evidence.join("**", "*.log").to_s).sort.reject do |path|
  path.include?("/baseline-2026.07.19.2/")
end.each do |path|
  matches = File.readlines(path, chomp: true).grep(diagnostic_pattern)
  diagnostic_lines[path] = matches unless matches.empty?
end
add_issue(issues, diagnostic_lines.empty?, "final diagnostic lines remain")
checks["warnings"] = {
  "baseline" => baseline_warning,
  "finalNonEmptyStderr" => stderr_violations,
  "finalDiagnostics" => diagnostic_lines,
}

raw_location = read_json(evidence.join("raw-evidence-location.json"))
raw_index = Pathname.new(raw_location.fetch("rawIndex"))
add_issue(issues, raw_index.file?, "raw evidence index is missing")
if raw_index.file?
  add_issue(issues, Digest::SHA256.file(raw_index).hexdigest == raw_location["rawIndexSha256"], "raw evidence index SHA differs")
end
checks["rawEvidence"] = raw_location.slice("rawEvidenceRoot", "rawIndex", "rawIndexSha256", "rawFileCount")

quality_eligible = issues.empty?
provenance = {
  "sourceCommit" => source_commit,
  "commitExists" => false,
}
if source_commit
  _stdout, _stderr, status = Open3.capture3("git", "cat-file", "-e", "#{source_commit}^{commit}", chdir: bundle.parent.parent.parent.to_s)
  provenance["commitExists"] = status.success?
  issues << "source commit does not exist" unless status.success?
end
release_eligible = quality_eligible && provenance["commitExists"]

report = {
  "schemaVersion" => 1,
  "status" => issues.empty? ? "pass" : "fail",
  "qualityEligible" => quality_eligible,
  "releaseEligibility" => release_eligible,
  "provenance" => provenance,
  "checks" => checks,
  "issues" => issues,
}
output = evidence.join("release-audit.json")
output.write(JSON.pretty_generate(report) + "\n")
puts output
exit(issues.empty? ? 0 : 1)
