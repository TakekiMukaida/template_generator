# frozen_string_literal: true

# 公開済みnormal-01を変更せず、画像最適化候補を作業ディレクトリへ生成する。

require "digest"
require "fileutils"
require "json"
require "open3"
require "optparse"
require "pathname"

ROOT = Pathname.new(__dir__).join("..").expand_path
VERSION = "2026.08.06.1"
PREDECESSOR_VERSION = "2026.08.05.3"
PREDECESSOR_AI_SHA256 =
  "53bc7dc6eda09f4da95eaa1234868dd38e0efe9d439ed9ad149b84fbc654116d"
PREDECESSOR_DIR = ROOT.join("templates", "normal-01", PREDECESSOR_VERSION)
BUILDER = ROOT.join(
  "scripts/20260806230100_build_normal_01_v312_image_optimization.jsx",
)
MAX_AI_BYTES = 20 * 1024 * 1024
MAX_RASTER_PPI = 305.0
PHOTO_TARGETS = %w[
  living
  bathroom
  powderroom
  kitchen
].map do |photo_id|
  {
    "groupName" => "img_#{photo_id}",
    "rasterName" => "img_#{photo_id}__placeholder",
    "targetResolution" => 72.0,
  }
end.freeze
FIXED_TARGETS = [
  {
    "id" => "parts_fixed_right",
    "name" => "",
    "topLayer" => "パーツ",
    "expectedBounds" => {
      "left" => 775.260,
      "top" => -413.165,
      "right" => 821.319,
      "bottom" => -447.871,
    },
    "maximumBoundsDistance" => 2.0,
    "targetResolution" => 300.0,
  },
  {
    "id" => "parts_fixed_left",
    "name" => "",
    "topLayer" => "パーツ",
    "expectedBounds" => {
      "left" => 731.744,
      "top" => -408.944,
      "right" => 779.744,
      "bottom" => -444.464,
    },
    "maximumBoundsDistance" => 2.0,
    "targetResolution" => 300.0,
  },
  {
    "id" => "parts_kv",
    "name" => "kv.psd",
    "topLayer" => "パーツ",
    "expectedBounds" => {
      "left" => 598.079,
      "top" => -452.794,
      "right" => 675.479,
      "bottom" => -495.881,
    },
    "maximumBoundsDistance" => 2.0,
    "targetResolution" => 300.0,
  },
].freeze

def parse_options
  options = { attempt: "attempt-01" }
  OptionParser.new do |parser|
    parser.on("--attempt NAME") { |value| options[:attempt] = value }
  end.parse!
  abort("attempt name is invalid") unless options[:attempt].match?(/\Aattempt-\d{2}\z/)
  options
end

def write_json(path, payload)
  path.write("#{JSON.pretty_generate(payload)}\n")
end

def sha256(path)
  Digest::SHA256.file(path).hexdigest
end

def escape_apple_script_string(value)
  value.to_s.gsub("\\", "\\\\").gsub('"', '\\"')
end

def run_command!(*command, allow_difference: false)
  output, error, status = Open3.capture3(*command)
  if !status.success? && !(allow_difference && status.exitstatus == 1)
    raise "command failed (#{command.join(" ")}):\n#{output}\n#{error}"
  end
  [output, error, status]
end

def parse_pdfimages(output)
  output.lines.filter_map do |line|
    columns = line.split
    next unless columns.length >= 14 && columns[0].match?(/\A\d+\z/)

    {
      "page" => Integer(columns[0]),
      "number" => Integer(columns[1]),
      "type" => columns[2],
      "width" => Integer(columns[3]),
      "height" => Integer(columns[4]),
      "color" => columns[5],
      "xPpi" => Float(columns[12]),
      "yPpi" => Float(columns[13]),
      "size" => columns[14],
    }
  end
end

def execute_illustrator!(jsx_path, config_path)
  escaped_jsx = escape_apple_script_string(jsx_path)
  escaped_config = escape_apple_script_string(config_path)
  apple_script = <<~APPLESCRIPT
    with timeout of 1200 seconds
      tell application id "com.adobe.illustrator" to do javascript (POSIX file "#{escaped_jsx}") with arguments {"#{escaped_config}"}
    end timeout
  APPLESCRIPT
  run_command!("osascript", "-e", apple_script)
end

def build_visual_evidence!(source_png, candidate_png, evidence_directory)
  overlay = evidence_directory.join("source-candidate-overlay-50.png")
  absolute_diff = evidence_directory.join("source-candidate-absolute-diff.png")
  contact_sheet = evidence_directory.join("source-candidate-contact-sheet.png")
  run_command!(
    "magick", source_png.to_s, candidate_png.to_s,
    "-compose", "blend", "-define", "compose:args=50,50", "-composite", overlay.to_s,
  )
  run_command!(
    "magick", source_png.to_s, candidate_png.to_s,
    "-compose", "difference", "-composite", absolute_diff.to_s,
  )
  run_command!(
    "magick", "montage", source_png.to_s, candidate_png.to_s,
    overlay.to_s, absolute_diff.to_s,
    "-tile", "2x2", "-geometry", "+12+12", contact_sheet.to_s,
  )
  _, difference_output, = run_command!(
    "magick", "compare", "-metric", "AE",
    source_png.to_s, candidate_png.to_s, "null:",
    allow_difference: true,
  )
  changed_pixels = difference_output[/\(([^)]+)\)/, 1] || difference_output.split.first
  {
    "absoluteErrorPixels" => Float(changed_pixels).round,
    "overlay" => overlay.to_s,
    "absoluteDiff" => absolute_diff.to_s,
    "contactSheet" => contact_sheet.to_s,
  }
end

options = parse_options
work_root = ROOT.join("work/normal-01-v312-20260806", options.fetch(:attempt))
input_directory = work_root.join("input")
output_directory = work_root.join("output")
evidence_directory = work_root.join("evidence")
config_path = work_root.join("build.config.json")
predecessor_ai = PREDECESSOR_DIR.join("base_templete.ai")
candidate_ai = output_directory.join("base_templete.ai")
report_path = output_directory.join("build-report.json")
source_png = evidence_directory.join("source-base.png")
candidate_png = evidence_directory.join("candidate-base.png")

raise "work directory already exists: #{work_root}" if work_root.exist?
raise "predecessor AI is missing: #{predecessor_ai}" unless predecessor_ai.file?
raise "builder is missing: #{BUILDER}" unless BUILDER.file?
raise "predecessor SHA-256 mismatch" unless sha256(predecessor_ai) == PREDECESSOR_AI_SHA256

FileUtils.mkdir_p([input_directory, output_directory, evidence_directory])
FileUtils.cp(predecessor_ai, input_directory.join("base_templete.ai"), preserve: true)
FileUtils.cp(BUILDER, work_root.join(BUILDER.basename), preserve: true)
write_json(
  config_path,
  {
    "version" => VERSION,
    "inputAi" => "input/base_templete.ai",
    "outputs" => {
      "baseAi" => "output/base_templete.ai",
      "sourcePng" => "evidence/source-base.png",
      "candidatePng" => "evidence/candidate-base.png",
      "reportJson" => "output/build-report.json",
    },
    "dynamicTargets" => PHOTO_TARGETS,
    "fixedTargets" => FIXED_TARGETS,
    "pngScalePercent" => 416.667,
  },
)

execute_illustrator!(work_root.join(BUILDER.basename), config_path)
raise "build report is missing" unless report_path.file?
report = JSON.parse(report_path.read)
raise "Illustrator build failed: #{report.inspect}" unless report["status"] == "pass"
raise "Illustrator inherited open documents" unless report.fetch("beforeDocuments").empty?
raise "Illustrator left open documents" unless report.fetch("afterDocuments").empty?
raise "reopen audit failed" unless report.dig("reopenedAudit", "status") == "pass"
raise "candidate AI is missing" unless candidate_ai.file?
raise "candidate AI is larger than #{MAX_AI_BYTES} bytes" if candidate_ai.size > MAX_AI_BYTES

pdfimages_output, = run_command!("pdfimages", "-list", candidate_ai.to_s)
work_root.join("pdfimages-list.txt").write(pdfimages_output)
raster_rows = parse_pdfimages(pdfimages_output)
raise "candidate contains no embedded raster" if raster_rows.empty?
oversized_rasters = raster_rows.select do |row|
  row.fetch("xPpi") > MAX_RASTER_PPI || row.fetch("yPpi") > MAX_RASTER_PPI
end
raise "candidate still contains over-resolution rasters: #{oversized_rasters.inspect}" unless
  oversized_rasters.empty?

pdfinfo_output, = run_command!("pdfinfo", candidate_ai.to_s)
work_root.join("pdfinfo.txt").write(pdfinfo_output)
visual_evidence = build_visual_evidence!(source_png, candidate_png, evidence_directory)
metrics = {
  "status" => "pass",
  "version" => VERSION,
  "predecessorVersion" => PREDECESSOR_VERSION,
  "predecessorAiSha256" => PREDECESSOR_AI_SHA256,
  "candidateAiSha256" => sha256(candidate_ai),
  "sourceAiBytes" => predecessor_ai.size,
  "candidateAiBytes" => candidate_ai.size,
  "savedBytes" => predecessor_ai.size - candidate_ai.size,
  "savedPercent" => ((predecessor_ai.size - candidate_ai.size) * 100.0 / predecessor_ai.size).round(3),
  "maximumRasterPpi" => raster_rows.flat_map { |row| [row.fetch("xPpi"), row.fetch("yPpi")] }.max,
  "rasterRows" => raster_rows,
  "visualEvidence" => visual_evidence,
  "buildReport" => report_path.to_s,
}
write_json(work_root.join("optimization-metrics.json"), metrics)

puts JSON.pretty_generate(metrics)
