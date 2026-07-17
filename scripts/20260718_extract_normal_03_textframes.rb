#!/usr/bin/env ruby
# frozen_string_literal: true

require "json"
require "open3"
require "optparse"
require "pathname"

ROOT = Pathname.new(__dir__).parent.expand_path.freeze

def write_json(path, value)
  path.dirname.mkpath
  path.write(JSON.pretty_generate(value) + "\n")
end

def escape_apple_script(value)
  value.to_s.gsub("\\", "\\\\").gsub('"', '\\"')
end

options = {
  input_ai: Pathname.new("/Users/takekimukaida/Documents/Internship/AITech/auto-flyer/templete_generator/output/pdf/normal-03-v1-source-reference/job/output/final_output.ai"),
  output_dir: ROOT.join("output/residential_validation/normal-03-v1-2026.07.18.1-build-r6/qa/visual-reference-equivalent")
}
OptionParser.new do |parser|
  parser.on("--input-ai PATH") { |value| options[:input_ai] = Pathname.new(value).expand_path }
  parser.on("--output-dir PATH") { |value| options[:output_dir] = Pathname.new(value).expand_path }
end.parse!

input_ai = options.fetch(:input_ai).expand_path
output_dir = options.fetch(:output_dir).expand_path
abort "legacy AI not found: #{input_ai}" unless input_ai.file?
config_path = output_dir.join("legacy-textframes.config.json")
output_path = output_dir.join("legacy-textframes.json")
write_json(config_path, {"inputAi" => input_ai.to_s, "outputJson" => output_path.to_s})

jsx_path = ROOT.join("scripts/20260718_extract_normal_03_textframes.jsx")
apple_script = <<~APPLESCRIPT
  with timeout of 300 seconds
    tell application id "com.adobe.illustrator" to do javascript (POSIX file "#{escape_apple_script(jsx_path)}") with arguments {"#{escape_apple_script(config_path)}"}
  end timeout
APPLESCRIPT
stdout, stderr, status = Open3.capture3("osascript", "-e", apple_script)
abort "legacy TextFrame extraction failed:\n#{[stdout, stderr].reject(&:empty?).join("\n")}" unless status.success? && output_path.file?

puts JSON.pretty_generate({"output" => output_path.to_s, "frameCount" => JSON.parse(output_path.read).fetch("frameCount")})
