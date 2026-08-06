# frozen_string_literal: true

# 現行版と画像最適化候補へ同一入力を流し、描画差分と処理時間を比較する。

require "digest"
require "fileutils"
require "json"
require "open3"
require "pathname"
require_relative "../lib/residential_flyer_local"

ROOT = Pathname.new(__dir__).join("..").expand_path
RESIDENTIAL_ROOT = ROOT.join("../residential-flyer").expand_path
WORK_ROOT = ROOT.join(
  "work/normal-01-v312-20260806/attempt-03/runtime-regression",
)
RUNTIME_DIR = WORK_ROOT.join("runtime")
PREDECESSOR_AI = ROOT.join(
  "templates/normal-01/2026.08.05.3/base_templete.ai",
)
CANDIDATE_AI = ROOT.join(
  "work/normal-01-v312-20260806/attempt-03/output/base_templete.ai",
)
BENCHMARK_ROOT = RESIDENTIAL_ROOT.join(
  "output/performance/illustrator-worker-20260806/reopen-postprocess-candidate/runs/run-01",
)
JOB_JSON = BENCHMARK_ROOT.join("job.json")
IMAGE_REPLACE_CONFIG = BENCHMARK_ROOT.join("generated_image_replace.config.json")
CONTAINER_NAME = "flyer-uploads"
FIXED_RASTER_BOUNDS = [
  [775.260, -413.165, 821.319, -447.871],
  [731.744, -408.944, 779.744, -444.464],
  [598.079, -452.794, 675.479, -495.881],
].freeze
OUTPUT_FILENAMES = %w[
  final_output.ai
  final_output.pdf
  inject_content_to_final_output.log
  adjusted_text_bounds.json
].freeze

def write_json(path, payload)
  path.write("#{JSON.pretty_generate(payload)}\n")
end

def run_command!(*command, allow_difference: false, chdir: nil)
  options = chdir ? { chdir: chdir.to_s } : {}
  output, error, status = Open3.capture3(*command, **options)
  if !status.success? && !(allow_difference && status.exitstatus == 1)
    raise "command failed (#{command.join(" ")}):\n#{output}\n#{error}"
  end
  [output, error, status]
end

def storage_account_name
  stack = RESIDENTIAL_ROOT.join("infrastructure/terraform/stacks/environments/dev")
  output, = run_command!("terraform", "output", "-raw", "storage_account_name", chdir: stack)
  output.strip
end

def download_blob!(account_name, blob_key, destination)
  FileUtils.mkdir_p(destination.parent)
  run_command!(
    "az", "storage", "blob", "download",
    "--only-show-errors",
    "--auth-mode", "login",
    "--account-name", account_name,
    "--container-name", CONTAINER_NAME,
    "--name", blob_key,
    "--file", destination.to_s,
  )
end

def copy_common_input!(source_directory, destination_directory)
  FileUtils.mkdir_p(destination_directory)
  source_directory.children.each do |source|
    next if source.basename.to_s == "base_templete.ai"

    FileUtils.cp_r(source, destination_directory.join(source.basename), preserve: true)
  end
end

def prepare_downloaded_inputs!(source_directory, job_document)
  input_keys = job_document.fetch("job").fetch("input_blob_keys")
  account_name = storage_account_name
  input_keys.fetch("img").each_value do |blob_key|
    download_blob!(account_name, blob_key, source_directory.join("img", File.basename(blob_key)))
  end
  {
    "plan" => input_keys.dig("plan", "planAi"),
    "band" => input_keys.dig("band", "bandAi"),
    "qr" => input_keys.dig("qr", "qrPng"),
  }.each do |kind, blob_key|
    extension = kind == "qr" ? "png" : "ai"
    filename = kind == "qr" ? "qr.png" : "#{kind}.ai"
    download_blob!(account_name, blob_key, source_directory.join(kind, filename))
    raise "downloaded #{kind} extension mismatch" unless filename.end_with?(extension)
  end
  FileUtils.cp(IMAGE_REPLACE_CONFIG, source_directory.join("image_replace.config.json"))
  payload = job_document.fetch("job").fetch("request_payload")
  write_json(source_directory.join("adjusted_text_bounds.json"), payload)
  write_json(source_directory.join("adjusted_text_bounds.template.json"), payload)
  post_script_names = JSON.parse(
    ROOT.join("local_illustrator/jobs/standard-1/input/required_fonts.json").read,
  ).fetch("postScriptNames")
  write_json(
    source_directory.join("required_fonts.json"),
    "postScriptNames" => post_script_names,
  )
end

def sync_runtime!
  run_command!(
    "ruby", ROOT.join("scripts/sync_residential_flyer_runtime.rb").to_s,
    "--source-repo", RESIDENTIAL_ROOT.to_s,
    "--destination", RUNTIME_DIR.to_s,
  )
end

def run_job!(name, base_ai, common_input)
  job_directory = WORK_ROOT.join(name)
  input_directory = job_directory.join("input")
  raise "job already exists: #{job_directory}" if job_directory.exist?

  copy_common_input!(common_input, input_directory)
  FileUtils.cp(base_ai, input_directory.join("base_templete.ai"), preserve: true)
  runner = ResidentialFlyerLocal::Runner.new(
    job_dir: job_directory,
    runtime_dir: RUNTIME_DIR,
    required_fonts_json: input_directory.join("required_fonts.json"),
    timeout_seconds: 1200,
  )
  outputs = runner.run!
  {
    "name" => name,
    "baseAi" => base_ai.to_s,
    "baseAiBytes" => base_ai.size,
    "baseAiSha256" => Digest::SHA256.file(base_ai).hexdigest,
    "outputs" => outputs.transform_values(&:to_s),
    "localRun" => JSON.parse(job_directory.join("output/local_run.json").read),
  }
end

def existing_job_record!(name, base_ai)
  job_directory = WORK_ROOT.join(name)
  output_directory = job_directory.join("output")
  outputs = OUTPUT_FILENAMES.to_h do |filename|
    path = output_directory.join(filename)
    raise "existing output is missing: #{path}" unless path.file?

    [filename, path.to_s]
  end
  local_run_path = output_directory.join("local_run.json")
  raise "existing local run is missing: #{local_run_path}" unless local_run_path.file?

  {
    "name" => name,
    "baseAi" => base_ai.to_s,
    "baseAiBytes" => base_ai.size,
    "baseAiSha256" => Digest::SHA256.file(base_ai).hexdigest,
    "outputs" => outputs,
    "localRun" => JSON.parse(local_run_path.read),
  }
end

def render_pdf!(source, destination)
  prefix = destination.sub_ext("")
  run_command!(
    "pdftoppm", "-f", "1", "-l", "1", "-singlefile", "-png", "-r", "300",
    source.to_s, prefix.to_s,
  )
end

def compare_metric(left, right)
  _, error, = run_command!(
    "magick", "compare", "-metric", "AE", left.to_s, right.to_s, "null:",
    allow_difference: true,
  )
  measured = error[/\(([^)]+)\)/, 1] || error.split.first
  Float(measured).round
end

def build_difference_evidence!(baseline_png, candidate_png, evidence_directory, label)
  absolute_diff = evidence_directory.join("#{label}-absolute-diff.png")
  overlay = evidence_directory.join("#{label}-overlay-50.png")
  run_command!(
    "magick", baseline_png.to_s, candidate_png.to_s,
    "-compose", "difference", "-composite", absolute_diff.to_s,
  )
  run_command!(
    "magick", baseline_png.to_s, candidate_png.to_s,
    "-compose", "blend", "-define", "compose:args=50,50", "-composite", overlay.to_s,
  )
  dimensions, = run_command!("magick", "identify", "-format", "%w %h", baseline_png.to_s)
  width, height = dimensions.split.map { |value| Integer(value) }
  scale = 300.0 / 72.0
  rectangles = FIXED_RASTER_BOUNDS.map do |left, top, right, bottom|
    padding = 12
    x1 = [(left * scale).floor - padding, 0].max
    y1 = [(-top * scale).floor - padding, 0].max
    x2 = [(right * scale).ceil + padding, width - 1].min
    y2 = [(-bottom * scale).ceil + padding, height - 1].min
    "rectangle #{x1},#{y1} #{x2},#{y2}"
  end
  mask = evidence_directory.join("fixed-raster-mask.png")
  outside_diff = evidence_directory.join("#{label}-outside-fixed-raster-mask.png")
  run_command!(
    "magick", "-size", "#{width}x#{height}", "xc:black",
    "-fill", "white", "-draw", rectangles.join(" "), mask.to_s,
  )
  run_command!(
    "magick", absolute_diff.to_s, "(", mask.to_s, "-negate", ")",
    "-compose", "multiply", "-composite", outside_diff.to_s,
  )
  black = evidence_directory.join("black-reference.png")
  run_command!("magick", "-size", "#{width}x#{height}", "xc:black", black.to_s)
  {
    "totalChangedPixels" => compare_metric(baseline_png, candidate_png),
    "outsideFixedRasterMaskChangedPixels" => compare_metric(black, outside_diff),
    "baseline" => baseline_png.to_s,
    "candidate" => candidate_png.to_s,
    "overlay" => overlay.to_s,
    "absoluteDiff" => absolute_diff.to_s,
    "fixedRasterMask" => mask.to_s,
    "outsideFixedRasterMask" => outside_diff.to_s,
  }
end

def log_failures(path)
  text = path.read.tr("\r", "\n")
  text.lines.grep(/\[WARN\]|\[ERROR\]|fallback/i).map(&:strip).reject(&:empty?)
end

def comparable_items(path)
  document = JSON.parse(path.read)
  document.fetch("items").sort.to_h do |name, item|
    comparable_item = item.slice(
      "finalText", "fontSize", "lineCount", "position", "visibleBounds",
      "fits", "appliedStyle", "layoutPolicy",
    )
    [name, comparable_item]
  end
end

resume = ARGV.delete("--resume")
raise "unknown arguments: #{ARGV.join(" ")}" unless ARGV.empty?
[PREDECESSOR_AI, CANDIDATE_AI, JOB_JSON, IMAGE_REPLACE_CONFIG].each do |path|
  raise "required input is missing: #{path}" unless path.file?
end

if WORK_ROOT.exist?
  raise "work root already exists: #{WORK_ROOT}; pass --resume" unless resume

  baseline = existing_job_record!("baseline", PREDECESSOR_AI)
  candidate = existing_job_record!("candidate", CANDIDATE_AI)
else
  raise "cannot resume missing work root: #{WORK_ROOT}" if resume

  FileUtils.mkdir_p(WORK_ROOT)
  job_document = JSON.parse(JOB_JSON.read)
  common_input = WORK_ROOT.join("common-input")
  FileUtils.mkdir_p(common_input)
  prepare_downloaded_inputs!(common_input, job_document)
  sync_runtime!
  baseline = run_job!("baseline", PREDECESSOR_AI, common_input)
  candidate = run_job!("candidate", CANDIDATE_AI, common_input)
end

evidence_directory = WORK_ROOT.join("evidence")
FileUtils.mkdir_p(evidence_directory)
rendered = {}
{
  "baseline" => baseline,
  "candidate" => candidate,
}.each do |name, record|
  rendered[name] = {}
  %w[final_output.pdf final_output.ai].each do |filename|
    kind = filename.end_with?(".pdf") ? "pdf" : "ai"
    source = Pathname.new(record.fetch("outputs").fetch(filename))
    destination = evidence_directory.join("#{name}-#{kind}-300dpi.png")
    render_pdf!(source, destination)
    rendered[name][kind] = destination
  end
end

comparisons = {
  "pdf" => build_difference_evidence!(
    rendered.dig("baseline", "pdf"), rendered.dig("candidate", "pdf"),
    evidence_directory, "pdf-300dpi",
  ),
  "ai" => build_difference_evidence!(
    rendered.dig("baseline", "ai"), rendered.dig("candidate", "ai"),
    evidence_directory, "ai-300dpi",
  ),
}
baseline_adjusted = Pathname.new(baseline.dig("outputs", "adjusted_text_bounds.json"))
candidate_adjusted = Pathname.new(candidate.dig("outputs", "adjusted_text_bounds.json"))
baseline_log = Pathname.new(baseline.dig("outputs", "inject_content_to_final_output.log"))
candidate_log = Pathname.new(candidate.dig("outputs", "inject_content_to_final_output.log"))
report = {
  "status" => "pass",
  "runtimeCommit" => run_command!(
    "git", "-C", RESIDENTIAL_ROOT.to_s, "rev-parse", "HEAD",
  ).first.strip,
  "runtimeJsxSha256" => Digest::SHA256.file(
    RUNTIME_DIR.join("inject_content_to_final_output.jsx"),
  ).hexdigest,
  "baseline" => baseline,
  "candidate" => candidate,
  "durationSavedSeconds" => (
    baseline.dig("localRun", "durationSeconds") -
      candidate.dig("localRun", "durationSeconds")
  ).round(3),
  "comparisons" => comparisons,
  "adjustedItemsEqual" => comparable_items(baseline_adjusted) == comparable_items(candidate_adjusted),
  "baselineLogFailures" => log_failures(baseline_log),
  "candidateLogFailures" => log_failures(candidate_log),
}
failures = []
failures << "adjusted items differ" unless report.fetch("adjustedItemsEqual")
failures << "baseline log warnings" unless report.fetch("baselineLogFailures").empty?
failures << "candidate log warnings" unless report.fetch("candidateLogFailures").empty?
comparisons.each do |kind, comparison|
  next if comparison.fetch("outsideFixedRasterMaskChangedPixels").zero?

  failures << "#{kind} differs outside the fixed-raster mask"
end
report["failures"] = failures
report["status"] = failures.empty? ? "pass" : "fail"
write_json(WORK_ROOT.join("paired-runtime-regression.json"), report)
raise "paired runtime regression failed: #{failures.join(", ")}" unless failures.empty?

puts JSON.pretty_generate(report)
