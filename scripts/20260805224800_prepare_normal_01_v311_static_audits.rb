# frozen_string_literal: true

require "digest"
require "fileutils"
require "json"
require "open3"
require "pathname"

ROOT = Pathname.new(__dir__).join("..").expand_path
VERSION = "2026.08.05.3"
SOURCE_DIR = ROOT.join("templates/normal-01", VERSION)
WORK_ROOT = ROOT.join("work/normal-01-v311-20260805")
BUNDLE_DIR = WORK_ROOT.join("vm-static-audits")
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
RUNNER = ROOT.join(
  "scripts/20260805013000_run_normal_01_v309_static_audits.jsx",
)

def write_json(path, payload)
  path.write("#{JSON.pretty_generate(payload)}\n")
end

def git_object(path)
  stdout, stderr, status = Open3.capture3(
    "git",
    "show",
    "#{AUDIT_COMMIT}:#{path}",
    chdir: ROOT.to_s,
  )
  raise "Cannot read audit source #{path}: #{stderr}" unless status.success?

  stdout
end

raise "Source candidate is missing: #{SOURCE_DIR}" unless SOURCE_DIR.directory?
raise "Static audit runner is missing: #{RUNNER}" unless RUNNER.file?
raise "Static audit bundle already exists: #{BUNDLE_DIR}" if BUNDLE_DIR.exist?

%w[input audits configs output].each do |directory|
  FileUtils.mkdir_p(BUNDLE_DIR.join(directory))
end
FileUtils.cp(SOURCE_DIR.join("base_templete.ai"), BUNDLE_DIR.join("input/base_templete.ai"))
FileUtils.cp(RUNNER, BUNDLE_DIR.join(RUNNER.basename))

audit_records = AUDITS.map do |audit|
  audit_source = git_object(audit.fetch("source"))
  audit_filename = File.basename(audit.fetch("source"))
  BUNDLE_DIR.join("audits", audit_filename).write(audit_source)

  config = JSON.parse(SOURCE_DIR.join(audit.fetch("config")).read)
  config["inputAi"] = "../input/base_templete.ai"
  config["outputJson"] = "../output/#{audit.fetch("output")}"
  config_filename = audit.fetch("config")
  write_json(BUNDLE_DIR.join("configs", config_filename), config)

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
    SOURCE_DIR.join("base_templete.ai"),
  ).hexdigest,
  "summaryOutput" => "output/static-audit-summary.json",
  "audits" => audit_records,
}
write_json(BUNDLE_DIR.join("static-audits.config.json"), runner_config)
write_json(
  WORK_ROOT.join("static-audit-prepare-report.json"),
  runner_config.merge("bundleDir" => BUNDLE_DIR.to_s),
)
puts JSON.generate(runner_config.merge("bundleDir" => BUNDLE_DIR.to_s))
