#!/usr/bin/env ruby
# frozen_string_literal: true

# STATIC_PASSしたnormal-04 source release unitへ、資産追加commitを固定する。
require "json"
require "open3"
require "pathname"
require_relative "lib/20260813010000_normal_04_v202608131_source_release"

ROOT = Pathname.new(__dir__).join("..").expand_path
CONFIG = Normal04V202608131SourceRelease.config.freeze
TARGET_DIRECTORY = ROOT.join(
  "templates",
  CONFIG.fetch("templateId"),
  CONFIG.fetch("version"),
)
STATIC_AUDIT_SUMMARY = ROOT.join(
  "work/normal-04-v202608131/static-audits/attempt-02/",
  "output/static-audit-summary.json",
)

stdout, stderr, status = Open3.capture3("git", "rev-parse", "HEAD", chdir: ROOT.to_s)
raise "cannot resolve source commit: #{stderr}" unless status.success?
source_commit = stdout.strip
target_status = Open3.capture3(
  "git",
  "status",
  "--short",
  "--",
  TARGET_DIRECTORY.to_s,
  chdir: ROOT.to_s,
).first.strip
raise "source release assets changed before pinning: #{target_status}" unless
  target_status.empty?

result = Normal04V202608131SourceRelease.pin_source_commit(
  target_directory: TARGET_DIRECTORY,
  source_commit:,
  static_audit_summary_path: STATIC_AUDIT_SUMMARY,
)
puts JSON.pretty_generate(result)
