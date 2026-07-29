#!/usr/bin/env ruby
# frozen_string_literal: true

# predecessor / candidate embedded PDF / clean PDFを300dpiで比較し、Gate1 visual証拠を作る。

require "fileutils"
require "json"
require "open3"
require "pathname"

ROOT = Pathname(__dir__).parent
VERSION = ENV.fetch("GRACEVISTA_VERSION", "2026.07.29.1")
PREDECESSOR_AI = Pathname(
  "/Users/takekimukaida/Documents/Internship/AITech/auto-flyer/" \
    "templete_generator/work/uncommitted-template-source-archive-20260729/" \
    "templates/gracevista-4/2026.07.23.1/base_templete.ai",
)
CANDIDATE_AI = ROOT.join("templates/gracevista-4", VERSION, "base_templete.ai")
GATE1_DIR = ROOT.join(
  "work/gracevista-4-#{VERSION}-candidate/evidence/gate1",
)
CLEAN_PDF = GATE1_DIR.join("visual/candidate-clean.pdf")
OUTPUT_DIR = GATE1_DIR.join("visual-comparison")

def run!(*command)
  stdout, stderr, status = Open3.capture3(*command)
  return [stdout, stderr] if status.success?

  abort("command failed: #{command.join(' ')}\n#{stdout}\n#{stderr}")
end

def absolute_error_pixels(before, after)
  _stdout, stderr, status = Open3.capture3(
    "magick",
    "compare",
    "-metric",
    "AE",
    before.to_s,
    after.to_s,
    "null:",
  )
  abort("image comparison failed: #{stderr}") unless [0, 1].include?(status.exitstatus)

  metric = stderr.strip
  parenthetical_pixels = metric.match(/\((\d+)\)\z/)
  return Integer(parenthetical_pixels[1], 10) if parenthetical_pixels

  Float(metric.split.first).round
end

def difference_bounds(before, after)
  stdout, _stderr = run!(
    "magick",
    before.to_s,
    after.to_s,
    "-compose",
    "difference",
    "-composite",
    "-trim",
    "-format",
    "%@",
    "info:",
  )
  stdout.strip
end

def render_pdf(input, output)
  prefix = output.to_s.delete_suffix(".png")
  run!(
    "pdftoppm",
    "-png",
    "-r",
    "300",
    "-singlefile",
    input.to_s,
    prefix,
  )
  abort("render missing: #{output}") unless output.file?
end

def write_pair_artifacts(before, after, stem, output_dir)
  run!(
    "magick",
    before.to_s,
    after.to_s,
    "-compose",
    "blend",
    "-define",
    "compose:args=50",
    "-composite",
    output_dir.join("#{stem}-overlay-50.png").to_s,
  )
  run!(
    "magick",
    before.to_s,
    after.to_s,
    "-compose",
    "difference",
    "-composite",
    output_dir.join("#{stem}-absolute-diff.png").to_s,
  )
end

abort("visual output already exists") if OUTPUT_DIR.exist?
[PREDECESSOR_AI, CANDIDATE_AI, CLEAN_PDF].each do |path|
  abort("missing visual input: #{path}") unless path.file?
end
FileUtils.mkdir_p(OUTPUT_DIR)

source_png = OUTPUT_DIR.join("source-embedded-300dpi.png")
candidate_png = OUTPUT_DIR.join("candidate-embedded-300dpi.png")
clean_png = OUTPUT_DIR.join("candidate-clean-300dpi.png")
render_pdf(PREDECESSOR_AI, source_png)
render_pdf(CANDIDATE_AI, candidate_png)
render_pdf(CLEAN_PDF, clean_png)

write_pair_artifacts(
  source_png,
  candidate_png,
  "source-candidate",
  OUTPUT_DIR,
)
write_pair_artifacts(
  candidate_png,
  clean_png,
  "embedded-clean",
  OUTPUT_DIR,
)

crops = {
  "life" => "520x440+100+1020",
  "access" => "460x500+130+570",
  "photo" => "2350x1570+950+150",
  "plan" => "1150x1500+2050+1550",
  "equipment" => "650x450+70+1600",
  "text" => "2200x500+1250+1600",
}
crops.each do |name, geometry|
  [source_png, candidate_png, clean_png].each do |image|
    run!(
      "magick",
      image.to_s,
      "-crop",
      geometry,
      "+repage",
      OUTPUT_DIR.join("#{image.basename('.png')}-#{name}-crop.png").to_s,
    )
  end
end

source_candidate_ae = absolute_error_pixels(source_png, candidate_png)
embedded_clean_ae = absolute_error_pixels(candidate_png, clean_png)
source_candidate_bounds = difference_bounds(source_png, candidate_png)
crop_comparisons = crops.keys.to_h do |name|
  source_crop = OUTPUT_DIR.join("source-embedded-300dpi-#{name}-crop.png")
  candidate_crop = OUTPUT_DIR.join("candidate-embedded-300dpi-#{name}-crop.png")
  clean_crop = OUTPUT_DIR.join("candidate-clean-300dpi-#{name}-crop.png")
  [
    name,
    {
      "sourceCandidateAbsoluteErrorPixels" =>
        absolute_error_pixels(source_crop, candidate_crop),
      "embeddedCleanAbsoluteErrorPixels" =>
        absolute_error_pixels(candidate_crop, clean_crop),
    },
  ]
end
report = {
  "schemaVersion" => 1,
  "status" => embedded_clean_ae.zero? ? "pass" : "fail",
  "version" => VERSION,
  "renderResolutionDpi" => 300,
  "sourceEmbedded" => source_png.to_s,
  "candidateEmbedded" => candidate_png.to_s,
  "candidateClean" => clean_png.to_s,
  "sourceCandidate" => {
    "absoluteErrorPixels" => source_candidate_ae,
    "differenceBounds" => source_candidate_bounds,
    "expectedDifferenceScope" =>
      "life_information_full physical split only; bus and bound renames are non-visual",
  },
  "embeddedClean" => {
    "absoluteErrorPixels" => embedded_clean_ae,
    "expected" => 0,
  },
  "cropGeometries" => crops,
  "cropComparisons" => crop_comparisons,
  "humanVisualInspection" => "pending",
  "releaseReady" => false,
}
OUTPUT_DIR.join("report.json").write("#{JSON.pretty_generate(report)}\n")
puts JSON.pretty_generate(report)
exit(report["status"] == "pass" ? 0 : 1)
