#!/usr/bin/env ruby
# frozen_string_literal: true

# normal-03視覚修正パッチをDEV VMで実行する自己完結bundleを準備する。

require "fileutils"
require "json"
require "pathname"
require_relative "../lib/normal_03_visual_fixes"

root = Pathname.new(__dir__).parent.expand_path
candidate_dir = Pathname.new(ARGV.fetch(0)).expand_path
bundle_dir = Pathname.new(ARGV.fetch(1)).expand_path
patch_jsx = root.join("scripts/20260720_patch_normal_03_visual_fixes.jsx")

abort("candidate is missing: #{candidate_dir}") unless candidate_dir.directory?
abort("VM bundle already exists: #{bundle_dir}") if bundle_dir.exist?
abort("patch JSX is missing: #{patch_jsx}") unless patch_jsx.file?

FileUtils.mkdir_p(bundle_dir.join("input"))
FileUtils.cp(candidate_dir.join("base_templete.ai"), bundle_dir.join("input/base_templete.ai"))
FileUtils.cp(patch_jsx, bundle_dir.join("patch.jsx"))

config = Normal03VisualFixes.illustrator_patch_config(
  input_ai: "input/base_templete.ai",
  output_ai: "output/base_templete.ai",
  report_json: "output/visual-fix-report.json",
)
bundle_dir.join("visual-fix.config.json").write(JSON.pretty_generate(config) + "\n")

puts "VM patch bundle prepared: #{bundle_dir}"
