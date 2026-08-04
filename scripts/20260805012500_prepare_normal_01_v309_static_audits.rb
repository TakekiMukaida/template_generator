# frozen_string_literal: true

require "digest"
require "fileutils"
require "json"
require "open3"

ROOT = File.expand_path("..", __dir__)
VERSION = "2026.08.05.1"
SOURCE_DIR = File.join(ROOT, "templates", "normal-01", VERSION)
WORK_ROOT = File.join(ROOT, "work", "normal-01-v309-20260805")
BUNDLE_DIR = File.join(WORK_ROOT, "vm-static-audits")
AUDIT_COMMIT = "562d6b3ff10551362efcc55657f240df07001091"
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
RUNNER = File.join(
  ROOT,
  "scripts",
  "20260805013000_run_normal_01_v309_static_audits.jsx",
)

def write_json(path, payload)
  File.write(path, JSON.pretty_generate(payload) + "\n")
end

def git_object(path)
  stdout, stderr, status = Open3.capture3(
    "git",
    "show",
    "#{AUDIT_COMMIT}:#{path}",
    chdir: ROOT,
  )
  raise "Cannot read audit source #{path}: #{stderr}" unless status.success?

  stdout
end

raise "Source candidate is missing: #{SOURCE_DIR}" unless Dir.exist?(SOURCE_DIR)
raise "Static audit runner is missing: #{RUNNER}" unless File.file?(RUNNER)
raise "Static audit bundle already exists: #{BUNDLE_DIR}" if Dir.exist?(BUNDLE_DIR)

%w[input audits configs output].each do |directory|
  FileUtils.mkdir_p(File.join(BUNDLE_DIR, directory))
end
FileUtils.cp(
  File.join(SOURCE_DIR, "base_templete.ai"),
  File.join(BUNDLE_DIR, "input", "base_templete.ai"),
)
FileUtils.cp(RUNNER, File.join(BUNDLE_DIR, File.basename(RUNNER)))

audit_records = AUDITS.map do |audit|
  audit_source = git_object(audit.fetch("source"))
  audit_filename = File.basename(audit.fetch("source"))
  File.write(File.join(BUNDLE_DIR, "audits", audit_filename), audit_source)

  config = JSON.parse(File.read(File.join(SOURCE_DIR, audit.fetch("config"))))
  config["inputAi"] = "../input/base_templete.ai"
  config["outputJson"] = "../output/#{audit.fetch("output")}"
  config_filename = audit.fetch("config")
  write_json(File.join(BUNDLE_DIR, "configs", config_filename), config)

  {
    "id" => audit.fetch("id"),
    "script" => "audits/#{audit_filename}",
    "scriptSha256" => Digest::SHA256.hexdigest(audit_source),
    "config" => "configs/#{config_filename}",
    "output" => "output/#{audit.fetch("output")}",
  }
end

runner_config = {
  "version" => VERSION,
  "auditSourceCommit" => AUDIT_COMMIT,
  "candidateAi" => "input/base_templete.ai",
  "candidateAiSha256" => Digest::SHA256.file(
    File.join(SOURCE_DIR, "base_templete.ai"),
  ).hexdigest,
  "summaryOutput" => "output/static-audit-summary.json",
  "audits" => audit_records,
}
write_json(File.join(BUNDLE_DIR, "static-audits.config.json"), runner_config)
write_json(
  File.join(WORK_ROOT, "static-audit-prepare-report.json"),
  runner_config.merge("bundleDir" => BUNDLE_DIR),
)
puts JSON.generate(runner_config.merge("bundleDir" => BUNDLE_DIR))
