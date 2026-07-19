#!/usr/bin/env ruby
# frozen_string_literal: true

require "digest"
require "fileutils"
require "json"
require "open3"
require "pathname"

bundle = Pathname.new(ARGV.fetch(0)).expand_path
repo = bundle.parent.parent.parent
evidence = bundle.join("evidence")
raw = if ARGV[1]
  Pathname.new(ARGV[1]).expand_path
else
  repo.join("output", "normal-03-v1-2026.07.19.3", "raw-evidence")
end
FileUtils.mkdir_p(raw)

moved = []
def move_preserving(source, destination, moved, evidence)
  return unless source.exist?

  FileUtils.mkdir_p(destination.parent)
  FileUtils.mv(source, destination)
  moved << source.relative_path_from(evidence).to_s
end

attempt_directories = [
  evidence.join("equipment-fixtures-attempt-interrupted"),
  evidence.join("property-version-attempt-1"),
  evidence.join("text-fixtures", "dev-294-attempt-1"),
  evidence.join("text-fixtures", "source-265-attempt-1"),
  evidence.join("text-fixtures", "source-265-attempt-2"),
  evidence.join("text-fixtures", "source-265-attempt-3"),
  evidence.join("local-e2e-source-reference"),
  evidence.join("comparison"),
]
attempt_directories.each do |source|
  relative = source.relative_path_from(evidence)
  move_preserving(source, raw.join("attempts", relative), moved, evidence)
end

Dir.glob(evidence.join("commands", "*attempt*").to_s).sort.each do |path|
  source = Pathname.new(path)
  move_preserving(source, raw.join("attempts", source.relative_path_from(evidence)), moved, evidence)
end

Dir.glob(evidence.join("**", "*.{ai,pdf}").to_s).sort.each do |path|
  source = Pathname.new(path)
  relative = source.relative_path_from(evidence)
  move_preserving(source, raw.join("full-artifacts", relative), moved, evidence)
end

offload_patterns = [
  evidence.join("text-fixtures", "**", "inject_content_to_final_output.jsx"),
  evidence.join("equipment-fixtures-final", "**", "inject_content_to_final_output.jsx"),
  evidence.join("property-version-final", "**", "inject_content_to_final_output.jsx"),
  evidence.join("equipment-fixtures-final", "*", "output", "final_output-300dpi.png"),
  evidence.join("property-version-final", "*", "output", "final_output-300dpi.png"),
  evidence.join("property-version-final", "source-reference", "source-reference-300dpi.png"),
  evidence.join("final-2026.07.19.3", "base_templete_text_frame_metadata.json"),
]
offload_patterns.flat_map { |pattern| Dir.glob(pattern.to_s) }.uniq.sort.each do |path|
  source = Pathname.new(path)
  relative = source.relative_path_from(evidence)
  move_preserving(source, raw.join("curated-offload", relative), moved, evidence)
end

raw_files = {}
Dir.glob(raw.join("**", "*").to_s).sort.each do |path|
  next unless File.file?(path)
  next if Pathname.new(path) == raw.join("index.json")

  relative = Pathname.new(path).relative_path_from(raw).to_s
  raw_files[relative] = {
    "bytes" => File.size(path),
    "sha256" => Digest::SHA256.file(path).hexdigest,
  }
end
raw_index = {
  "schemaVersion" => 1,
  "rawRoot" => raw.to_s,
  "files" => raw_files,
}
raw_index_path = raw.join("index.json")
raw_index_path.write(JSON.pretty_generate(raw_index) + "\n")

location = {
  "schemaVersion" => 1,
  "rawEvidenceRoot" => raw.to_s,
  "rawIndex" => raw_index_path.to_s,
  "rawIndexSha256" => Digest::SHA256.file(raw_index_path).hexdigest,
  "rawFileCount" => raw_files.length,
  "movedFromBundle" => moved,
  "recovery" => "Copy a raw artifact back to the same evidence-relative path recorded under full-artifacts.",
}
evidence.join("raw-evidence-location.json").write(JSON.pretty_generate(location) + "\n")

image_dimensions = {}
Dir.glob(evidence.join("**", "*.{png,jpg,jpeg}").to_s).sort.each do |path|
  stdout, stderr, status = Open3.capture3("identify", "-format", "%wx%h", path)
  raise "identify failed for #{path}: #{stderr}" unless status.success? && stderr.empty?
  relative = Pathname.new(path).relative_path_from(bundle).to_s
  image_dimensions[relative] = {
    "dimensionsPx" => stdout,
    "sha256" => Digest::SHA256.file(path).hexdigest,
  }
end
bundle.join("evidence", "final-2026.07.19.3", "image-dimensions.json").write(
  JSON.pretty_generate(image_dimensions) + "\n",
)

file_index = {}
Dir.glob(evidence.join("**", "*").to_s).sort.each do |path|
  next unless File.file?(path)

  relative = Pathname.new(path).relative_path_from(bundle).to_s
  next if relative == "evidence/index.json"
  file_index[relative] = {
    "bytes" => File.size(path),
    "sha256" => Digest::SHA256.file(path).hexdigest,
  }
end
evidence.join("index.json").write(
  JSON.pretty_generate(
    "schemaVersion" => 1,
    "bundle" => bundle.to_s,
    "files" => file_index,
  ) + "\n",
)

puts "raw=#{raw} files=#{raw_files.length}"
puts "curatedImages=#{image_dimensions.length} curatedEvidenceFiles=#{file_index.length}"
