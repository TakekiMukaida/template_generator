#!/usr/bin/env ruby
# frozen_string_literal: true

require "digest"
require "fileutils"
require "json"
require "open3"
require "pathname"
require "rexml/document"
require "tmpdir"

bundle_dir = Pathname.new(ARGV.fetch(0)).expand_path
evidence_dir = bundle_dir.join("evidence")
final_dir = evidence_dir.join("final-2026.07.19.3")

def bounds_summary(item)
  validation = item.fetch("validation", {})
  requested = item.dig("appliedStyle", "requested") || {}
  {
    "finalText" => item["finalText"],
    "characterCount" => item["finalText"].to_s.length,
    "requestedFontSize" => requested["baseFontSize"],
    "baseFontSize" => item["baseFontSize"],
    "finalFontSize" => item["fontSize"],
    "leading" => requested["leading"],
    "lineCount" => item["lineCount"],
    "visibleBounds" => item["visibleBounds"],
    "fits" => item["fits"],
    "overflow" => validation["overflow"],
    "validationMode" => validation["mode"],
  }
end

def rendered_detail_report(pdf_path, expected_text)
  return nil unless pdf_path.file?

  Dir.mktmpdir("normal03-detail-bbox") do |directory|
    bbox_path = Pathname.new(directory).join("bbox.xhtml")
    stdout, stderr, status = Open3.capture3(
      "pdftotext", "-bbox-layout", pdf_path.to_s, bbox_path.to_s,
    )
    raise "pdftotext bbox failed: #{stderr}" unless status.success? && stderr.empty?

    document = REXML::Document.new(bbox_path.read)
    detail_lines = []
    REXML::XPath.each(document, "//*[local-name()='line']") do |line|
      x_min = line.attributes["xMin"].to_f
      y_min = line.attributes["yMin"].to_f
      next unless x_min.between?(30, 520) && y_min.between?(430, 486)

      words = []
      REXML::XPath.each(line, ".//*[local-name()='word']") { |word| words << word.text.to_s }
      detail_lines << words.join
    end
    rendered = detail_lines.join
    normalized_expected = expected_text.to_s.gsub(/\s+/, "")
    normalized_rendered = rendered.gsub(/\s+/, "")
    {
      "actualWrappedLineCount" => detail_lines.length,
      "renderedText" => rendered,
      "expectedText" => expected_text,
      "fullTextRendered" => normalized_rendered.include?(normalized_expected),
      "pdftotextStdout" => stdout,
      "pdftotextStderr" => stderr,
    }
  end
end

baseline_path = evidence_dir.join("baseline-2026.07.19.2", "dev-adjusted_text_bounds.json")
baseline = JSON.parse(baseline_path.read)
fields = %w[room_size railway line station_name point2 point3 detail]
comparison = {
  "schemaVersion" => 1,
  "baseline" => {
    "source" => baseline_path.to_s,
    "fields" => fields.to_h { |name| [name, bounds_summary(baseline.dig("items", name) || {})] },
  },
  "fixtures" => {},
}

fixture_specs = {
  "short-detail" => "short-detail-canonical.json",
  "source-265" => "source-265-canonical.json",
  "dev-294" => "dev-294-canonical.json",
  "long-detail" => "long-detail-canonical.json",
}
fixture_specs.each do |key, canonical_filename|
  run_dir = evidence_dir.join("text-fixtures", key)
  adjusted_path = run_dir.join("output", "adjusted_text_bounds.json")
  next unless adjusted_path.file?

  adjusted = JSON.parse(adjusted_path.read)
  canonical_path = evidence_dir.join("fixtures", canonical_filename)
  canonical = JSON.parse(canonical_path.read)
  expected_detail = canonical.dig("displayTextMap", "detail")
  comparison["fixtures"][key] = {
    "canonical" => canonical_path.to_s,
    "adjusted" => adjusted_path.to_s,
    "fields" => fields.to_h { |name| [name, bounds_summary(adjusted.dig("items", name) || {})] },
    "detailRender" => rendered_detail_report(run_dir.join("output", "final_output.pdf"), expected_detail),
  }
end

comparison_path = final_dir.join("field-comparison.json")
comparison_path.write(JSON.pretty_generate(comparison) + "\n")

image_dimensions = {}
Dir.glob(evidence_dir.join("**", "*.{png,jpg,jpeg}").to_s).sort.each do |path|
  stdout, stderr, status = Open3.capture3("identify", "-format", "%wx%h", path)
  raise "identify failed for #{path}: #{stderr}" unless status.success? && stderr.empty?
  relative = Pathname.new(path).relative_path_from(bundle_dir).to_s
  image_dimensions[relative] = {
    "dimensionsPx" => stdout,
    "sha256" => Digest::SHA256.file(path).hexdigest,
  }
end
final_dir.join("image-dimensions.json").write(JSON.pretty_generate(image_dimensions) + "\n")

file_index = {}
Dir.glob(evidence_dir.join("**", "*").to_s).sort.each do |path|
  next unless File.file?(path)

  relative = Pathname.new(path).relative_path_from(bundle_dir).to_s
  next if relative == "evidence/index.json"
  file_index[relative] = {
    "bytes" => File.size(path),
    "sha256" => Digest::SHA256.file(path).hexdigest,
  }
end
index = {
  "schemaVersion" => 1,
  "bundle" => bundle_dir.to_s,
  "files" => file_index,
}
evidence_dir.join("index.json").write(JSON.pretty_generate(index) + "\n")

puts "comparison=#{comparison_path}"
puts "images=#{image_dimensions.length} evidenceFiles=#{file_index.length}"
