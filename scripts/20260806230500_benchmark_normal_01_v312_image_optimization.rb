# frozen_string_literal: true

# 現行版と画像最適化候補を交互に実行し、Illustrator処理時間の中央値を比較する。

require "digest"
require "fileutils"
require "json"
require "pathname"
require_relative "../lib/residential_flyer_local"

ROOT = Pathname.new(__dir__).join("..").expand_path
REGRESSION_ROOT = ROOT.join(
  "work/normal-01-v312-20260806/attempt-03/runtime-regression",
)
WORK_ROOT = ROOT.join(
  "work/normal-01-v312-20260806/attempt-03/runtime-benchmark",
)
RUNTIME_DIR = REGRESSION_ROOT.join("runtime")
COMMON_INPUT = REGRESSION_ROOT.join("common-input")
BASE_AI_FILES = {
  "baseline" => ROOT.join("templates/normal-01/2026.08.05.3/base_templete.ai"),
  "candidate" => ROOT.join(
    "work/normal-01-v312-20260806/attempt-03/output/base_templete.ai",
  ),
}.freeze
RUN_ORDER = %w[candidate baseline baseline candidate candidate baseline].freeze

def write_json(path, payload)
  path.write("#{JSON.pretty_generate(payload)}\n")
end

def copy_common_input!(destination_directory)
  FileUtils.mkdir_p(destination_directory)
  COMMON_INPUT.children.each do |source|
    FileUtils.cp_r(source, destination_directory.join(source.basename), preserve: true)
  end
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
  run_name = format("run-%02d-%s", sequence, variant)
  job_directory = WORK_ROOT.join(run_name)
  input_directory = job_directory.join("input")
  raise "benchmark job already exists: #{job_directory}" if job_directory.exist?

  copy_common_input!(input_directory)
  base_ai = BASE_AI_FILES.fetch(variant)
  FileUtils.cp(base_ai, input_directory.join("base_templete.ai"), preserve: true)
  outputs = ResidentialFlyerLocal::Runner.new(
    job_dir: job_directory,
    runtime_dir: RUNTIME_DIR,
    required_fonts_json: input_directory.join("required_fonts.json"),
    timeout_seconds: 1200,
  ).run!
  local_run = JSON.parse(job_directory.join("output/local_run.json").read)
  log_path = Pathname.new(outputs.fetch("inject_content_to_final_output.log"))
  {
    "sequence" => sequence,
    "variant" => variant,
    "baseAiBytes" => base_ai.size,
    "baseAiSha256" => Digest::SHA256.file(base_ai).hexdigest,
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

[RUNTIME_DIR, COMMON_INPUT, *BASE_AI_FILES.values].each do |path|
  raise "required benchmark input is missing: #{path}" unless path.exist?
end
raise "work root already exists: #{WORK_ROOT}" if WORK_ROOT.exist?

FileUtils.mkdir_p(WORK_ROOT)
records = RUN_ORDER.each_with_index.map do |variant, index|
  record = run_record!(index + 1, variant)
  write_json(WORK_ROOT.join(format("run-%02d.json", index + 1)), record)
  record
end
grouped = records.group_by { |record| record.fetch("variant") }
summaries = grouped.transform_values { |variant_records| summarize(variant_records) }
baseline_total = summaries.dig("baseline", "timingsMs", "totalMs", "median")
candidate_total = summaries.dig("candidate", "timingsMs", "totalMs", "median")
report = {
  "status" => records.all? { |record| record.fetch("logFailures").empty? } ? "pass" : "fail",
  "runOrder" => RUN_ORDER,
  "records" => records,
  "summaries" => summaries,
  "medianTotalSavedMs" => baseline_total - candidate_total,
  "medianTotalSavedPercent" => (
    (baseline_total - candidate_total) * 100.0 / baseline_total
  ).round(3),
}
write_json(WORK_ROOT.join("benchmark-report.json"), report)
raise "benchmark log contains warnings, errors, or fallback" unless report.fetch("status") == "pass"

puts JSON.pretty_generate(report)
