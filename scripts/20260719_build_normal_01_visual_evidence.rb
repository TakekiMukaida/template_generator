# frozen_string_literal: true

require "digest"
require "fileutils"
require "json"
require "open3"
require "shellwords"

abort "usage: #{$PROGRAM_NAME} BEFORE_AI AFTER_AI OUTPUT_DIR" unless ARGV.length == 3

before_ai = File.expand_path(ARGV.fetch(0))
after_ai = File.expand_path(ARGV.fetch(1))
output_dir = File.expand_path(ARGV.fetch(2))
FileUtils.mkdir_p(output_dir)

def run_command(arguments)
  stdout, stderr, status = Open3.capture3(*arguments)
  {
    "command" => Shellwords.join(arguments),
    "exitStatus" => status.exitstatus,
    "stdout" => stdout,
    "stderr" => stderr,
  }
end

def write_command_logs(output_dir, name, result)
  File.binwrite(File.join(output_dir, "#{name}.stdout.log"), result.fetch("stdout"))
  File.binwrite(File.join(output_dir, "#{name}.stderr.log"), result.fetch("stderr"))
end

def dimensions(path)
  stdout, stderr, status = Open3.capture3("magick", "identify", "-format", "%wx%h", path)
  raise "identify failed for #{path}: #{stderr}" unless status.success?

  stdout
end

before_png = File.join(output_dir, "source-before-300dpi.png")
after_png = File.join(output_dir, "canonical-after-300dpi.png")
overlay_png = File.join(output_dir, "overlay-50.png")
diff_png = File.join(output_dir, "absolute-diff.png")
contact_sheet_png = File.join(output_dir, "contact-sheet.png")

commands = []
[
  ["source-before-raster", before_ai, before_png.delete_suffix(".png")],
  ["canonical-after-raster", after_ai, after_png.delete_suffix(".png")],
].each do |name, source, prefix|
  result = run_command(["pdftoppm", "-r", "300", "-png", "-singlefile", source, prefix])
  write_command_logs(output_dir, name, result)
  commands << result.merge("name" => name)
  raise "#{name} failed: #{result.fetch("stderr")}" unless result.fetch("exitStatus").zero?
end

overlay_result = run_command([
  "magick", before_png, after_png,
  "-alpha", "on", "-define", "compose:args=50,50", "-compose", "blend", "-composite",
  overlay_png,
])
commands << overlay_result.merge("name" => "overlay-50")
raise "overlay failed: #{overlay_result.fetch("stderr")}" unless overlay_result.fetch("exitStatus").zero?

diff_result = run_command([
  "magick", before_png, after_png,
  "-compose", "difference", "-composite", "-threshold", "0", diff_png,
])
commands << diff_result.merge("name" => "absolute-diff-image")
raise "absolute diff failed: #{diff_result.fetch("stderr")}" unless diff_result.fetch("exitStatus").zero?

contact_result = run_command([
  "magick", "montage", before_png, after_png, overlay_png, diff_png,
  "-tile", "2x2", "-geometry", "1754x1241+20+20", "-background", "white",
  contact_sheet_png,
])
commands << contact_result.merge("name" => "contact-sheet")
raise "contact sheet failed: #{contact_result.fetch("stderr")}" unless contact_result.fetch("exitStatus").zero?

ae_result = run_command(["magick", "compare", "-metric", "AE", before_png, after_png, "null:"])
write_command_logs(output_dir, "absolute-error", ae_result)
commands << ae_result.merge("name" => "absolute-error")

rmse_result = run_command(["magick", "compare", "-metric", "RMSE", before_png, after_png, "null:"])
write_command_logs(output_dir, "rmse", rmse_result)
commands << rmse_result.merge("name" => "rmse")

artifacts = [before_png, after_png, overlay_png, diff_png, contact_sheet_png].to_h do |path|
  [
    File.basename(path),
    {
      "dimensionsPx" => dimensions(path),
      "sha256" => Digest::SHA256.file(path).hexdigest,
    },
  ]
end

raster_warnings = commands.filter_map do |command|
  next unless command.fetch("name").end_with?("-raster")
  next if command.fetch("stderr").strip.empty?

  { "source" => command.fetch("name"), "text" => command.fetch("stderr").strip }
end

report = {
  "schemaVersion" => 1,
  "beforeAi" => {
    "path" => before_ai,
    "sha256" => Digest::SHA256.file(before_ai).hexdigest,
  },
  "afterAi" => {
    "path" => after_ai,
    "sha256" => Digest::SHA256.file(after_ai).hexdigest,
  },
  "artifacts" => artifacts,
  "absoluteError" => ae_result.fetch("stderr").strip,
  "rmse" => rmse_result.fetch("stderr").strip,
  "rasterWarnings" => raster_warnings,
  "commands" => commands,
  "status" => (
    ae_result.fetch("exitStatus").zero? && rmse_result.fetch("exitStatus").zero? && raster_warnings.empty? ?
      "pass" : "fail"
  ),
}

File.write(
  File.join(output_dir, "visual-comparison.json"),
  JSON.pretty_generate(report) + "\n",
)

puts JSON.generate(
  "status" => report.fetch("status"),
  "absoluteError" => report.fetch("absoluteError"),
  "rmse" => report.fetch("rmse"),
  "rasterWarnings" => raster_warnings.length,
  "artifacts" => artifacts.transform_values { |artifact| artifact.fetch("dimensionsPx") },
)
exit(report.fetch("status") == "pass" ? 0 : 1)
