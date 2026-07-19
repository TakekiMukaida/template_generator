#!/usr/bin/env ruby
# frozen_string_literal: true

require "digest"
require "json"
require "open3"
require "pathname"

bundle = Pathname.new(ARGV.fetch(0)).expand_path
evidence = bundle.join("evidence")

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

puts "images=#{image_dimensions.length} evidenceFiles=#{file_index.length}"
