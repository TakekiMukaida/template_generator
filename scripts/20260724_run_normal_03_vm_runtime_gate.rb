#!/usr/bin/env ruby
# frozen_string_literal: true

# normal-03の確定候補と固定済みruntimeをDEV VM Illustratorへ1件ずつ投入し、
# 3つの任意pointケースと元ネタ同一データケースを検証・回収・remote cleanupする。

require "digest"
require "fileutils"
require "json"
require "pathname"
require "time"

ROOT = Pathname.new(__dir__).parent.expand_path
RESIDENTIAL_ROOT = ROOT.parent.join("residential-flyer")
require RESIDENTIAL_ROOT.join("scripts/vm_test/lib/adhoc_vm").to_s
require RESIDENTIAL_ROOT.join(
  "scripts/lib/20260720092000_release_blocker_vm_runner",
).to_s

WORK_ROOT = ROOT.join("work/normal-03-2026.07.24.1-dev-candidate")
RUNTIME_CASE_ROOT = Pathname.new(
  ENV.fetch(
    "NORMAL03_VM_RUNTIME_CASE_ROOT",
    WORK_ROOT.join("jobs-local-source-faithful-v3-vm-5b37d94").to_s,
  ),
).expand_path
SOURCE_REFERENCE_ROOT = Pathname.new(
  ENV.fetch(
    "NORMAL03_VM_SOURCE_REFERENCE_ROOT",
    WORK_ROOT.join("jobs-local-source-reference-vm-5b37d94").to_s,
  ),
).expand_path
OUTPUT_ROOT = Pathname.new(
  ENV.fetch(
    "NORMAL03_VM_OUTPUT_ROOT",
    WORK_ROOT.join(
      "evidence/source-faithful-vm-runtime/runtime-5b37d94",
    ).to_s,
  ),
).expand_path
EXPECTED_RUNTIME_SHA256 = ENV.fetch(
  "NORMAL03_VM_EXPECTED_RUNTIME_SHA256",
  "0ded53431a982ce37c2821a12e154740953524c1ccd963ed3441036a492464ab",
)
RUNTIME_COMMIT = ENV.fetch(
  "NORMAL03_VM_RUNTIME_COMMIT",
  "5b37d94d599c0e3987e7c87b0ea249ab94144c36",
)
EXPECTED_SOURCE_AI_SHA256 = "7c406a477abec571bf2aaeeb073e5e48750314735bff361e277288e6e2008eab"
EXPECTED_OUTPUT_FILES = %w[
  adjusted_text_bounds.json
  final_output.ai
  final_output.pdf
  inject_content_to_final_output.log
].freeze

CASES = [
  {
    "id" => "all-points",
    "package" => RUNTIME_CASE_ROOT.join("all-points"),
    "runtimeFixture" => true,
  },
  {
    "id" => "point3-empty",
    "package" => RUNTIME_CASE_ROOT.join("point3-empty"),
    "runtimeFixture" => true,
  },
  {
    "id" => "point2-point3-empty",
    "package" => RUNTIME_CASE_ROOT.join("point2-point3-empty"),
    "runtimeFixture" => true,
  },
  {
    "id" => "source-reference",
    "package" => SOURCE_REFERENCE_ROOT,
    "runtimeFixture" => false,
  },
].freeze

def write_json(path, payload)
  FileUtils.mkdir_p(File.dirname(path))
  File.write(path, JSON.pretty_generate(payload) + "\n")
end

def lane_pending_run_ids
  account, container = AdhocVm.resolve_storage("dev")
  names = AdhocVm.blob_list_names(account, container, "#{AdhocVm::ADHOC_PREFIX}/")
  requests = names.grep(%r{/request\.json\z}).map { |name| name.split("/")[1] }
  statuses = names.grep(%r{/status\.json\z}).map { |name| name.split("/")[1] }
  (requests - statuses).sort
end

def sha256(path)
  Digest::SHA256.file(path).hexdigest
end

def anomalous_log_lines(log)
  log.tr("\r", "\n").lines.map(&:strip).reject(&:empty?).select do |line|
    line.match?(/\A\[(?:ERROR|WARN)\]/i) ||
      line.match?(/fallback/i) ||
      line.match?(/(?:unmatched|missing|missingTargetFiles|failed)=[1-9]/i) ||
      line.match?(/result=fail/i)
  end
end

def expected_display_text(package, key)
  payload = JSON.parse(File.read(package.join("input/adjusted_text_bounds.json")))
  payload.fetch("displayTextMap").fetch(key).to_s
end

def expected_equipment_selection(package)
  payload = JSON.parse(File.read(package.join("input/adjusted_text_bounds.json")))
  payload.fetch("equipmentSelection", {})
end

def inspect_result(case_entry, result)
  package = case_entry.fetch("package")
  archive = Pathname.new(result.fetch(:local_dir))
  adjusted_path = archive.join("adjusted_text_bounds.json")
  log_path = archive.join("inject_content_to_final_output.log")
  adjusted = JSON.parse(adjusted_path.read)
  log = log_path.read
  anomalies = anomalous_log_lines(log)
  item_failures = adjusted.fetch("items", {}).filter_map do |name, item|
    next if item["fits"] == true && item["warning"].nil?

    {
      "name" => name,
      "fits" => item["fits"],
      "warning" => item["warning"],
    }
  end
  point_item = adjusted.dig("items", "point2_point3_display") || {}
  expected_point_text = expected_display_text(package, "point2_point3_display")
  point_gate = point_item["finalText"].to_s == expected_point_text &&
    point_item["fits"] == true &&
    point_item["lineCount"] == (expected_point_text.empty? ? 0 : 1)

  runtime_fixture = case_entry.fetch("runtimeFixture")
  image_summary = adjusted.dig("imageReplace", "summary") || {}
  image_gate = !runtime_fixture || (
    image_summary["configuredRuleCount"] == 4 &&
      image_summary["matchedItemCount"] == 4 &&
      image_summary["replacedItemCount"] == 4 &&
      image_summary["protectedItemCount"] == 1 &&
      image_summary["unmatchedItemCount"].zero? &&
      image_summary["missingTargetFileCount"].zero?
  )
  plan_gate = !runtime_fixture || (
    adjusted.dig("planReplace", "enabled") == true &&
      adjusted.dig("planReplace", "placed") == true &&
      adjusted.dig("planReplace", "guideItemCount") == 1 &&
      adjusted.dig("planReplace", "guideUnique") == true
  )
  property_version_gate = adjusted.dig("propertyVersionReplace", "status") == "rendered" &&
    adjusted.dig("propertyVersionReplace", "displayValue") == "RENOVATION"
  equipment_selection = expected_equipment_selection(package)
  expected_equipment_item_count = equipment_selection.count { |_key, selected| selected == true }
  # 3グループの見出しもembedded componentとして数える。
  expected_equipment_component_count = expected_equipment_item_count + 3
  pipe_update_selected = equipment_selection["pipe_update"] == true
  pipe_update_rendered = log.include?(
    "[EQUIP][EMBEDDED][OK] group=new_exchange component=pipe_update",
  )
  equipment_gate = log.include?(
    "[EQUIP] source=embedded_library_slots_v1 " \
      "selectedComponents=#{expected_equipment_component_count}",
  ) && log.include?(
    "[EQUIP] done engine=embedded " \
      "imported=#{expected_equipment_component_count} skipped=0 " \
      "moved=#{expected_equipment_component_count} cleaned=2",
  ) && pipe_update_rendered == pipe_update_selected
  output_gate = EXPECTED_OUTPUT_FILES.all? do |filename|
    path = archive.join(filename)
    path.file? && path.size.positive?
  end
  status_pass = result.dig(:status, "status") == "succeeded"
  pass = status_pass && output_gate && anomalies.empty? && item_failures.empty? &&
    point_gate && image_gate && plan_gate && property_version_gate && equipment_gate

  {
    "id" => case_entry.fetch("id"),
    "status" => pass ? "pass" : "fail",
    "runId" => result.fetch(:run_id),
    "vmStatus" => result.fetch(:status),
    "archiveDirectory" => archive.to_s,
    "runtimeSha256" => sha256(package.join("inject_content_to_final_output.jsx")),
    "sourceAiSha256" => sha256(package.join("input/final_templete.ai")),
    "outputGate" => output_gate,
    "logAnomalies" => anomalies,
    "itemFailures" => item_failures,
    "pointGate" => {
      "status" => point_gate ? "pass" : "fail",
      "expectedText" => expected_point_text,
      "finalText" => point_item["finalText"].to_s,
      "lineCount" => point_item["lineCount"],
      "fits" => point_item["fits"],
    },
    "imageGate" => {
      "status" => image_gate ? "pass" : "fail",
      "summary" => image_summary,
    },
    "planGate" => {
      "status" => plan_gate ? "pass" : "fail",
      "summary" => adjusted["planReplace"],
    },
    "propertyVersionGate" => property_version_gate ? "pass" : "fail",
    "equipmentGate" => {
      "status" => equipment_gate ? "pass" : "fail",
      "expectedSelectedComponentCount" => expected_equipment_component_count,
      "pipeUpdateSelected" => pipe_update_selected,
      "pipeUpdateRendered" => pipe_update_rendered,
    },
    "artifacts" => EXPECTED_OUTPUT_FILES.to_h do |filename|
      [filename, archive.join(filename).to_s]
    end,
  }
end

CASES.each do |case_entry|
  package = case_entry.fetch("package")
  abort("missing package: #{package}") unless package.directory?
  runtime_sha = sha256(package.join("inject_content_to_final_output.jsx"))
  source_sha = sha256(package.join("input/final_templete.ai"))
  abort("runtime SHA mismatch: #{case_entry.fetch('id')} #{runtime_sha}") unless
    runtime_sha == EXPECTED_RUNTIME_SHA256
  abort("source AI SHA mismatch: #{case_entry.fetch('id')} #{source_sha}") unless
    source_sha == EXPECTED_SOURCE_AI_SHA256
end

if ENV["NORMAL03_VM_FINALIZE_EXISTING"] == "true"
  abort("existing output is missing: #{OUTPUT_ROOT}") unless OUTPUT_ROOT.directory?
  case_reports = CASES.map do |case_entry|
    previous_report_path = OUTPUT_ROOT.join("#{case_entry.fetch('id')}-report.json")
    abort("existing case report is missing: #{previous_report_path}") unless
      previous_report_path.file?
    previous_report = JSON.parse(previous_report_path.read)
    result = {
      run_id: previous_report.fetch("runId"),
      local_dir: previous_report.fetch("archiveDirectory"),
      status: previous_report.fetch("vmStatus"),
    }
    report = inspect_result(case_entry, result)
    write_json(previous_report_path.to_s, report)
    report
  end
  account, container = AdhocVm.resolve_storage("dev")
  cleanup_records = case_reports.map do |entry|
    prefix = "#{AdhocVm::ADHOC_PREFIX}/#{entry.fetch('runId')}/"
    remaining = AdhocVm.blob_list_names(account, container, prefix)
    {
      "runId" => entry.fetch("runId"),
      "status" => entry.dig("vmStatus", "status"),
      "remoteCleanup" => {
        "status" => remaining.empty? ? "pass" : "fail",
        "prefix" => prefix,
        "afterCount" => remaining.length,
      },
    }
  end
  pending_after = lane_pending_run_ids
  cleanup_pass = cleanup_records.all? do |record|
    record.dig("remoteCleanup", "status") == "pass"
  end
  overall_pass = case_reports.all? { |entry| entry.fetch("status") == "pass" } &&
    cleanup_pass && pending_after.empty?
  report = {
    "schemaVersion" => 1,
    "generatedAt" => Time.now.iso8601,
    "status" => overall_pass ? "pass" : "fail",
    "environment" => "dev",
    "illustratorExecutor" => "DEV VM",
    "runtimeCommit" => RUNTIME_COMMIT,
    "runtimeSha256" => EXPECTED_RUNTIME_SHA256,
    "sourceAiSha256" => EXPECTED_SOURCE_AI_SHA256,
    "finalizedFromExistingRuns" => true,
    "lanePendingAfter" => pending_after,
    "cases" => case_reports,
    "vmRuns" => cleanup_records,
    "remoteCleanup" => cleanup_pass ? "pass" : "fail",
    "durableExternalStateChanged" => false,
  }
  report_path = OUTPUT_ROOT.join("run-report.json")
  write_json(report_path.to_s, report)
  puts report_path
  exit(overall_pass ? 0 : 2)
end

abort("output already exists: #{OUTPUT_ROOT}") if OUTPUT_ROOT.exist?
pending_before = lane_pending_run_ids
abort("VM lane is not exclusive: #{pending_before.join(',')}") unless pending_before.empty?

FileUtils.mkdir_p(OUTPUT_ROOT)
runner = ReleaseBlockerVmRunner.new(
  environment: "dev",
  archive_root: OUTPUT_ROOT.join("vm-runs").to_s,
  json_writer: method(:write_json),
)

case_reports = CASES.map do |case_entry|
  puts "running normal-03 #{case_entry.fetch('id')} on DEV VM Illustrator"
  result = runner.call(
    path: case_entry.fetch("package").to_s,
    entry: "inject_content_to_final_output.jsx",
  )
  report = inspect_result(case_entry, result)
  write_json(
    OUTPUT_ROOT.join("#{case_entry.fetch('id')}-report.json").to_s,
    report,
  )
  abort("VM gate failed: #{case_entry.fetch('id')}") unless report.fetch("status") == "pass"
  report
end

pending_after = lane_pending_run_ids
cleanup_pass = runner.records.all? do |record|
  record.dig("remoteCleanup", "status") == "pass" &&
    record.dig("remoteCleanup", "afterCount").zero?
end
overall_pass = case_reports.all? { |entry| entry.fetch("status") == "pass" } &&
  cleanup_pass && pending_after.empty?
report = {
  "schemaVersion" => 1,
  "generatedAt" => Time.now.iso8601,
  "status" => overall_pass ? "pass" : "fail",
  "environment" => "dev",
  "illustratorExecutor" => "DEV VM",
  "runtimeCommit" => RUNTIME_COMMIT,
  "runtimeSha256" => EXPECTED_RUNTIME_SHA256,
  "sourceAiSha256" => EXPECTED_SOURCE_AI_SHA256,
  "lanePendingBefore" => pending_before,
  "lanePendingAfter" => pending_after,
  "cases" => case_reports,
  "vmRuns" => runner.records,
  "remoteCleanup" => cleanup_pass ? "pass" : "fail",
  "durableExternalStateChanged" => false,
}
report_path = OUTPUT_ROOT.join("run-report.json")
write_json(report_path.to_s, report)
puts report_path
exit(overall_pass ? 0 : 2)
