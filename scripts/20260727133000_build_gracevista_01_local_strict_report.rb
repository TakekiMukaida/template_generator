#!/usr/bin/env ruby
# frozen_string_literal: true

# gracevista-01の同一入力local runtimeと300dpi比較をrelease Gate形式で集約する。

require "fileutils"
require "json"
require "open3"

ROOT = File.expand_path("..", __dir__)
VERSION = "2026.07.22.3"
EVIDENCE_DIR = File.join(
  ROOT,
  "work",
  "gracevista-01-#{VERSION}-candidate",
  "evidence",
  "local-strict",
)
OUTPUT_DIR = File.join(
  ROOT,
  "output",
  "pdf",
  "gracevista-01-strict-profile-20260727",
)
STRICT_PROFILE = "strict-named-contract-v1"

def read_json(path)
  JSON.parse(File.read(path))
end

def run!(*command)
  output, error, status = Open3.capture3(*command)
  return [output, error] if status.success?

  abort("command failed: #{command.join(' ')}\n#{output}\n#{error}")
end

def absolute_error_pixels(before, after)
  _output, error, status = Open3.capture3(
    "magick",
    "compare",
    "-metric",
    "AE",
    before,
    after,
    "null:",
  )
  abort("image comparison failed: #{error}") unless [0, 1].include?(status.exitstatus)

  normalized = error[/\(([^)]+)\)/, 1] || error.strip.split.first
  Float(normalized).round
end

def visual_diff_bounds(before, after)
  output, _error = run!(
    "magick",
    before,
    after,
    "-compose",
    "difference",
    "-composite",
    "-threshold",
    "0",
    "-trim",
    "info:",
  )
  match = output.match(
    / PNG (\d+)x(\d+) \d+x\d+\+(\d+)\+(\d+)/,
  )
  abort("unexpected visual diff geometry: #{output.inspect}") unless match

  width, height, left, top = match.captures.map(&:to_i)
  {
    "left" => left,
    "top" => top,
    "right" => left + width,
    "bottom" => top + height,
    "width" => width,
    "height" => height,
  }
end

def comparable_items(adjusted)
  fields = %w[
    finalText
    fontSize
    lineCount
    fits
    position
    visibleBounds
    validation
    appliedRuns
    postScriptName
    horizontalScale
    verticalScale
    tracking
    justification
  ]
  adjusted.fetch("items").transform_values do |item|
    item.slice(*fields)
  end
end

def allowed_region_300dpi(visible_bounds)
  scale = 300.0 / 72.0
  artboard_left = -0.333
  {
    "left" => ((visible_bounds.fetch("left") - artboard_left) * scale).floor,
    "top" => (-visible_bounds.fetch("top") * scale).floor,
    "right" => ((visible_bounds.fetch("right") - artboard_left) * scale).ceil,
    "bottom" => (-visible_bounds.fetch("bottom") * scale).ceil,
  }
end

def region_contains?(outer, inner)
  outer.fetch("left") <= inner.fetch("left") &&
    outer.fetch("top") <= inner.fetch("top") &&
    outer.fetch("right") >= inner.fetch("right") &&
    outer.fetch("bottom") >= inner.fetch("bottom")
end

def log_lines(path)
  File.read(path).split(/\r\n?|\n/)
end

def significant_overflows(adjusted)
  adjusted.fetch("items").filter_map do |name, item|
    validation = item.fetch("validation", {})
    overflow = validation["overflow"]
    next unless overflow.is_a?(Hash)

    tolerance = validation["tolerancePt"].to_f
    tolerance = 0.001 unless tolerance.positive?
    values = overflow.select do |_dimension, value|
      value.to_f.abs > tolerance
    end
    next if values.empty?

    {
      "name" => name,
      "tolerancePt" => tolerance,
      "overflow" => values,
    }
  end
end

abort("missing local evidence: #{EVIDENCE_DIR}") unless
  File.directory?(EVIDENCE_DIR)
abort("local report already exists") if
  File.exist?(File.join(EVIDENCE_DIR, "report.json"))
abort("refusing to overwrite visual output: #{OUTPUT_DIR}") if
  File.exist?(OUTPUT_DIR)
FileUtils.mkdir_p(OUTPUT_DIR)

rendered = {}
%w[baseline candidate].each do |case_id|
  pdf = File.join(EVIDENCE_DIR, case_id, "output", "final_output.pdf")
  abort("missing PDF: #{pdf}") unless File.file?(pdf)

  prefix = File.join(EVIDENCE_DIR, case_id, "output", "final-output-300dpi")
  run!("pdftoppm", "-png", "-r", "300", "-singlefile", pdf, prefix)
  rendered[case_id] = "#{prefix}.png"
  FileUtils.cp(
    pdf,
    File.join(OUTPUT_DIR, "gracevista-01-#{case_id}.pdf"),
  )
  FileUtils.cp(
    rendered.fetch(case_id),
    File.join(OUTPUT_DIR, "gracevista-01-#{case_id}-300dpi.png"),
  )
end

absolute_error = absolute_error_pixels(
  rendered.fetch("baseline"),
  rendered.fetch("candidate"),
)
diff_bounds = visual_diff_bounds(
  rendered.fetch("baseline"),
  rendered.fetch("candidate"),
)
run!(
  "magick",
  rendered.fetch("baseline"),
  rendered.fetch("candidate"),
  "-compose",
  "blend",
  "-define",
  "compose:args=50",
  "-composite",
  File.join(OUTPUT_DIR, "gracevista-01-overlay-50.png"),
)
run!(
  "magick",
  rendered.fetch("baseline"),
  rendered.fetch("candidate"),
  "-compose",
  "difference",
  "-composite",
  File.join(OUTPUT_DIR, "gracevista-01-absolute-diff.png"),
)
run!(
  "magick",
  rendered.fetch("baseline"),
  rendered.fetch("candidate"),
  "+append",
  "-resize",
  "50%",
  File.join(OUTPUT_DIR, "gracevista-01-baseline-candidate.png"),
)

baseline_log = log_lines(
  File.join(
    EVIDENCE_DIR,
    "baseline",
    "output",
    "inject_content_to_final_output.log",
  ),
)
candidate_log = log_lines(
  File.join(
    EVIDENCE_DIR,
    "candidate",
    "output",
    "inject_content_to_final_output.log",
  ),
)
all_lines = baseline_log + candidate_log
warnings = all_lines.grep(/\[WARN\]/)
errors = all_lines.grep(/\[ERROR\]/)
fallbacks = all_lines.grep(/\[FALLBACK\]/i)
baseline_adjusted = read_json(
  File.join(
    EVIDENCE_DIR,
    "baseline",
    "output",
    "adjusted_text_bounds.json",
  ),
)
candidate_adjusted = read_json(
  File.join(
    EVIDENCE_DIR,
    "candidate",
    "output",
    "adjusted_text_bounds.json",
  ),
)
baseline_items = comparable_items(baseline_adjusted)
candidate_items = comparable_items(candidate_adjusted)
changed_items = baseline_items.keys.select do |name|
  baseline_items.fetch(name) != candidate_items.fetch(name)
end
changed_fields = changed_items.to_h do |name|
  fields = (
    baseline_items.fetch(name).keys |
    candidate_items.fetch(name).keys
  ).select do |field|
    baseline_items.fetch(name)[field] != candidate_items.fetch(name)[field]
  end
  [name, fields.sort]
end
detail_visible_bounds = candidate_adjusted
  .fetch("items")
  .fetch("detail")
  .fetch("visibleBounds")
allowed_visual_region = allowed_region_300dpi(detail_visible_bounds)
visual_diff_within_allowed_region = region_contains?(
  allowed_visual_region,
  diff_bounds,
)
overflows = significant_overflows(candidate_adjusted)
runtime_profile_line = candidate_log.find do |line|
  line.start_with?("templateRuntimeProfile:")
end
runtime_profile = runtime_profile_line&.split(":", 2)&.last&.strip
fits_failures = candidate_adjusted.fetch("items").filter_map do |name, item|
  name if item["fits"] != true
end
guards = %w[baseline candidate].map do |case_id|
  read_json(
    File.join(
      EVIDENCE_DIR,
      case_id,
      "output",
      "guarded-run-report.json",
    ),
  )
end
guard_pass = guards.all? do |guard|
  guard["status"] == "pass" &&
    guard.fetch("jobs").all? do |job|
      job["status"] == "pass" &&
        job["openDocumentsBefore"] == 0 &&
        job["openDocumentsAfter"] == 0 &&
        job["sourceSha256Before"] == job["sourceSha256After"]
    end
end
status = (
  runtime_profile == STRICT_PROFILE &&
  fits_failures.empty? &&
  warnings.empty? &&
  errors.empty? &&
  fallbacks.empty? &&
  overflows.empty? &&
  changed_items == ["detail"] &&
  changed_fields.fetch("detail") == %w[lineCount validation] &&
  visual_diff_within_allowed_region &&
  guard_pass
) ? "pass" : "fail"
payload = {
  "status" => status,
  "version" => VERSION,
  "runtimeProfile" => runtime_profile,
  "fitsFailures" => fits_failures,
  "warnings" => warnings,
  "errors" => errors,
  "fallbacks" => fallbacks,
  "overflows" => overflows,
  "renderResolutionDpi" => 300,
  "absoluteErrorPixels" => absolute_error,
  "changedItems" => changed_items,
  "changedFields" => changed_fields,
  "visualDiffBounds300Dpi" => diff_bounds,
  "allowedVisualRegion300Dpi" => allowed_visual_region,
  "visualDiffWithinAllowedRegion" => visual_diff_within_allowed_region,
  "guardPass" => guard_pass,
  "visualOutput" => OUTPUT_DIR,
}
File.write(
  File.join(EVIDENCE_DIR, "report.json"),
  "#{JSON.pretty_generate(payload)}\n",
)
puts "gracevista-01 local strict report status=#{status}"
puts "runtime profile=#{runtime_profile}"
puts "300dpi absolute error pixels=#{absolute_error}"
