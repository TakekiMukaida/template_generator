#!/usr/bin/env ruby
# frozen_string_literal: true

# Executes the prepared Illustrator-only build step for normal-01 2026.07.18.1.
# This script is intentionally not invoked by the Gate 1/2 preparation workflow.

require "digest"
require "fileutils"
require "json"
require "open3"
require "optparse"
require "pathname"
require_relative "../lib/residential_flyer_local"

ROOT = Pathname.new(__dir__).parent.expand_path
VERSION = "2026.07.18.1"
BUNDLE_DIR = ROOT.join("templates/normal-01", VERSION)
WORK_DIR = ROOT.join("work/normal-01", VERSION)
PATCH_JSX = ROOT.join("scripts/20260718_patch_normal_01_18_key_contract.jsx")
EXPORT_JSX = ROOT.join("scripts/export_text_bounds.jsx")
PATCH_CONFIG = WORK_DIR.join("input/patch.config.json")
EXPORT_CONFIG = WORK_DIR.join("input/export_text_bounds.config.json")

options = {
  execute_illustrator: false,
  timeout: 900,
  residential_repo: ENV["RESIDENTIAL_FLYER_REPO"],
}

OptionParser.new do |parser|
  parser.banner = "Usage: ruby scripts/20260718_build_normal_01_release.rb --execute-illustrator --residential-repo DIR"
  parser.on("--execute-illustrator", "run the two prepared Illustrator JSX scripts") { options[:execute_illustrator] = true }
  parser.on("--timeout SECONDS", Integer, "Illustrator timeout per JSX invocation (default: 900)") { |value| options[:timeout] = value }
  parser.on("--residential-repo DIR", "pass through to the post-build static validator") { |value| options[:residential_repo] = value }
end.parse!

required = [
  PATCH_JSX,
  EXPORT_JSX,
  PATCH_CONFIG,
  EXPORT_CONFIG,
  WORK_DIR.join("input/source_base_templete.ai"),
]
missing = required.reject(&:file?)
abort("required normal-01 build inputs are missing:\n#{missing.map { |path| "- #{path}" }.join("\n")}") unless missing.empty?

unless options[:execute_illustrator]
  puts "ILLUSTRATOR_READY"
  puts "Run: ruby scripts/20260718_build_normal_01_release.rb --execute-illustrator --residential-repo #{options[:residential_repo] || '<residential-flyer-path>'} --timeout #{options[:timeout]}"
  puts "Expected duration: approximately 5-8 minutes (open/save AI, export thumbnail, export text bounds)."
  exit 0
end

def apple_script_with_path_argument(jsx_path, argument_path, timeout)
  escaped_jsx = ResidentialFlyerLocal.escape_apple_script_string(Pathname.new(jsx_path).expand_path)
  escaped_argument = ResidentialFlyerLocal.escape_apple_script_string(Pathname.new(argument_path).expand_path)
  <<~APPLESCRIPT
    with timeout of #{Integer(timeout)} seconds
      tell application id "com.adobe.illustrator" to do javascript (POSIX file "#{escaped_jsx}") with arguments {"#{escaped_argument}"}
    end timeout
  APPLESCRIPT
end

def run_jsx!(jsx_path, config_path, timeout)
  stdout, stderr, status = Open3.capture3(
    "osascript", "-e", apple_script_with_path_argument(jsx_path, config_path, timeout),
  )
  return stdout if status.success?

  details = [stdout, stderr].reject(&:empty?).join("\n")
  abort("Illustrator JSX failed for #{jsx_path}:#{details.empty? ? "" : "\n#{details}"}")
end

run_jsx!(PATCH_JSX, PATCH_CONFIG, options[:timeout])
run_jsx!(EXPORT_JSX, EXPORT_CONFIG, options[:timeout])

built_ai = WORK_DIR.join("output/build/base_templete.ai")
built_thumbnail = WORK_DIR.join("output/build/thumbnail.jpg")
built_bounds = WORK_DIR.join("output/build/base_text_bounds.json")
required_outputs = [built_ai, built_thumbnail, built_bounds]
missing_outputs = required_outputs.reject { |path| path.file? && path.size.positive? }
abort("Illustrator did not produce required build outputs:\n#{missing_outputs.map { |path| "- #{path}" }.join("\n")}") unless missing_outputs.empty?

FileUtils.cp(built_ai, BUNDLE_DIR.join("base_templete.ai"))
FileUtils.cp(built_thumbnail, BUNDLE_DIR.join("thumbnail.jpg"))

manifest_path = BUNDLE_DIR.join("manifest.json")
manifest = JSON.parse(manifest_path.read)
manifest["buildStatus"] = "illustrator_built_uncommitted"
manifest["notes"] = "Illustrator build complete; clean asset commit, Gate 3/4 evidence, and explicit user visual approval remain required."
manifest.fetch("files").keys.each do |filename|
  path = BUNDLE_DIR.join(filename)
  abort("manifest asset is missing after build: #{path}") unless path.file? && path.size.positive?
  manifest["files"][filename] = Digest::SHA256.file(path).hexdigest
end
manifest_path.write(JSON.pretty_generate(manifest) + "\n")

abort("--residential-repo is required for the post-build validation") unless options[:residential_repo]
exec(
  "ruby", ROOT.join("scripts/20260718_validate_normal_01_release.rb").to_s,
  "--residential-repo", Pathname.new(options[:residential_repo]).expand_path.to_s,
)
