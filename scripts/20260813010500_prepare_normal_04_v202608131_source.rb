#!/usr/bin/env ruby
# frozen_string_literal: true

# normal-04旧確定候補から現行runtime向けのimmutable source bundleを作成する。
require "open3"
require "pathname"
require_relative "lib/20260813010000_normal_04_v202608131_source_release"

ROOT = Pathname.new(__dir__).join("..").expand_path
SOURCE_ROOT = Pathname(
  ENV.fetch(
    "NORMAL04_AUTHORITATIVE_ROOT",
    "/Users/takekimukaida/.codex/worktrees/d439/normal04-generator-source",
  ),
).expand_path
CONFIG = Normal04V202608131SourceRelease.config.freeze
SOURCE_DIRECTORY = SOURCE_ROOT.join(
  "templates",
  CONFIG.fetch("templateId"),
  CONFIG.fetch("sourceVersion"),
)
TARGET_DIRECTORY = ROOT.join(
  "templates",
  CONFIG.fetch("templateId"),
  CONFIG.fetch("version"),
)

def git_output(root, *arguments)
  stdout, stderr, status = Open3.capture3("git", "-C", root.to_s, *arguments)
  raise "git command failed: #{stderr}" unless status.success?

  stdout.strip
end

source_commit = git_output(SOURCE_ROOT, "rev-parse", "HEAD")
raise "authoritative source commit mismatch: #{source_commit}" unless
  source_commit == Normal04V202608131SourceRelease::AUTHORITATIVE_SOURCE_COMMIT
raise "authoritative source worktree is dirty" unless
  git_output(SOURCE_ROOT, "status", "--short").empty?
source_commit_time = git_output(SOURCE_ROOT, "show", "-s", "--format=%cI", "HEAD")

result = Normal04V202608131SourceRelease.prepare_source_bundle(
  source_directory: SOURCE_DIRECTORY,
  target_directory: TARGET_DIRECTORY,
  source_commit:,
  source_commit_time:,
)
puts "normal-04 source stage=#{result.fetch("status")}"
puts "version=#{result.fetch("version")}"
puts "sourceAiSha256=#{result.fetch("sourceAiSha256")}"
puts "target=#{result.fetch("targetDirectory")}"
