#!/usr/bin/env ruby
# frozen_string_literal: true

# 元AI由来candidateへ、API相当の実物件5件を流して文字と固定設備を評価する。

require "digest"
require "fileutils"
require "json"
require "open3"
require "pathname"
require_relative "lib/20260812222900_gracevista_03_local_payload"

ROOT = Pathname(__dir__).parent
VERSION = ENV.fetch("GRACEVISTA_VERSION", "2026.08.12.14")
SOURCE = ROOT.join("templates/gracevista-3", VERSION)
DERIVED = ROOT.join("work/gracevista-3-#{VERSION}-candidate/derived")
RUNTIME_ROOT = Pathname(
  ENV.fetch(
    "GRACEVISTA_RUNTIME_ROOT",
    "/Users/takekimukaida/Documents/Internship/AITech/auto-flyer/residential-flyer",
  ),
).expand_path
RUNTIME = RUNTIME_ROOT.join(
  "packages/backend/illustrator/dist/inject_content_to_final_output.jsx",
)
DEPLOY_CONFIG = RUNTIME_ROOT.join(
  "packages/backend/illustrator/deploy/inject_content_to_final_output.config.json",
)
API_EQUIVALENT_ROOT = Pathname(
  ENV.fetch(
    "GRACEVISTA_API_EQUIVALENT_ROOT",
    "/tmp/gracevista-api-capabilities-all-w6h6DH",
  ),
).expand_path
OUTPUT = Pathname(
  ENV.fetch(
    "GRACEVISTA_LOCAL_FIVE_OUTPUT",
    ROOT.join("work/gracevista-3-#{VERSION}-candidate/evidence/local-five").to_s,
  ),
).expand_path
CANONICAL_FIELDS = JSON.parse(SOURCE.join("canonical_render_contract.json").read)
  .fetch("canonicalLogicalFields")

def command!(*arguments)
  stdout, stderr, status = Open3.capture3(*arguments)
  return stdout if status.success?

  raise "command failed (#{arguments.join(" ")}): #{stdout}#{stderr}"
end

def command_with_retry!(*arguments)
  10.times do |attempt|
    stdout, stderr, status = Open3.capture3(*arguments)
    return stdout if status.success?
    raise "command failed (#{arguments.join(" ")}): #{stdout}#{stderr}" if
      attempt == 9

    sleep 1
  end
end

def write_json(path, payload)
  FileUtils.mkdir_p(path.dirname)
  path.write("#{JSON.pretty_generate(payload)}\n")
end

def read_runtime_json(path)
  JSON.parse(path.read.gsub("\u001f", "\\u001f"))
end

def restart_illustrator
  process_ids, = Open3.capture2("pgrep", "-x", "Adobe Illustrator")
  process_ids.lines.filter_map { |line| Integer(line.strip, exception: false) }.each do |process_id|
    Process.kill("TERM", process_id)
  rescue Errno::ESRCH
  end
  30.times do
    remaining, = Open3.capture2("pgrep", "-x", "Adobe Illustrator")
    break if remaining.strip.empty?

    sleep 1
  end
  command_with_retry!(
    "open", "-a", "/Applications/Adobe Illustrator 2026/Adobe Illustrator.app",
  )
  30.times do
    _stdout, _stderr, status = Open3.capture3(
      "osascript",
      "-e",
      'tell application id "com.adobe.illustrator" to get version',
    )
    if status.success?
      sleep 5
      return
    end

    sleep 1
  end
  raise "Illustrator restart timeout"
end

def run_illustrator(case_directory)
  jsx_path = case_directory.join("inject_content_to_final_output.jsx").to_s
  escaped_path = jsx_path.gsub("\\", "\\\\").gsub('"', '\\"')
  apple_script = <<~APPLESCRIPT
    with timeout of 900 seconds
      tell application id "com.adobe.illustrator" to do javascript \
        (POSIX file "#{escaped_path}")
    end timeout
  APPLESCRIPT
  started_at = Process.clock_gettime(Process::CLOCK_MONOTONIC)
  stdout, stderr, status = Open3.capture3("osascript", "-e", apple_script)
  {
    "exitStatus" => status.exitstatus,
    "durationSeconds" => (
      Process.clock_gettime(Process::CLOCK_MONOTONIC) - started_at
    ).round(3),
    "stdout" => stdout,
    "stderr" => stderr,
  }
end

def diagnostics(log_text)
  log_text.tr("\r", "\n").lines.map(&:strip).grep(
    /\[WARN\]|\[ERROR\]|fallback|missing=(?!0\b)|cleanup.*failed|fits=false/i,
  )
end

def item_summary(payload)
  payload.fetch("items", {}).transform_values do |item|
    {
      "finalText" => item["finalText"],
      "fits" => item["fits"],
      "warning" => item["warning"],
      "fontSize" => item["fontSize"],
      "lineCount" => item["lineCount"],
      "position" => item["position"],
      "visibleBounds" => item["visibleBounds"],
      "overflow" => item.dig("validation", "overflow"),
      "postScriptName" => item.dig("appliedStyle", "requested", "postScriptName"),
    }
  end
end

[SOURCE, DERIVED, RUNTIME, DEPLOY_CONFIG, API_EQUIVALENT_ROOT].each do |path|
  raise "required path is missing: #{path}" unless path.exist?
end
raise "output already exists: #{OUTPUT}" if OUTPUT.exist?
FileUtils.mkdir_p(OUTPUT.join("cases"))

deploy_config = JSON.parse(DEPLOY_CONFIG.read)
deploy_config["bandReplace"] = deploy_config.fetch("bandReplace").merge("enabled" => false)
deploy_config["qrReplace"] = deploy_config.fetch("qrReplace").merge("enabled" => false)
replacement_assets = ENV.fetch("GRACEVISTA_REPLACEMENT_ASSETS", "")
replacement_enabled = !replacement_assets.empty?
replacement_root = replacement_enabled ? Pathname(replacement_assets).expand_path : nil
deploy_config["planReplace"] = deploy_config.fetch("planReplace").merge(
  "enabled" => replacement_enabled,
  "sourceAi" => "./input/final_templete.ai",
)
base_adjusted = JSON.parse(DERIVED.join("adjusted_text_bounds.json").read)
records = []
failures = []

API_EQUIVALENT_ROOT.join("cases").children.select(&:directory?).sort.each do |source_case|
  property_filter = ENV.fetch("GRACEVISTA_LOCAL_PROPERTY", "")
  extraction_path = source_case.join("extraction.json")
  extraction = JSON.parse(extraction_path.read)
  property_name = extraction.dig("property", "property_name").to_s
  next unless property_filter.empty? || property_name == property_filter

  case_directory = OUTPUT.join("cases", source_case.basename)
  input_directory = case_directory.join("input")
  output_directory = case_directory.join("output")
  FileUtils.mkdir_p([input_directory, output_directory])
  FileUtils.cp(RUNTIME, case_directory.join(RUNTIME.basename), preserve: true)
  write_json(case_directory.join(DEPLOY_CONFIG.basename), deploy_config)
  FileUtils.cp(
    SOURCE.join("base_templete.ai"),
    input_directory.join("final_templete.ai"),
    preserve: true,
  )
  image_rules = []
  if replacement_enabled
    living = replacement_root.join("living.jpg")
    plan = replacement_root.join("plan.ai")
    raise "replacement living photo is missing: #{living}" unless living.file?
    raise "replacement plan is missing: #{plan}" unless plan.file?
    FileUtils.mkdir_p(input_directory.join("img"))
    FileUtils.mkdir_p(input_directory.join("plan"))
    FileUtils.cp(living, input_directory.join("img/living.jpg"), preserve: true)
    FileUtils.cp(plan, input_directory.join("plan/plan.ai"), preserve: true)
    image_rules << {
      "match" => "(?:^|/)img_living(?:/|$)",
      "flags" => "i",
      "to" => "./img/living.jpg",
    }
  end
  write_json(
    input_directory.join("image_replace.config.json"),
    {
      "embedAfterRelink" => true,
      "fitMode" => "cover",
      "preserveRotation" => true,
      "alignAnchor" => "LEFT_TOP",
      "rules" => image_rules,
    },
  )

  request_payload = JSON.parse(source_case.join("request_payload.json").read)
  filtered_display_map = request_payload.fetch("displayTextMap").select do |name, _value|
    CANONICAL_FIELDS.include?(name)
  end
  adjusted = Marshal.load(Marshal.dump(base_adjusted))
  adjusted["displayTextMap"] = adjusted.fetch("displayTextMap").merge(
    Gracevista03LocalPayload.adapt_display_map(filtered_display_map, adjusted),
  )
  adjusted["displayRunsMap"] = Gracevista03LocalPayload.adapt_display_map(
    request_payload.fetch("displayRunsMap", {}),
    adjusted,
  )
  adjusted["layoutDirectives"] = Gracevista03LocalPayload.adapt_layout_directives(
    request_payload.fetch("layoutDirectives", {}),
    adjusted,
  )
  adjusted["runtimeCapabilities"] = request_payload.fetch("runtimeCapabilities")
  adjusted.delete("equipmentIconLayoutProfile")
  adjusted.delete("equipmentIconMeta")
  adjusted.delete("equipmentSelection")
  write_json(input_directory.join("adjusted_text_bounds.json"), adjusted)
  write_json(case_directory.join("request_payload.json"), request_payload)
  FileUtils.cp(extraction_path, case_directory)

  restart_illustrator
  execution = run_illustrator(case_directory)
  write_json(case_directory.join("runtime-execution.json"), execution)
  case_failures = []
  case_failures << "runtime failed: #{execution.fetch("stderr")}" unless
    execution.fetch("exitStatus").zero?
  adjusted_output_path = output_directory.join("adjusted_text_bounds.json")
  ai_path = output_directory.join("final_output.ai")
  pdf_path = output_directory.join("final_output.pdf")
  log_path = output_directory.join("inject_content_to_final_output.log")
  [adjusted_output_path, ai_path, pdf_path, log_path].each do |path|
    case_failures << "missing output: #{path.basename}" unless path.file?
  end
  output_adjusted = adjusted_output_path.file? ? read_runtime_json(adjusted_output_path) : {}
  log_text = log_path.file? ? log_path.read : ""
  case_diagnostics = diagnostics(log_text)
  if replacement_enabled
    case_failures << "living photo was not replaced" unless
      log_text.include?("[IMG][OK]") &&
      log_text.include?("replaced=1")
    case_failures << "plan was not placed" unless
      log_text.include?("[PLAN][OK] placed asset")
  end
  case_failures.concat(case_diagnostics.map { |line| "diagnostic: #{line}" })
  item_records = item_summary(output_adjusted)
  failed_items = item_records.filter_map do |name, item|
    name if !item.fetch("finalText", "").to_s.empty? && item["fits"] == false
  end
  case_failures.concat(failed_items.map { |name| "text does not fit: #{name}" })

  thumbnail_path = case_directory.join("final-output-150dpi.png")
  if pdf_path.file?
    command!(
      "pdftoppm",
      "-f", "1",
      "-l", "1",
      "-singlefile",
      "-png",
      "-r", "150",
      pdf_path.to_s,
      thumbnail_path.sub_ext("").to_s,
    )
  end
  record = {
    "propertyName" => property_name,
    "status" => case_failures.empty? ? "pass" : "fail",
    "execution" => execution,
    "diagnostics" => case_diagnostics,
    "failedItems" => failed_items,
    "items" => item_records,
    "failures" => case_failures,
    "caseDirectory" => case_directory.to_s,
  }
  write_json(case_directory.join("case-report.json"), record)
  records << record
  failures.concat(case_failures.map { |failure| "#{property_name}: #{failure}" })
  puts "#{record.fetch("status")}: #{property_name}"
end

thumbnails = records.filter_map do |record|
  Pathname(record.fetch("caseDirectory")).join("final-output-150dpi.png").to_s
    .then { |path| path if Pathname(path).file? }
end
unless thumbnails.empty?
  command!(
    "magick",
    "montage",
    *thumbnails,
    "-tile", "5x1",
    "-geometry", "+12+12",
    "-background", "white",
    OUTPUT.join("contact-sheet.png").to_s,
  )
end
report = {
  "status" => failures.empty? ? "pass" : "fail",
  "caseCount" => records.length,
  "passedCount" => records.count { |record| record.fetch("status") == "pass" },
  "failedCount" => records.count { |record| record.fetch("status") == "fail" },
  "sourceAiSha256" => Digest::SHA256.file(SOURCE.join("base_templete.ai")).hexdigest,
  "adjustedTextBoundsSha256" =>
    Digest::SHA256.file(DERIVED.join("adjusted_text_bounds.json")).hexdigest,
  "records" => records,
  "failures" => failures,
  "replacementAssetsEnabled" => replacement_enabled,
}
write_json(OUTPUT.join("baseline-report.json"), report)
puts JSON.pretty_generate(report.except("records"))
exit(failures.empty? ? 0 : 1)
