#!/usr/bin/env ruby
# frozen_string_literal: true

require "fileutils"
require "digest"
require "json"
require "open3"
require "pathname"

bundle = Pathname.new(ARGV.fetch(0)).expand_path
evidence = bundle.join("evidence")
baseline_pdf = evidence.join("baseline-2026.07.19.2", "dev-final_output.pdf")
final_png = evidence.join("text-fixtures", "dev-294", "output", "final_output-300dpi.png")
output = evidence.join("comparison-dev-final")
unless baseline_pdf.file?
  repo = bundle.parent.parent.parent
  baseline_pdf = repo.join(
    "output", "normal-03-v1-2026.07.19.3", "raw-evidence", "full-artifacts",
    "baseline-2026.07.19.2", "dev-final_output.pdf",
  )
end

raise "baseline PDF missing: #{baseline_pdf}" unless baseline_pdf.file?
raise "final PNG missing: #{final_png}" unless final_png.file?
FileUtils.rm_rf(output) if output.directory?
FileUtils.mkdir_p(output)

commands = []
def run!(commands, label, *command, allow_stderr: false)
  stdout, stderr, status = Open3.capture3(*command)
  commands << {
    "label" => label,
    "command" => command,
    "stdout" => stdout,
    "stderr" => stderr,
    "exitStatus" => status.exitstatus,
  }
  raise "#{label} failed: #{stderr}" unless status.success?
  raise "#{label} wrote stderr: #{stderr}" if !allow_stderr && !stderr.empty?
end

baseline_png = output.join("dev-v2-300dpi.png")
run!(
  commands,
  "render baseline v2",
  "pdftoppm", "-png", "-r", "300", "-singlefile",
  baseline_pdf.to_s, baseline_png.sub_ext("").to_s,
  allow_stderr: true,
)
FileUtils.cp(final_png, output.join("dev-v3-300dpi.png"))
final_copy = output.join("dev-v3-300dpi.png")

dimensions = [baseline_png, final_copy].to_h do |path|
  stdout, stderr, status = Open3.capture3("identify", "-format", "%wx%h", path.to_s)
  raise "identify failed: #{path}: #{stderr}" unless status.success? && stderr.empty?
  [path.basename.to_s, stdout]
end
raise "full image dimensions differ: #{dimensions}" unless dimensions.values.uniq.length == 1

run!(
  commands,
  "full overlay",
  "magick", baseline_png.to_s, final_copy.to_s,
  "-alpha", "off", "-compose", "blend", "-define", "compose:args=50,50",
  "-composite", output.join("full-overlay-50.png").to_s,
)
run!(
  commands,
  "full absolute diff",
  "magick", baseline_png.to_s, final_copy.to_s,
  "-compose", "difference", "-composite", output.join("full-absolute-diff.png").to_s,
)

crops = {
  "route-station" => "1318x300+2150+500",
  "point2-point3" => "740x240+1500+1620",
  "room-size" => "470x230+2990+990",
  "detail" => "2070x270+120+1770",
  "equipment-area" => "800x390+2550+1210",
}

crops.each do |name, geometry|
  before = output.join("#{name}-v2-300dpi.png")
  after = output.join("#{name}-v3-300dpi.png")
  overlay = output.join("#{name}-overlay-50.png")
  difference = output.join("#{name}-absolute-diff.png")
  run!(commands, "#{name} v2 crop", "magick", baseline_png.to_s, "-crop", geometry, "+repage", before.to_s)
  run!(commands, "#{name} v3 crop", "magick", final_copy.to_s, "-crop", geometry, "+repage", after.to_s)
  run!(
    commands,
    "#{name} overlay",
    "magick", before.to_s, after.to_s,
    "-alpha", "off", "-compose", "blend", "-define", "compose:args=50,50",
    "-composite", overlay.to_s,
  )
  run!(
    commands,
    "#{name} absolute diff",
    "magick", before.to_s, after.to_s,
    "-compose", "difference", "-composite", difference.to_s,
  )
end

sheet_inputs = crops.keys.flat_map do |name|
  %w[v2-300dpi v3-300dpi overlay-50 absolute-diff].map { |suffix| output.join("#{name}-#{suffix}.png").to_s }
end
run!(
  commands,
  "contact sheet",
  "magick", "montage", *sheet_inputs,
  "-thumbnail", "440x180", "-tile", "4x5", "-geometry", "+10+20",
  output.join("contact-sheet.png").to_s,
)

source_comparison = evidence.join("comparison-source-final")
source_before = evidence.join("baseline-2026.07.19.2", "source-reference-300dpi.png")
source_after = evidence.join("final-2026.07.19.3", "source-template-300dpi.png")
source_geometry = "2250x1500+0+100"
source_region_before = source_comparison.join("photos-plan-property-v2-300dpi.png")
source_region_after = source_comparison.join("photos-plan-property-v3-300dpi.png")
source_region_overlay = source_comparison.join("photos-plan-property-overlay-50.png")
source_region_diff = source_comparison.join("photos-plan-property-absolute-diff.png")
run!(commands, "source unaffected v2 crop", "magick", source_before.to_s, "-crop", source_geometry, "+repage", source_region_before.to_s)
run!(commands, "source unaffected v3 crop", "magick", source_after.to_s, "-crop", source_geometry, "+repage", source_region_after.to_s)
run!(
  commands,
  "source unaffected overlay",
  "magick", source_region_before.to_s, source_region_after.to_s,
  "-alpha", "off", "-compose", "blend", "-define", "compose:args=50,50",
  "-composite", source_region_overlay.to_s,
)
run!(
  commands,
  "source unaffected absolute diff",
  "magick", source_region_before.to_s, source_region_after.to_s,
  "-compose", "difference", "-composite", source_region_diff.to_s,
)
run!(
  commands,
  "source unaffected contact sheet",
  "magick", "montage",
  source_region_before.to_s, source_region_after.to_s, source_region_overlay.to_s, source_region_diff.to_s,
  "-thumbnail", "800x520", "-tile", "2x2", "-geometry", "+10+20",
  source_comparison.join("unaffected-contact-sheet.png").to_s,
)

def image_mean(path)
  stdout, stderr, status = Open3.capture3("magick", path.to_s, "-format", "%[fx:mean]", "info:")
  raise "mean failed for #{path}: #{stderr}" unless status.success? && stderr.empty?
  Float(stdout)
end

fixed_before = source_comparison.join("fixed-ad-v2-300dpi.png")
fixed_after = source_comparison.join("fixed-ad-v3-300dpi.png")
fixed_diff = source_comparison.join("fixed-ad-absolute-diff.png")
run!(
  commands,
  "fixed raster absolute diff",
  "magick", fixed_before.to_s, fixed_after.to_s,
  "-compose", "difference", "-composite", fixed_diff.to_s,
)
source_sheet_inputs = %w[route-station point2-point3 room-size detail fixed-ad].flat_map do |name|
  %w[v2-300dpi v3-300dpi overlay-50 absolute-diff].map do |suffix|
    source_comparison.join("#{name}-#{suffix}.png").to_s
  end
end
run!(
  commands,
  "source comparison contact sheet",
  "magick", "montage", *source_sheet_inputs,
  "-thumbnail", "440x220", "-tile", "4x5", "-geometry", "+10+20",
  source_comparison.join("contact-sheet.png").to_s,
)
photos_plan_property_mean = image_mean(source_region_diff)
fixed_raster_mean = image_mean(fixed_diff)
equipment_mean = image_mean(output.join("equipment-area-absolute-diff.png"))
unaffected_report = {
  "schemaVersion" => 1,
  "photosPlanProperty" => {
    "cropGeometry" => source_geometry,
    "beforeSha256" => Digest::SHA256.file(source_region_before).hexdigest,
    "afterSha256" => Digest::SHA256.file(source_region_after).hexdigest,
    "absoluteDiffMean" => photos_plan_property_mean,
    "withinRasterTolerance" => photos_plan_property_mean <= 0.0001,
  },
  "bandAndFixedRaster" => {
    "beforeSha256" => Digest::SHA256.file(fixed_before).hexdigest,
    "afterSha256" => Digest::SHA256.file(fixed_after).hexdigest,
    "absoluteDiffMean" => fixed_raster_mean,
    "withinRasterTolerance" => fixed_raster_mean <= 0.0001,
  },
  "equipmentRuntimeArea" => {
    "absoluteDiffMean" => equipment_mean,
    "withinRasterTolerance" => equipment_mean <= 0.0001,
  },
}
source_comparison.join("unaffected-regions.json").write(JSON.pretty_generate(unaffected_report) + "\n")

image_dimensions = {}
Dir.glob(output.join("*.png").to_s).sort.each do |path|
  stdout, stderr, status = Open3.capture3("identify", "-format", "%wx%h", path)
  raise "identify failed: #{path}: #{stderr}" unless status.success? && stderr.empty?
  image_dimensions[File.basename(path)] = stdout
end

report = {
  "schemaVersion" => 1,
  "baseline" => baseline_pdf.to_s,
  "final" => final_png.to_s,
  "dimensionsPx" => dimensions,
  "cropGeometry" => crops,
  "imageDimensionsPx" => image_dimensions,
  "baselinePopplerWarnings" => commands.fetch(0).fetch("stderr").lines.map(&:strip).reject(&:empty?),
  "finalRasterStderr" => evidence.join("text-fixtures", "dev-294", "raster.stderr.log").read,
  "commands" => commands,
}
output.join("report.json").write(JSON.pretty_generate(report) + "\n")

puts output
