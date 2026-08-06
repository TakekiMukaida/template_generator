# frozen_string_literal: true

# Illustratorを各回再起動し、現行版と300dpi最適化版を同一入力で比較する。

require "digest"
require "fileutils"
require "json"
require "open3"
require "pathname"
require_relative "../lib/residential_flyer_local"

ROOT = Pathname.new(__dir__).join("..").expand_path
ATTEMPT_ROOT = ROOT.join("work/normal-01-v312-20260806/attempt-03")
WORK_ROOT = ATTEMPT_ROOT.join("runtime-clean-benchmark")
RUNTIME_DIR = ATTEMPT_ROOT.join("runtime-regression/runtime")
ILLUSTRATOR_APP = "/Applications/Adobe Illustrator 2026/Adobe Illustrator.app"
VARIANTS = {
  "baseline" => {
    "baseAi" => ROOT.join("templates/normal-01/2026.08.05.3/base_templete.ai"),
    "commonInput" => ATTEMPT_ROOT.join("runtime-regression/common-input"),
  },
  "candidate" => {
    "baseAi" => ROOT.join("templates/normal-01/2026.08.06.1/base_templete.ai"),
    "commonInput" => ATTEMPT_ROOT.join("runtime-preprocessed/common-input"),
  },
}.freeze
RUN_ORDER = %w[baseline candidate candidate baseline baseline candidate].freeze

def write_json(path, payload)
  path.write("#{JSON.pretty_generate(payload)}\n")
end

def run_command(*command)
  output, error, status = Open3.capture3(*command)
  {
    "command" => command,
    "output" => output,
    "error" => error,
    "exitStatus" => status.exitstatus,
  }
end

def illustrator_running?
  _output, _error, status = Open3.capture3("pgrep", "-x", "Adobe Illustrator")
  status.success?
end

def wait_for_illustrator_exit!
  60.times do
    return unless illustrator_running?

    sleep 1
  end
  raise "Illustrator did not exit"
end

def wait_for_illustrator_ready!
  60.times do
    result = run_command(
      "osascript", "-e",
      "with timeout of 10 seconds\n" \
      "tell application id \"com.adobe.illustrator\" to get version\n" \
      "end timeout",
    )
    return result.fetch("output").strip if result.fetch("exitStatus").zero?

    sleep 1
  end
  raise "Illustrator restart timeout"
end

def restart_illustrator!
  if illustrator_running?
    count_result = run_command(
      "osascript", "-e",
      "with timeout of 30 seconds\n" \
      "tell application id \"com.adobe.illustrator\" to count documents\n" \
      "end timeout",
    )
    raise "cannot inspect Illustrator documents" unless count_result.fetch("exitStatus").zero?
    raise "Illustrator has open documents" unless count_result.fetch("output").strip == "0"

    quit_result = run_command(
      "osascript", "-e", "tell application id \"com.adobe.illustrator\" to quit",
    )
    raise "Illustrator quit failed: #{quit_result.fetch("error")}" unless
      quit_result.fetch("exitStatus").zero?
    wait_for_illustrator_exit!
  end
  open_result = run_command("open", "-a", ILLUSTRATOR_APP)
  raise "Illustrator launch failed: #{open_result.fetch("error")}" unless
    open_result.fetch("exitStatus").zero?

  wait_for_illustrator_ready!
end

def copy_input!(source_directory, destination_directory, base_ai)
  FileUtils.mkdir_p(destination_directory)
  source_directory.children.each do |source|
    FileUtils.cp_r(source, destination_directory.join(source.basename), preserve: true)
  end
  FileUtils.cp(base_ai, destination_directory.join("base_templete.ai"), preserve: true)
end

def timing_measurements(path)
  measurements = {}
  path.read.tr("\r", "\n").each_line do |line|
    if (match = line.match(/^\[TIME\] refreshWorkingDocumentMs stage=(\S+) duration=(\d+)/))
      measurements["refreshWorkingDocumentMs.#{match[1]}"] = Integer(match[2])
    elsif (match = line.match(/^\[TIME\] ([A-Za-z]+Ms)=(\d+)/))
      measurements[match[1]] = Integer(match[2])
    end
  end
  raise "totalMs is missing: #{path}" unless measurements.key?("totalMs")

  measurements
end

def run_record!(sequence, variant)
  variant_config = VARIANTS.fetch(variant)
  run_name = format("run-%02d-%s", sequence, variant)
  job_directory = WORK_ROOT.join(run_name)
  raise "clean benchmark job exists: #{job_directory}" if job_directory.exist?

  restart_started = Time.now
  illustrator_version = restart_illustrator!
  restart_duration = Time.now - restart_started
  copy_input!(
    variant_config.fetch("commonInput"), job_directory.join("input"),
    variant_config.fetch("baseAi"),
  )
  outputs = ResidentialFlyerLocal::Runner.new(
    job_dir: job_directory,
    runtime_dir: RUNTIME_DIR,
    required_fonts_json: job_directory.join("input/required_fonts.json"),
    timeout_seconds: 1200,
  ).run!
  local_run = JSON.parse(job_directory.join("output/local_run.json").read)
  log_path = Pathname.new(outputs.fetch("inject_content_to_final_output.log"))
  {
    "sequence" => sequence,
    "variant" => variant,
    "illustratorVersion" => illustrator_version,
    "restartDurationSeconds" => restart_duration.round(3),
    "baseAiBytes" => variant_config.fetch("baseAi").size,
    "baseAiSha256" => Digest::SHA256.file(variant_config.fetch("baseAi")).hexdigest,
    "localDurationSeconds" => local_run.fetch("durationSeconds"),
    "timingsMs" => timing_measurements(log_path),
    "outputAiBytes" => Pathname.new(outputs.fetch("final_output.ai")).size,
    "outputPdfBytes" => Pathname.new(outputs.fetch("final_output.pdf")).size,
    "logFailures" => log_path.read.tr("\r", "\n").lines.grep(
      /\[WARN\]|\[ERROR\]|fallback/i,
    ).map(&:strip).reject(&:empty?),
  }
end

def median(values)
  ordered = values.sort
  middle = ordered.length / 2
  return ordered[middle] if ordered.length.odd?

  (ordered[middle - 1] + ordered[middle]) / 2.0
end

def summarize(records)
  timing_names = records.flat_map { |record| record.fetch("timingsMs").keys }.uniq.sort
  {
    "runCount" => records.length,
    "localDurationSeconds" => {
      "values" => records.map { |record| record.fetch("localDurationSeconds") },
      "median" => median(records.map { |record| record.fetch("localDurationSeconds") }),
    },
    "timingsMs" => timing_names.to_h do |name|
      values = records.map { |record| record.dig("timingsMs", name) }
      raise "timing is missing: #{name}" if values.any?(&:nil?)

      [name, { "values" => values, "median" => median(values) }]
    end,
    "outputAiBytes" => {
      "values" => records.map { |record| record.fetch("outputAiBytes") },
      "median" => median(records.map { |record| record.fetch("outputAiBytes") }),
    },
    "outputPdfBytes" => {
      "values" => records.map { |record| record.fetch("outputPdfBytes") },
      "median" => median(records.map { |record| record.fetch("outputPdfBytes") }),
    },
  }
end

[RUNTIME_DIR, *VARIANTS.values.flat_map(&:values)].each do |path|
  raise "required clean benchmark input is missing: #{path}" unless path.exist?
end
raise "clean benchmark root exists: #{WORK_ROOT}" if WORK_ROOT.exist?

FileUtils.mkdir_p(WORK_ROOT)
records = RUN_ORDER.each_with_index.map do |variant, index|
  record = run_record!(index + 1, variant)
  write_json(WORK_ROOT.join(format("run-%02d.json", index + 1)), record)
  record
end
summaries = records.group_by { |record| record.fetch("variant") }.transform_values do |group|
  summarize(group)
end
baseline_total = summaries.dig("baseline", "timingsMs", "totalMs", "median")
candidate_total = summaries.dig("candidate", "timingsMs", "totalMs", "median")
baseline_local = summaries.dig("baseline", "localDurationSeconds", "median")
candidate_local = summaries.dig("candidate", "localDurationSeconds", "median")
report = {
  "status" => records.all? { |record| record.fetch("logFailures").empty? } ? "pass" : "fail",
  "runOrder" => RUN_ORDER,
  "records" => records,
  "summaries" => summaries,
  "medianTotalSavedMs" => baseline_total - candidate_total,
  "medianTotalSavedPercent" => (
    (baseline_total - candidate_total) * 100.0 / baseline_total
  ).round(3),
  "medianLocalDurationSavedSeconds" => (baseline_local - candidate_local).round(3),
}
write_json(WORK_ROOT.join("clean-benchmark-report.json"), report)
raise "clean benchmark log contains warnings, errors, or fallback" unless
  report.fetch("status") == "pass"

puts JSON.pretty_generate(report)
