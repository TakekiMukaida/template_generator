#!/usr/bin/env ruby
# frozen_string_literal: true

# predecessor / candidate embedded PDF / clean PDFを300dpiで比較する。

require "fileutils"
require "json"
require "open3"
require "pathname"

ROOT = Pathname(__dir__).parent
VERSION = ENV.fetch("GRACEVISTA_VERSION", "2026.07.30.1")
PREDECESSOR_AI = Pathname(
  "/Users/takekimukaida/Documents/Internship/AITech/auto-flyer/" \
    "templete_generator/work/uncommitted-template-source-archive-20260729/" \
    "templates/gracevista-7/2026.07.23.1/base_templete.ai",
)
CANDIDATE_AI =
  ROOT.join("templates/gracevista-7", VERSION, "base_templete.ai")
GATE1_DIR =
  ROOT.join("work/gracevista-7-#{VERSION}-candidate/evidence/gate1")
CLEAN_PDF = GATE1_DIR.join("visual/candidate-clean.pdf")
OUTPUT_DIR = GATE1_DIR.join("visual-comparison")

def run!(*command)
  stdout, stderr, status = Open3.capture3(*command)
  return [stdout, stderr] if status.success?

  abort("command failed: #{command.join(' ')}\n#{stdout}\n#{stderr}")
end

def metric_value(stderr)
  parenthetical = stderr.match(/\(([-+0-9.eE]+)\)/)
  token = parenthetical ? parenthetical[1] : stderr.strip.split.first
  abort("image comparison returned no metric: #{stderr}") unless token

  Float(token).round
end

def absolute_error_pixels(before, after)
  _stdout, stderr, status = Open3.capture3(
    "magick", "compare", "-metric", "AE",
    before.to_s, after.to_s, "null:",
  )
  abort("image comparison failed: #{stderr}") unless [0, 1].include?(status.exitstatus)

  metric_value(stderr)
end

def difference_bounds(before, after)
  stdout, = run!(
    "magick", before.to_s, after.to_s,
    "-compose", "difference", "-composite", "-trim",
    "-format", "%@", "info:",
  )
  stdout.strip
end

def render_pdf(input, output)
  run!(
    "pdftoppm", "-png", "-r", "300", "-singlefile",
    input.to_s, output.to_s.delete_suffix(".png"),
  )
  abort("render missing: #{output}") unless output.file?
end

def write_pair_artifacts(before, after, stem, output_dir)
  run!(
    "magick", before.to_s, after.to_s,
    "-compose", "blend", "-define", "compose:args=50", "-composite",
    output_dir.join("#{stem}-overlay-50.png").to_s,
  )
  run!(
    "magick", before.to_s, after.to_s,
    "-compose", "difference", "-composite",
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
write_pair_artifacts(source_png, candidate_png, "source-candidate", OUTPUT_DIR)
write_pair_artifacts(candidate_png, clean_png, "embedded-clean", OUTPUT_DIR)

crops = {
  "full" => "3508x2481+0+0",
  "photo" => "1250x1200+0+0",
  "plan" => "850x1300+900+0",
  "life" => "600x600+680+1260",
  "selling-points" => "650x280+2880+1760",
  "detail" => "2750x300+0+1870",
  "equipment" => "500x900+700+420",
}
crops.each do |name, geometry|
  [source_png, candidate_png, clean_png].each do |image|
    run!(
      "magick", image.to_s, "-crop", geometry, "+repage",
      OUTPUT_DIR.join("#{image.basename('.png')}-#{name}-crop.png").to_s,
    )
  end
end

source_candidate_diff =
  OUTPUT_DIR.join("source-candidate-absolute-diff.png")
unexpected_diff = OUTPUT_DIR.join("source-candidate-unexpected-diff.png")
FileUtils.cp(source_candidate_diff, unexpected_diff)
# 300dpiでの宣言済みAI repair領域だけをblackへ消し、領域外差分を厳密に数える。
run!(
  "magick", unexpected_diff.to_s,
  "-fill", "black",
  "-draw", "rectangle 700,1260 1280,1840",
  "-draw", "rectangle 2880,1760 3507,2040",
  unexpected_diff.to_s,
)
black = OUTPUT_DIR.join("black-reference.png")
run!(
  "magick", "-size", "3508x2481", "xc:black", black.to_s,
)
source_candidate_ae = absolute_error_pixels(source_png, candidate_png)
unexpected_ae = absolute_error_pixels(black, unexpected_diff)
embedded_clean_ae = absolute_error_pixels(candidate_png, clean_png)
crop_comparisons = crops.keys.to_h do |name|
  source_crop = OUTPUT_DIR.join("source-embedded-300dpi-#{name}-crop.png")
  candidate_crop =
    OUTPUT_DIR.join("candidate-embedded-300dpi-#{name}-crop.png")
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
  "status" =>
    unexpected_ae.zero? && embedded_clean_ae.zero? ? "pass" : "fail",
  "version" => VERSION,
  "renderResolutionDpi" => 300,
  "sourceEmbedded" => source_png.to_s,
  "candidateEmbedded" => candidate_png.to_s,
  "candidateClean" => clean_png.to_s,
  "sourceCandidate" => {
    "absoluteErrorPixels" => source_candidate_ae,
    "unexpectedAbsoluteErrorPixels" => unexpected_ae,
    "differenceBounds" => difference_bounds(source_png, candidate_png),
    "expectedDifferenceScope" =>
      "life and additional-selling-point exact composite-split regions only",
    "allowedRepairRegions300dpi" => [
      "rectangle 700,1260 1280,1840",
      "rectangle 2880,1760 3507,2040",
    ],
  },
  "embeddedClean" => {
    "absoluteErrorPixels" => embedded_clean_ae,
    "differenceBounds" => difference_bounds(candidate_png, clean_png),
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
