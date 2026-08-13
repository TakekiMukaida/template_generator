#!/usr/bin/env ruby
# frozen_string_literal: true

# 実物5物件のcanonical表示値をGraceVista-3完成候補へ差し込み、実描画を検証する。

require "digest"
require "fileutils"
require "json"
require "open3"
require "pathname"
require_relative "../lib/residential_flyer_local"

ROOT = Pathname(__dir__).parent
VERSION = "2026.08.14.8"
AI_SHA = "057f318781e07532e978e2f415305c72d35c274123163dd6bff3ec6be3a7bbf1"
RUNTIME_ROOT = Pathname(
  ENV.fetch(
    "GRACEVISTA_RUNTIME_ROOT",
    "/Users/takekimukaida/Documents/Internship/AITech/auto-flyer/residential-flyer",
  ),
)
PAYLOAD_ROOT = RUNTIME_ROOT.join(
  "output/runtime-performance-v1/multi-pdf-web-payloads/normal-03-v1",
)
SOURCE_DIR = ROOT.join("templates/gracevista-3", VERSION)
DERIVED = ROOT.join("work/gracevista-3-#{VERSION}-candidate/derived/adjusted_text_bounds.json")
REFERENCE_JOB = ROOT.join(
  "work/gracevista-3-#{VERSION}-candidate/evidence/gate3/jobs/normal-renovation",
)
OUTPUT_ROOT = RUNTIME_ROOT.join(
  "output/qa/gracevista-3-#{VERSION}-five-properties",
)
EQUIPMENT_IDS = %w[system_kitchen unit_bath all_wallpaper house_cleaning].freeze

def read_json(path)
  JSON.parse(path.read.gsub("\u001f", "\\u001f"))
end

def write_json(path, payload)
  FileUtils.mkdir_p(path.dirname)
  path.write("#{JSON.pretty_generate(payload)}\n")
end

def sha256(path)
  Digest::SHA256.file(path).hexdigest
end

def illustrator_count
  stdout, stderr, status = Open3.capture3(
    "osascript", "-e",
    'tell application id "com.adobe.illustrator" to return count documents',
  )
  raise "Illustrator snapshot failed: #{stderr}" unless status.success?

  Integer(stdout.strip)
end

def illustrator_pid
  stdout, _stderr, status = Open3.capture3("pgrep", "-x", "Adobe Illustrator")
  return nil unless status.success?

  stdout.lines.filter_map { |line| Integer(line.strip, exception: false) }.max
end

def wait_for(condition, timeout_seconds)
  deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + timeout_seconds
  loop do
    return true if condition.call
    return false if Process.clock_gettime(Process::CLOCK_MONOTONIC) >= deadline

    sleep 0.25
  end
end

def launch_fresh_illustrator
  if illustrator_pid
    raise "Illustrator has open user documents" unless illustrator_count.zero?

    _stdout, stderr, status = Open3.capture3(
      "osascript", "-e", 'tell application id "com.adobe.illustrator" to quit',
    )
    raise "Illustrator quit failed: #{stderr}" unless status.success?
    raise "Illustrator did not quit" unless wait_for(-> { illustrator_pid.nil? }, 30)
  end
  _stdout, stderr, status = Open3.capture3(
    "open", "-a", "/Applications/Adobe Illustrator 2026/Adobe Illustrator.app",
  )
  raise "Illustrator launch failed: #{stderr}" unless status.success?
  raise "Illustrator did not launch" unless wait_for(-> { !illustrator_pid.nil? }, 30)
  raise "Illustrator did not reach 0-doc state" unless
    wait_for(
      lambda {
        begin
          illustrator_count.zero?
        rescue StandardError
          false
        end
      },
      60,
    )
end

def quit_illustrator
  return unless illustrator_pid

  raise "Illustrator has open user documents" unless illustrator_count.zero?
  _stdout, stderr, status = Open3.capture3(
    "osascript", "-e", 'tell application id "com.adobe.illustrator" to quit',
  )
  raise "Illustrator quit failed: #{stderr}" unless status.success?
  raise "Illustrator did not quit" unless wait_for(-> { illustrator_pid.nil? }, 30)
end

def run_jsx(jsx_path, config_path)
  escaped_jsx = ResidentialFlyerLocal.escape_apple_script_string(jsx_path.expand_path)
  escaped_config = ResidentialFlyerLocal.escape_apple_script_string(config_path.expand_path)
  apple_script = <<~APPLESCRIPT
    with timeout of 900 seconds
      tell application id "com.adobe.illustrator" to do javascript \
        (POSIX file "#{escaped_jsx}") with arguments {"#{escaped_config}"}
    end timeout
  APPLESCRIPT
  started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
  stdout, stderr, status = Open3.capture3("osascript", "-e", apple_script)
  {
    "success" => status.success?,
    "exitStatus" => status.exitstatus,
    "stdout" => stdout,
    "stderr" => stderr,
    "durationSeconds" =>
      (Process.clock_gettime(Process::CLOCK_MONOTONIC) - started).round(3),
  }
end

def adapt_payload(contract_path, payload_path)
  program = <<~'PYTHON'
    import json
    import sys
    from app.services.illustrator_jobs import _apply_canonical_render_contract

    with open(sys.argv[1], encoding="utf-8") as stream:
      contract = json.load(stream)
    with open(sys.argv[2], encoding="utf-8") as stream:
      payload = json.load(stream)
    adapted = _apply_canonical_render_contract(
      {
        "displayTextMap": payload["displayTextMap"],
        "displayRunsMap": payload.get("displayRunsMap", {}),
      },
      {"canonicalRenderContract": contract},
    )
    print(json.dumps(adapted, ensure_ascii=False, sort_keys=True))
  PYTHON
  command = [
    "docker", "run", "--rm",
    "-v", "#{RUNTIME_ROOT.join('packages/backend/api')}:/app:ro",
    "-v", "residential-flyer_api_venv:/app/.venv",
    "-v", "#{contract_path}:/contract.json:ro",
    "-v", "#{payload_path}:/payload.json:ro",
    "-w", "/app",
    "residential-flyer-api:latest",
    "uv", "run", "--no-sync", "python", "-c", program,
    "/contract.json", "/payload.json",
  ]
  stdout, stderr, status = Open3.capture3(*command)
  raise "actual API adapter failed: #{stderr}" unless status.success?

  JSON.parse(stdout)
end

def diagnostics(log_path)
  return ["missing log"] unless log_path.file?

  log_path.read.tr("\r", "\n").lines.filter_map do |line|
    line.strip if
      line.match?(/\[(?:WARN|WARNING|ERROR)\]|fallback/i) ||
      (line.match?(/overflow/i) && line.match?(/result=fail/i))
  end
end

raise "candidate AI SHA mismatch" unless
  sha256(SOURCE_DIR.join("base_templete.ai")) == AI_SHA
[PAYLOAD_ROOT, DERIVED, REFERENCE_JOB].each do |path|
  raise "required input missing: #{path}" unless path.exist?
end
raise "output already exists: #{OUTPUT_ROOT}" if OUTPUT_ROOT.exist?
raise "Illustrator has open user documents" unless illustrator_count.zero?

base_adjusted = read_json(DERIVED)
contract_path = SOURCE_DIR.join("canonical_render_contract.json")
records = []
PAYLOAD_ROOT.children.select(&:directory?).sort.each_with_index do |payload_directory, index|
  case_directory = OUTPUT_ROOT.join("cases", payload_directory.basename)
  input_directory = case_directory.join("input")
  output_directory = case_directory.join("output")
  FileUtils.mkdir_p([input_directory, output_directory])
  FileUtils.cp(
    SOURCE_DIR.join("base_templete.ai"),
    input_directory.join("final_templete.ai"),
    preserve: true,
  )
  FileUtils.cp(
    REFERENCE_JOB.join("inject_content_to_final_output.jsx"),
    case_directory.join("inject_content_to_final_output.jsx"),
    preserve: true,
  )
  FileUtils.cp(
    REFERENCE_JOB.join("inject_content_to_final_output.config.json"),
    case_directory.join("inject_content_to_final_output.config.json"),
    preserve: true,
  )
  FileUtils.cp_r(REFERENCE_JOB.join("input/img"), input_directory.join("img"))
  FileUtils.cp_r(REFERENCE_JOB.join("input/plan"), input_directory.join("plan"))
  FileUtils.cp(
    REFERENCE_JOB.join("input/image_replace.config.json"),
    input_directory.join("image_replace.config.json"),
    preserve: true,
  )
  FileUtils.cp(payload_directory.join("extraction.json"), case_directory.join("extraction.json"))
  FileUtils.cp(payload_directory.join("request_payload.json"), case_directory.join("request_payload.json"))

  adapted = adapt_payload(contract_path, payload_directory.join("request_payload.json"))
  adjusted = Marshal.load(Marshal.dump(base_adjusted))
  adjusted["displayTextMap"] = adapted.fetch("displayTextMap")
  adjusted["displayRunsMap"] = adapted.fetch("displayRunsMap", {})
  adjusted["equipmentSelection"] =
    adjusted.dig("equipmentIconLayoutProfile", "commonApi", "supportedItemIds").to_h do |id|
      [id, EQUIPMENT_IDS.include?(id)]
    end
  reference_adjusted = read_json(
    REFERENCE_JOB.join("input/adjusted_text_bounds.json"),
  )
  adjusted["equipmentIconMeta"] = reference_adjusted.fetch("equipmentIconMeta")
  adjusted["runtimeCapabilities"] = {
    "supportsBandOverride" => false,
    "supportsQr" => false,
  }
  adjusted["outputPurpose"] =
    "gracevista-3-#{VERSION}-five-properties-#{payload_directory.basename}"
  write_json(input_directory.join("adjusted_text_bounds.json"), adjusted)

  launch_fresh_illustrator
  execution = run_jsx(
    case_directory.join("inject_content_to_final_output.jsx"),
    case_directory.join("inject_content_to_final_output.config.json"),
  )
  raise "Illustrator leaked a document" unless illustrator_count.zero?
  quit_illustrator
  log_path = output_directory.join("inject_content_to_final_output.log")
  warnings = diagnostics(log_path)
  output_files = %w[final_output.ai final_output.pdf adjusted_text_bounds.json].map do |name|
    output_directory.join(name)
  end
  output = output_files[2].file? ? read_json(output_files[2]) : {}
  failed_items = output.fetch("items", {}).filter_map do |name, item|
    name unless item["finalText"].to_s.empty? || item["fits"] == true
  end
  pass =
    execution.fetch("success") &&
    output_files.all?(&:file?) &&
    warnings.empty? &&
    failed_items.empty? &&
    sha256(SOURCE_DIR.join("base_templete.ai")) == AI_SHA
  if output_files[1].file?
    prefix = case_directory.join("final-output-150dpi")
    _stdout, stderr, status = Open3.capture3(
      "pdftoppm", "-png", "-r", "150", "-singlefile",
      output_files[1].to_s, prefix.to_s,
    )
    raise "PDF render failed: #{stderr}" unless status.success?
  end
  room_name = output.dig("items", "room_name", "finalText")
  room_number = output.dig("items", "room_number", "finalText")
  record = {
    "property" => payload_directory.basename.to_s,
    "status" => pass ? "pass" : "fail",
    "roomName" => room_name,
    "roomNumber" => room_number,
    "lifeRows" => output.dig("items", "life_information_name", "lineCount"),
    "equipmentSelected" => EQUIPMENT_IDS,
    "diagnostics" => warnings,
    "failedItems" => failed_items,
    "execution" => execution,
    "outputPdf" => output_files[1].to_s,
    "outputPng" => case_directory.join("final-output-150dpi.png").to_s,
  }
  write_json(case_directory.join("case-report.json"), record)
  records << record
  puts "[#{index + 1}/5] #{payload_directory.basename}: #{record.fetch('status').upcase}"
  break unless pass
end

report = {
  "schemaVersion" => 1,
  "status" => records.length == 5 && records.all? { |record| record["status"] == "pass" } ? "pass" : "fail",
  "version" => VERSION,
  "sourceAiSha256" => AI_SHA,
  "caseCount" => records.length,
  "records" => records,
  "databaseChanged" => false,
  "demoStandardChanged" => false,
  "releaseReady" => false,
}
write_json(OUTPUT_ROOT.join("five-property-summary.json"), report)
puts JSON.pretty_generate(report.reject { |key, _value| key == "records" })
exit(report["status"] == "pass" ? 0 : 1)
