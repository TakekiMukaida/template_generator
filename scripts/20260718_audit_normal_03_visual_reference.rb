#!/usr/bin/env ruby
# frozen_string_literal: true

# Read-only typography audit for a legacy reference AI and a generated visual
# reference job. This creates only a QA configuration/output next to the job;
# it never opens a document for saving and never edits worker-derived JSON.

require "json"
require "open3"
require "optparse"
require "pathname"

ROOT = Pathname.new(__dir__).parent.expand_path.freeze
CANONICAL_KEYS = %w[
  property_version property_type is_it_done completion_date price room_size room_type
  life_information_distance life_information_name walking_time station_name line railway
  detail point3 point2 point1 room_name
].freeze

def write_json(path, value)
  path.dirname.mkpath
  path.write(JSON.pretty_generate(value) + "\n")
end

def escape_apple_script(value)
  value.to_s.gsub("\\", "\\\\").gsub('"', '\\"')
end

options = {
  legacy_ai: Pathname.new("/Users/takekimukaida/Documents/Internship/AITech/auto-flyer/templete_generator/output/pdf/normal-03-v1-source-reference/job/output/final_output.ai"),
  generated_ai: nil,
  output_dir: nil
}
OptionParser.new do |parser|
  parser.on("--legacy-ai PATH") { |value| options[:legacy_ai] = Pathname.new(value).expand_path }
  parser.on("--generated-ai PATH") { |value| options[:generated_ai] = Pathname.new(value).expand_path }
  parser.on("--output-dir PATH") { |value| options[:output_dir] = Pathname.new(value).expand_path }
end.parse!

abort "--generated-ai is required" unless options[:generated_ai]
abort "--output-dir is required" unless options[:output_dir]
legacy_ai = options.fetch(:legacy_ai).expand_path
generated_ai = options.fetch(:generated_ai).expand_path
output_dir = options.fetch(:output_dir).expand_path
[legacy_ai, generated_ai].each { |path| abort "AI not found: #{path}" unless path.file? }

config_path = output_dir.join("legacy-generated-text-style-audit.config.json")
output_path = output_dir.join("legacy-generated-text-style-audit.json")
write_json(
  config_path,
  {
    "documents" => [
      {"label" => "legacy", "inputAi" => legacy_ai.to_s},
      {"label" => "generated", "inputAi" => generated_ai.to_s}
    ],
    "names" => CANONICAL_KEYS,
    "outputJson" => output_path.to_s
  }
)
jsx_path = ROOT.join("scripts/audit_text_character_styles.jsx")
apple_script = <<~APPLESCRIPT
  with timeout of 600 seconds
    tell application id "com.adobe.illustrator" to do javascript (POSIX file "#{escape_apple_script(jsx_path)}") with arguments {"#{escape_apple_script(config_path)}"}
  end timeout
APPLESCRIPT
stdout, stderr, status = Open3.capture3("osascript", "-e", apple_script)
abort "Illustrator typography audit failed:\n#{[stdout, stderr].reject(&:empty?).join("\n")}" unless status.success? && output_path.file?

puts JSON.pretty_generate({"config" => config_path.to_s, "audit" => output_path.to_s})
