#!/usr/bin/env ruby
# frozen_string_literal: true

require "digest"
require "fileutils"
require "json"
require "open3"
require "optparse"
require "pathname"

ROOT = Pathname.new(__dir__).parent.expand_path.freeze
SOURCE_AI = Pathname.new("/Users/takekimukaida/Documents/Internship/AITech/auto-flyer/templete_generator/テンプレート/通常/【通常】作成イメージ③.ai").freeze
SOURCE_SHA256 = "b991ebabafd7789020f4a5db5b96806db26a51832f14dbb93268b9f3b01d0b12"

def sha256(path)
  Digest::SHA256.file(path).hexdigest
end

def write_json(path, value)
  path.dirname.mkpath
  path.write(JSON.pretty_generate(value) + "\n")
end

def escape_apple_script(value)
  value.to_s.gsub("\\", "\\\\").gsub('"', '\\"')
end

options = {
  build_dir: ROOT.join("output/residential_validation/normal-03-v1-2026.07.18.1-true-source-r1"),
  input_ai: SOURCE_AI,
  expected_sha256: SOURCE_SHA256,
  source_label: "true-source"
}
OptionParser.new do |parser|
  parser.on("--build-dir PATH") { |value| options[:build_dir] = Pathname.new(value).expand_path }
  parser.on("--input-ai PATH") { |value| options[:input_ai] = Pathname.new(value).expand_path }
  parser.on("--expected-sha256 SHA256") { |value| options[:expected_sha256] = value }
  parser.on("--source-label LABEL") { |value| options[:source_label] = value }
end.parse!

build_dir = options.fetch(:build_dir).expand_path
abort "refusing to overwrite isolated true-source build: #{build_dir}" if build_dir.exist?
input_ai = options.fetch(:input_ai).expand_path
expected_sha256 = options.fetch(:expected_sha256)
abort "source missing: #{input_ai}" unless input_ai.file?
abort "source SHA-256 mismatch" unless sha256(input_ai) == expected_sha256

input_dir = build_dir.join("input")
qa_dir = build_dir.join("qa/true-source")
input_dir.mkpath
qa_dir.mkpath
staged_ai = input_dir.join("true-source-readonly.ai")
FileUtils.cp(input_ai, staged_ai, preserve: true)
abort "staged source SHA-256 mismatch" unless sha256(staged_ai) == expected_sha256

config_path = qa_dir.join("illustrator-export.config.json")
audit_path = qa_dir.join("true-source-ai-audit.json")
pdf_path = qa_dir.join("true-source.pdf")
raw_png_path = qa_dir.join("true-source-144dpi-raw.png")
srgb_png_path = qa_dir.join("true-source-144dpi-srgb.png")
write_json(
  config_path,
  {
    "inputAi" => staged_ai.to_s,
    "outputPdf" => pdf_path.to_s,
    "outputPngRaw" => raw_png_path.to_s,
    "outputAudit" => audit_path.to_s
  }
)
jsx_path = ROOT.join("scripts/20260718_export_normal_03_true_source.jsx")
apple_script = <<~APPLESCRIPT
  with timeout of 600 seconds
    tell application id "com.adobe.illustrator" to do javascript (POSIX file "#{escape_apple_script(jsx_path)}") with arguments {"#{escape_apple_script(config_path)}"}
  end timeout
APPLESCRIPT
stdout, stderr, status = Open3.capture3("osascript", "-e", apple_script)
abort "true-source Illustrator export failed:\n#{[stdout, stderr].reject(&:empty?).join("\n")}" unless status.success?
abort "true-source PDF export missing" unless pdf_path.file? && pdf_path.size.positive?
abort "true-source PNG export missing" unless raw_png_path.file? && raw_png_path.size.positive?
Open3.capture3("magick", raw_png_path.to_s, "-colorspace", "sRGB", srgb_png_path.to_s).then do |_o, e, command_status|
  abort "sRGB normalization failed: #{e}" unless command_status.success?
end
abort "sRGB PNG missing" unless srgb_png_path.file? && srgb_png_path.size.positive?

report_path = qa_dir.join("true-source-export-validation.json")
write_json(
  report_path,
  {
    "schemaVersion" => 1,
    "templateId" => "normal-03-v1",
    "status" => "pass",
    "source" => {"label" => options.fetch(:source_label), "path" => input_ai.to_s, "sha256" => expected_sha256, "writePolicy" => "never opened for saving; byte-verified isolated copy was the Illustrator input"},
    "stagedReadOnlyCopy" => {"path" => staged_ai.to_s, "sha256" => sha256(staged_ai)},
    "exports" => {
      "pdf" => {"path" => pdf_path.to_s, "sha256" => sha256(pdf_path)},
      "png144DpiSrgb" => {"path" => srgb_png_path.to_s, "sha256" => sha256(srgb_png_path)},
      "rawPng" => {"path" => raw_png_path.to_s, "sha256" => sha256(raw_png_path)}
    },
    "illustratorAudit" => audit_path.to_s,
    "generatedJsonDirectEdit" => false
  }
)
puts JSON.pretty_generate({"status" => "pass", "report" => report_path.to_s, "pdf" => pdf_path.to_s, "png" => srgb_png_path.to_s})
