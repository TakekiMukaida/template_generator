#!/usr/bin/env ruby
# frozen_string_literal: true

require "json"
require "pathname"

bundle_dir = Pathname.new(ARGV.fetch(0)).expand_path
builder_path = Pathname.new(ARGV.fetch(1)).expand_path
raise "missing TemplateAssetBuilder: #{builder_path}" unless builder_path.file?

require builder_path.to_s

evidence_dir = bundle_dir.join("evidence", "final-2026.07.19.3")
base_text_bounds_path = evidence_dir.join("base_text_bounds.json")
metadata_path = evidence_dir.join("base_templete_text_frame_metadata.json")
baseline_adjusted_path = bundle_dir.join(
  "evidence",
  "baseline-2026.07.19.2",
  "local-adjusted_text_bounds.json",
)

[base_text_bounds_path, metadata_path, baseline_adjusted_path].each do |path|
  raise "missing input: #{path}" unless path.file?
end

exported_text_bounds = JSON.parse(base_text_bounds_path.read)
exported_metadata = JSON.parse(metadata_path.read)
baseline_adjusted = JSON.parse(baseline_adjusted_path.read)

adjusted = TemplateAssetBuilder.merge_exported_text_bounds(
  exported_text_bounds:,
  existing_adjusted_text_bounds: baseline_adjusted,
)
inspection = TemplateAssetBuilder.build_static_inspection(
  exported_text_bounds:,
  exported_metadata:,
)

text_bounds = adjusted.fetch("textBounds")
raise "expected 17 text bounds, got #{text_bounds.length}" unless text_bounds.length == 17
source_mismatches = text_bounds.filter_map do |entry|
  source_name = entry.dig("sourceTextFrame", "name")
  entry.fetch("name") unless source_name == entry.fetch("name")
end
raise "source frame mismatch: #{source_mismatches.join(', ')}" unless source_mismatches.empty?

fit_override_names = text_bounds.filter_map do |entry|
  entry.fetch("name") if entry["fitBoundsOverride"].is_a?(Hash)
end.sort
expected_fit_override_names = %w[detail line point2 point3 railway room_size station_name].sort
unless fit_override_names == expected_fit_override_names
  raise "fit override mismatch: #{fit_override_names.inspect}"
end

adjusted_path = evidence_dir.join("adjusted_text_bounds.generated.json")
inspection_path = evidence_dir.join("inspection.generated.json")
adjusted_path.write(JSON.pretty_generate(adjusted) + "\n")
inspection_path.write(JSON.pretty_generate(inspection) + "\n")

puts "adjusted=#{adjusted_path}"
puts "inspection=#{inspection_path}"
puts "textBounds=#{text_bounds.length} sourceMismatches=0 fitOverrides=#{fit_override_names.length}"
