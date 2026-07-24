#!/usr/bin/env ruby
# frozen_string_literal: true

# DEV APIで生成したnormal-03長文ケースの最終AIを、DEV VM Illustratorで再度開き、
# named TextFrameの一意性・最終文字列・種類を独立に検証する。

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

RELEASE_OUTPUT = RESIDENTIAL_ROOT.join(
  "output/pdf/normal03-v1-2026.07.24.2-dev-gate4-matrix-run-2",
)
API_LONG_DIRECTORY = RELEASE_OUTPUT.join("candidates/gate4-long-multiline")
API_LONG_AI = API_LONG_DIRECTORY.join("final_output.ai")
API_LONG_JOB = API_LONG_DIRECTORY.join("job.json")
API_LONG_ADJUSTED = API_LONG_DIRECTORY.join("adjusted_text_bounds.json")
EXPECTED_AI_SHA256 = "bd0e37e9275cffc7afeaf113e9bc9dd1fc0ed02703f37c5e3155db35e4805a13"
WORK_ROOT = ROOT.join("work/normal-03-2026.07.24.2-dev-candidate")
PACKAGE = WORK_ROOT.join("vm-api-long-final-metadata-package")
ARCHIVE_ROOT = WORK_ROOT.join("evidence/vm-api-long-final-metadata-runs")
EVIDENCE_ROOT = WORK_ROOT.join("evidence")
TEMPLATE_NAME = "normal-03-api-long-final"
ENTRY = "export_text_frame_metadata.jsx"
CANONICAL_TEXT_FRAME_NAMES = %w[
  room_size
  walking_time
  route_display
  completion_date_and_is_it_done
  point2_point3_display
  property_type
  detail
  room_name
  point1
  station_name
  life_information_name
  life_information_distance
  room_type
  price
].freeze
EXPECTED_KINDS = {
  "point2_point3_display" => "TextType.AREATEXT",
  "room_name" => "TextType.AREATEXT",
  "detail" => "TextType.AREATEXT",
  "point1" => "TextType.POINTTEXT",
  "room_type" => "TextType.POINTTEXT",
}.freeze

def write_json(path, payload)
  FileUtils.mkdir_p(File.dirname(path))
  File.write(path, "#{JSON.pretty_generate(payload)}\n")
end

def sha256(path)
  Digest::SHA256.file(path).hexdigest
end

def normalize_line_endings(value)
  value.to_s.gsub(/\r\n?/, "\n")
end

def pending_run_ids
  account, container = AdhocVm.resolve_storage("dev")
  names = AdhocVm.blob_list_names(account, container, "#{AdhocVm::ADHOC_PREFIX}/")
  requests = names.grep(%r{/request\.json\z}).map { |name| name.split("/")[1] }
  statuses = names.grep(%r{/status\.json\z}).map { |name| name.split("/")[1] }
  (requests - statuses).sort
end

abort("API long AI is missing: #{API_LONG_AI}") unless API_LONG_AI.file?
abort("API long job is missing: #{API_LONG_JOB}") unless API_LONG_JOB.file?
abort("API long adjusted JSON is missing: #{API_LONG_ADJUSTED}") unless
  API_LONG_ADJUSTED.file?
actual_ai_sha256 = sha256(API_LONG_AI)
abort("API long AI SHA mismatch: #{actual_ai_sha256}") unless
  actual_ai_sha256 == EXPECTED_AI_SHA256

job_wrapper = JSON.parse(API_LONG_JOB.read)
adjusted = JSON.parse(API_LONG_ADJUSTED.read)
final_text_map = adjusted.fetch("items").transform_values do |item|
  item.fetch("finalText", "")
end

finalize_run_id = ENV["NORMAL03_VM_METADATA_FINALIZE_RUN_ID"].to_s
if finalize_run_id.empty?
  abort("VM metadata package already exists: #{PACKAGE}") if PACKAGE.exist?
  template_directory = PACKAGE.join("data/templates", TEMPLATE_NAME)
  workspace_directory = PACKAGE.join("data/workspaces/current")
  FileUtils.mkdir_p(template_directory)
  FileUtils.mkdir_p(workspace_directory)
  FileUtils.cp(ROOT.join("scripts/export_text_frame_metadata.jsx"), PACKAGE.join(ENTRY))
  FileUtils.cp(API_LONG_AI, template_directory.join("final_output.ai"))
  write_json(
    workspace_directory.join("workspace.config.json"),
    {
      "schemaVersion" => 1,
      "templateName" => TEMPLATE_NAME,
    },
  )
  write_json(
    template_directory.join("export_text_frame_metadata.config.json"),
    {
      "inputAi" => "./final_output.ai",
      "outputJson" => "../../../output/text-frame-metadata.json",
      "includeContents" => true,
      "includeCharacterSizeList" => true,
      "includeCharacterColorList" => true,
      "closeDocumentAfterExport" => true,
      "quitAppAtEnd" => false,
      "logFile" => "../../../output/export-text-frame-metadata.log",
    },
  )

  pending_before = pending_run_ids
  abort("DEV VM adhoc lane is not exclusive: #{pending_before.join(',')}") unless
    pending_before.empty?

  runner = ReleaseBlockerVmRunner.new(
    environment: "dev",
    archive_root: ARCHIVE_ROOT.to_s,
    json_writer: method(:write_json),
  )
  result = runner.call(path: PACKAGE.to_s, entry: ENTRY)
  abort("VM metadata export failed: #{result.fetch(:status)}") unless
    result.dig(:status, "status") == "succeeded"
  runner_records = runner.records
else
  abort("invalid finalize run ID: #{finalize_run_id}") unless
    finalize_run_id.match?(/\A\d{14}-[0-9a-f]{6}\z/)
  previous_report_path = EVIDENCE_ROOT.join(
    "vm-api-long-final-metadata-#{finalize_run_id}.json",
  )
  abort("previous VM metadata report is missing: #{previous_report_path}") unless
    previous_report_path.file?
  previous_report = JSON.parse(previous_report_path.read)
  result = {
    run_id: finalize_run_id,
    local_dir: ARCHIVE_ROOT.join(finalize_run_id).to_s,
    status: { "status" => "succeeded" },
  }
  pending_before = previous_report.fetch("lanePendingBefore", [])
  runner_records = [previous_report.fetch("vmRun")]
end

archive = Pathname.new(result.fetch(:local_dir))
metadata_path = archive.join("text-frame-metadata.json")
abort("VM metadata output is missing: #{metadata_path}") unless metadata_path.file?
metadata = JSON.parse(metadata_path.read)
frames = metadata.fetch("textFrames")
counts = CANONICAL_TEXT_FRAME_NAMES.to_h do |name|
  [name, frames.count { |frame| frame["name"] == name }]
end
duplicate_names = counts.select { |_name, count| count > 1 }
missing_names = counts.select { |_name, count| count.zero? }
text_mismatches = CANONICAL_TEXT_FRAME_NAMES.filter_map do |name|
  frame = frames.find { |entry| entry["name"] == name }
  next unless frame

  expected = normalize_line_endings(final_text_map.fetch(name, ""))
  actual = normalize_line_endings(frame.fetch("contents", ""))
  next if expected == actual

  {
    "name" => name,
    "expected" => expected,
    "actual" => actual,
  }
end
kind_mismatches = EXPECTED_KINDS.filter_map do |name, expected|
  frame = frames.find { |entry| entry["name"] == name }
  next unless frame
  next if frame["kind"] == expected

  {
    "name" => name,
    "expected" => expected,
    "actual" => frame["kind"],
  }
end
pending_after = pending_run_ids
cleanup_pass = runner_records.all? do |record|
  record.dig("remoteCleanup", "status") == "pass" &&
    record.dig("remoteCleanup", "afterCount").zero?
end
pass = duplicate_names.empty? &&
  missing_names.empty? &&
  text_mismatches.empty? &&
  kind_mismatches.empty? &&
  pending_after.empty? &&
  cleanup_pass

report = {
  "schemaVersion" => 1,
  "generatedAt" => Time.now.iso8601,
  "status" => pass ? "pass" : "fail",
  "environment" => "DEV",
  "illustratorExecutor" => "DEV VM Illustrator",
  "sourceJobId" => job_wrapper.fetch("job").fetch("id"),
  "sourceAi" => API_LONG_AI.to_s,
  "sourceAiSha256" => actual_ai_sha256,
  "vmRunId" => result.fetch(:run_id),
  "metadata" => metadata_path.to_s,
  "summary" => metadata.fetch("summary"),
  "canonicalTextFrameCounts" => counts,
  "duplicateNames" => duplicate_names,
  "missingNames" => missing_names,
  "textMismatches" => text_mismatches,
  "kindMismatches" => kind_mismatches,
  "lanePendingBefore" => pending_before,
  "lanePendingAfter" => pending_after,
  "remoteCleanup" => cleanup_pass ? "pass" : "fail",
  "vmRun" => runner_records.first,
}
report_path = EVIDENCE_ROOT.join(
  "vm-api-long-final-metadata-#{result.fetch(:run_id)}.json",
)
write_json(report_path, report)
puts report_path
exit(pass ? 0 : 2)
