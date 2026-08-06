# frozen_string_literal: true

# 300dpi前処理済み画像を候補AIへ流し、容量・PPI・描画差分を検証する。

require "digest"
require "fileutils"
require "json"
require "open3"
require "pathname"
require_relative "../lib/residential_flyer_local"

ROOT = Pathname.new(__dir__).join("..").expand_path
ATTEMPT_ROOT = ROOT.join("work/normal-01-v312-20260806/attempt-03")
WORK_ROOT = ATTEMPT_ROOT.join("runtime-preprocessed")
COMMON_INPUT = WORK_ROOT.join("common-input")
SOURCE_COMMON_INPUT = ATTEMPT_ROOT.join("runtime-regression/common-input")
FULL_SOURCE_OUTPUT = ATTEMPT_ROOT.join("runtime-regression/candidate/output")
RUNTIME_DIR = ATTEMPT_ROOT.join("runtime-regression/runtime")
CANDIDATE_AI = ROOT.join("templates/normal-01/2026.08.06.1/base_templete.ai")
JOB_ROOT = WORK_ROOT.join("candidate")
EVIDENCE_DIR = WORK_ROOT.join("evidence")
MAX_RASTER_PPI = 305.0
PHOTO_RASTER_BOUNDS = {
  "living" => [-47.954, -37.359, 443.350, -364.895],
  "bathroom" => [251.163, -333.196, 412.451, -440.721],
  "powderroom" => [390.984, -335.513, 496.175, -475.768],
  "kitchen" => [495.349, -302.869, 604.679, -466.831],
}.freeze

def write_json(path, payload)
  path.write("#{JSON.pretty_generate(payload)}\n")
end

def run_command!(*command, allow_difference: false)
  output, error, status = Open3.capture3(*command)
  if !status.success? && !(allow_difference && status.exitstatus == 1)
    raise "command failed (#{command.join(" ")}):\n#{output}\n#{error}"
  end
  [output, error, status]
end

def copy_remaining_common_inputs!
  SOURCE_COMMON_INPUT.children.each do |source|
    next if %w[img image_replace.config.json].include?(source.basename.to_s)

    destination = COMMON_INPUT.join(source.basename)
    next if destination.exist?

    FileUtils.cp_r(source, destination, preserve: true)
  end
end

def copy_job_input!
  input_directory = JOB_ROOT.join("input")
  FileUtils.mkdir_p(input_directory)
  COMMON_INPUT.children.each do |source|
    FileUtils.cp_r(source, input_directory.join(source.basename), preserve: true)
  end
  FileUtils.cp(CANDIDATE_AI, input_directory.join("base_templete.ai"), preserve: true)
end

def render_pdf!(source, destination)
  run_command!(
    "pdftoppm", "-f", "1", "-l", "1", "-singlefile", "-png", "-r", "300",
    source.to_s, destination.sub_ext("").to_s,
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

def photo_mask_rectangles(config, width, height)
  config.fetch("rules").map do |rule|
    photo_id = rule.fetch("match")[/img_([a-z]+)/, 1]
    bounds = PHOTO_RASTER_BOUNDS.fetch(photo_id)
    visible_window = rule.fetch("preprocess").fetch("visibleWindow")
    left, top, right, bottom = bounds
    image_width = right - left
    image_height = top - bottom
    visible_left = left + (image_width * visible_window.fetch("x"))
    visible_top = top - (image_height * visible_window.fetch("y"))
    visible_right = visible_left + (image_width * visible_window.fetch("width"))
    visible_bottom = visible_top - (image_height * visible_window.fetch("height"))
    scale = 300.0 / 72.0
    padding = 12
    x1 = [(visible_left * scale).floor - padding, 0].max
    y1 = [(-visible_top * scale).floor - padding, 0].max
    x2 = [(visible_right * scale).ceil + padding, width - 1].min
    y2 = [(-visible_bottom * scale).ceil + padding, height - 1].min
    "rectangle #{x1},#{y1} #{x2},#{y2}"
  end
end

def build_visual_evidence!(full_source_png, preprocessed_png, config)
  FileUtils.mkdir_p(EVIDENCE_DIR)
  absolute_diff = EVIDENCE_DIR.join("full-source-preprocessed-absolute-diff.png")
  overlay = EVIDENCE_DIR.join("full-source-preprocessed-overlay-50.png")
  outside_diff = EVIDENCE_DIR.join("outside-photo-mask-diff.png")
  mask = EVIDENCE_DIR.join("photo-mask.png")
  black = EVIDENCE_DIR.join("black-reference.png")
  run_command!(
    "magick", full_source_png.to_s, preprocessed_png.to_s,
    "-compose", "difference", "-composite", absolute_diff.to_s,
  )
  run_command!(
    "magick", full_source_png.to_s, preprocessed_png.to_s,
    "-compose", "blend", "-define", "compose:args=50,50", "-composite", overlay.to_s,
  )
  dimensions, = run_command!("magick", "identify", "-format", "%w %h", full_source_png.to_s)
  width, height = dimensions.split.map { |value| Integer(value) }
  rectangles = photo_mask_rectangles(config, width, height)
  run_command!(
    "magick", "-size", "#{width}x#{height}", "xc:black", "-fill", "white",
    "-draw", rectangles.join(" "), mask.to_s,
  )
  run_command!(
    "magick", absolute_diff.to_s, "(", mask.to_s, "-negate", ")",
    "-compose", "multiply", "-composite", outside_diff.to_s,
  )
  run_command!("magick", "-size", "#{width}x#{height}", "xc:black", black.to_s)
  {
    "totalChangedPixels" => compare_metric(full_source_png, preprocessed_png),
    "outsidePhotoMaskChangedPixels" => compare_metric(black, outside_diff),
    "fullSource" => full_source_png.to_s,
    "preprocessed" => preprocessed_png.to_s,
    "overlay" => overlay.to_s,
    "absoluteDiff" => absolute_diff.to_s,
    "photoMask" => mask.to_s,
    "outsidePhotoMaskDiff" => outside_diff.to_s,
  }
end

def comparable_items(path)
  JSON.parse(path.read).fetch("items").sort.to_h do |name, item|
    [
      name,
      item.slice(
        "finalText", "fontSize", "lineCount", "position", "visibleBounds",
        "fits", "appliedStyle", "layoutPolicy",
      ),
    ]
  end
end

def log_failures(path)
  path.read.tr("\r", "\n").lines.grep(
    /\[WARN\]|\[ERROR\]|fallback/i,
  ).map(&:strip).reject(&:empty?)
end

def pdf_image_rows(path)
  output, = run_command!("pdfimages", "-list", path.to_s)
  output.lines.filter_map do |line|
    columns = line.split
    next unless columns.length >= 14 && columns[0].match?(/\A\d+\z/)

    {
      "page" => Integer(columns[0]),
      "number" => Integer(columns[1]),
      "type" => columns[2],
      "width" => Integer(columns[3]),
      "height" => Integer(columns[4]),
      "xPpi" => Float(columns[12]),
      "yPpi" => Float(columns[13]),
    }
  end
end

required_paths = [COMMON_INPUT, SOURCE_COMMON_INPUT, FULL_SOURCE_OUTPUT, RUNTIME_DIR, CANDIDATE_AI]
required_paths.each do |path|
  raise "required input is missing: #{path}" unless path.exist?
end
resume = ARGV.delete("--resume")
raise "unknown arguments: #{ARGV.join(" ")}" unless ARGV.empty?
if JOB_ROOT.exist? && !resume
  raise "preprocessed job already exists: #{JOB_ROOT}; pass --resume"
end
raise "cannot resume missing job: #{JOB_ROOT}" if resume && !JOB_ROOT.exist?

unless resume
  copy_remaining_common_inputs!
  copy_job_input!
end
outputs = if resume
            ResidentialFlyerLocal::REQUIRED_OUTPUT_FILENAMES.to_h do |filename|
              path = JOB_ROOT.join("output", filename)
              raise "existing preprocessed output is missing: #{path}" unless path.file?

              [filename, path]
            end
          else
            ResidentialFlyerLocal::Runner.new(
              job_dir: JOB_ROOT,
              runtime_dir: RUNTIME_DIR,
              required_fonts_json: JOB_ROOT.join("input/required_fonts.json"),
              timeout_seconds: 1200,
            ).run!
          end
local_run = JSON.parse(JOB_ROOT.join("output/local_run.json").read)
config = JSON.parse(COMMON_INPUT.join("image_replace.config.json").read)

FileUtils.mkdir_p(EVIDENCE_DIR)
rendered = {}
{
  "full-source" => FULL_SOURCE_OUTPUT.join("final_output.pdf"),
  "preprocessed" => outputs.fetch("final_output.pdf"),
}.each do |name, source|
  destination = EVIDENCE_DIR.join("#{name}-300dpi.png")
  render_pdf!(Pathname.new(source), destination)
  rendered[name] = destination
end
visual = build_visual_evidence!(
  rendered.fetch("full-source"), rendered.fetch("preprocessed"), config,
)
rows = pdf_image_rows(Pathname.new(outputs.fetch("final_output.pdf")))
full_rows = pdf_image_rows(FULL_SOURCE_OUTPUT.join("final_output.pdf"))
photo_rows = rows.first(4)
oversized_photo_rows = photo_rows.select do |row|
  row.fetch("xPpi") > MAX_RASTER_PPI || row.fetch("yPpi") > MAX_RASTER_PPI
end
expected_photo_dimensions = config.fetch("rules").map do |rule|
  preprocess = rule.fetch("preprocess")
  [preprocess.fetch("widthPx"), preprocess.fetch("heightPx")]
end.sort
actual_photo_dimensions = photo_rows.map do |row|
  [row.fetch("width"), row.fetch("height")]
end.sort
comparable_non_photo_rows = lambda do |target_rows|
  target_rows.drop(4).map do |row|
    row.slice("type", "width", "height", "xPpi", "yPpi")
  end
end
non_photo_raster_rows_equal =
  comparable_non_photo_rows.call(full_rows) == comparable_non_photo_rows.call(rows)
preexisting_oversized_rows = rows.drop(4).select do |row|
  row.fetch("xPpi") > MAX_RASTER_PPI || row.fetch("yPpi") > MAX_RASTER_PPI
end
full_adjusted = FULL_SOURCE_OUTPUT.join("adjusted_text_bounds.json")
preprocessed_adjusted = Pathname.new(outputs.fetch("adjusted_text_bounds.json"))
output_log = Pathname.new(outputs.fetch("inject_content_to_final_output.log"))
source_image_bytes = WORK_ROOT.join("original-input/img").children.sum(&:size)
preprocessed_image_bytes = COMMON_INPUT.join("img").children.sum(&:size)
full_ai = FULL_SOURCE_OUTPUT.join("final_output.ai")
full_pdf = FULL_SOURCE_OUTPUT.join("final_output.pdf")
preprocessed_ai = Pathname.new(outputs.fetch("final_output.ai"))
preprocessed_pdf = Pathname.new(outputs.fetch("final_output.pdf"))
report = {
  "status" => "pass",
  "candidateAiSha256" => Digest::SHA256.file(CANDIDATE_AI).hexdigest,
  "sourceImageBytes" => source_image_bytes,
  "preprocessedImageBytes" => preprocessed_image_bytes,
  "inputImageSavedBytes" => source_image_bytes - preprocessed_image_bytes,
  "inputImageSavedPercent" => (
    (source_image_bytes - preprocessed_image_bytes) * 100.0 / source_image_bytes
  ).round(3),
  "fullSourceOutputAiBytes" => full_ai.size,
  "preprocessedOutputAiBytes" => preprocessed_ai.size,
  "outputAiSavedBytes" => full_ai.size - preprocessed_ai.size,
  "fullSourceOutputPdfBytes" => full_pdf.size,
  "preprocessedOutputPdfBytes" => preprocessed_pdf.size,
  "outputPdfSavedBytes" => full_pdf.size - preprocessed_pdf.size,
  "preprocessedRun" => local_run,
  "photoRasterRows" => photo_rows,
  "maximumPhotoRasterPpi" => photo_rows.flat_map do |row|
    [row.fetch("xPpi"), row.fetch("yPpi")]
  end.max,
  "photoRasterDimensionsMatchContract" =>
    actual_photo_dimensions == expected_photo_dimensions,
  "nonPhotoRasterRowsEqual" => non_photo_raster_rows_equal,
  "preexistingOversizedNonPhotoRasterRows" => preexisting_oversized_rows,
  "adjustedItemsEqual" => comparable_items(full_adjusted) == comparable_items(preprocessed_adjusted),
  "logFailures" => log_failures(output_log),
  "visual" => visual,
}
failures = []
failures << "preprocessed photo output contains over-resolution rasters" unless
  oversized_photo_rows.empty?
failures << "preprocessed photo dimensions differ from the 300dpi contract" unless
  report.fetch("photoRasterDimensionsMatchContract")
failures << "non-photo raster rows changed" unless non_photo_raster_rows_equal
failures << "adjusted text items differ" unless report.fetch("adjustedItemsEqual")
failures << "runtime log contains warnings, errors, or fallback" unless report.fetch("logFailures").empty?
unless visual.fetch("outsidePhotoMaskChangedPixels").zero?
  failures << "preprocessed output differs outside the photo mask"
end
failures << "preprocessed AI is not smaller" unless preprocessed_ai.size < full_ai.size
failures << "preprocessed PDF is not smaller" unless preprocessed_pdf.size < full_pdf.size
report["failures"] = failures
report["status"] = failures.empty? ? "pass" : "fail"
write_json(WORK_ROOT.join("preprocessed-runtime-report.json"), report)
raise "preprocessed runtime validation failed: #{failures.join(", ")}" unless failures.empty?

puts JSON.pretty_generate(report)
