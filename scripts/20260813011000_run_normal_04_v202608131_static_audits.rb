#!/usr/bin/env ruby
# frozen_string_literal: true

# normal-04候補を変更せず、現行strict構造監査をローカルIllustratorで実行する。
require "digest"
require "fileutils"
require "json"
require "open3"
require "pathname"
require_relative "lib/20260813010000_normal_04_v202608131_source_release"

ROOT = Pathname.new(__dir__).join("..").expand_path
CONFIG = Normal04V202608131SourceRelease.config.freeze
VERSION = CONFIG.fetch("version")
CANDIDATE_DIRECTORY = ROOT.join(
  "templates",
  CONFIG.fetch("templateId"),
  VERSION,
)
CANDIDATE_AI = CANDIDATE_DIRECTORY.join("base_templete.ai")
ATTEMPT = ENV.fetch("NORMAL04_AUDIT_ATTEMPT", "attempt-01")
BUNDLE_DIRECTORY = ROOT.join("work/normal-04-v202608131/static-audits", ATTEMPT)
AUDIT_COMMIT = "562d6b3ff10551362efcc55657f240df07001091"
RUNNER = ROOT.join("scripts/20260805013000_run_normal_01_v309_static_audits.jsx")
AUDITS = [
  {
    "id" => "strict",
    "source" => "scripts/20260722_audit_normal_03_strict.jsx",
    "config" => "strict-audit.config.json",
    "output" => "strict-audit.json",
  },
  {
    "id" => "equipment",
    "source" => "scripts/20260718_audit_normal_03_equipment_contract.jsx",
    "config" => "equipment-audit.config.json",
    "output" => "equipment-audit.json",
  },
  {
    "id" => "property-version",
    "source" => "scripts/20260722_audit_normal_03_source_02_property_version.jsx",
    "config" => "property-version-audit.config.json",
    "output" => "property-version-audit.json",
  },
].freeze

def write_json(path, payload)
  path.write("#{JSON.pretty_generate(payload)}\n")
end

def git_object(path)
  output, error, status = Open3.capture3(
    "git",
    "show",
    "#{AUDIT_COMMIT}:#{path}",
    chdir: ROOT.to_s,
  )
  raise "cannot read audit source #{path}: #{error}" unless status.success?

  output
end

def escape_apple_script_string(value)
  value.to_s.gsub("\\", "\\\\").gsub('"', '\\"')
end

def execute_illustrator!(jsx_path)
  escaped_jsx = escape_apple_script_string(jsx_path)
  apple_script = <<~APPLESCRIPT
    with timeout of 1200 seconds
      tell application id "com.adobe.illustrator" to do javascript (POSIX file "#{escaped_jsx}")
    end timeout
  APPLESCRIPT
  output, error, status = Open3.capture3("osascript", "-e", apple_script)
  raise "Illustrator audit failed:\n#{output}\n#{error}" unless status.success?

  output.strip
end

raise "candidate AI is missing: #{CANDIDATE_AI}" unless CANDIDATE_AI.file?
raise "audit runner is missing: #{RUNNER}" unless RUNNER.file?
raise "audit bundle already exists: #{BUNDLE_DIRECTORY}" if BUNDLE_DIRECTORY.exist?

candidate_ai_sha256 = Digest::SHA256.file(CANDIDATE_AI).hexdigest
%w[input audits configs output].each do |directory|
  FileUtils.mkdir_p(BUNDLE_DIRECTORY.join(directory))
end
FileUtils.cp(CANDIDATE_AI, BUNDLE_DIRECTORY.join("input/base_templete.ai"), preserve: true)
FileUtils.cp(RUNNER, BUNDLE_DIRECTORY.join(RUNNER.basename), preserve: true)

static_configs = Normal04V202608131SourceRelease.static_audit_configs
audit_records = AUDITS.map do |audit|
  source = git_object(audit.fetch("source"))
  script_filename = File.basename(audit.fetch("source"))
  BUNDLE_DIRECTORY.join("audits", script_filename).write(source)
  write_json(
    BUNDLE_DIRECTORY.join("configs", audit.fetch("config")),
    static_configs.fetch(audit.fetch("config")),
  )
  {
    "id" => audit.fetch("id"),
    "script" => "audits/#{script_filename}",
    "scriptSha256" => Digest::SHA256.hexdigest(source),
    "config" => "configs/#{audit.fetch("config")}",
    "output" => "output/#{audit.fetch("output")}",
  }
end

write_json(
  BUNDLE_DIRECTORY.join("static-audits.config.json"),
  {
    "version" => VERSION,
    "auditSourceCommit" => AUDIT_COMMIT,
    "candidateAi" => "input/base_templete.ai",
    "candidateAiSha256" => candidate_ai_sha256,
    "summaryOutput" => "output/static-audit-summary.json",
    "audits" => audit_records,
  },
)
illustrator_result = execute_illustrator!(BUNDLE_DIRECTORY.join(RUNNER.basename))

summary_path = BUNDLE_DIRECTORY.join("output/static-audit-summary.json")
raise "static audit summary is missing" unless summary_path.file?
summary = JSON.parse(summary_path.read)
raise "source candidate AI changed during audit" unless
  Digest::SHA256.file(CANDIDATE_AI).hexdigest == candidate_ai_sha256
summary["illustratorResult"] = illustrator_result
summary["evidenceDirectory"] = BUNDLE_DIRECTORY.join("output").to_s
puts JSON.pretty_generate(summary)
exit(summary.fetch("status") == "pass" ? 0 : 1)
