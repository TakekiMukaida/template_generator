# frozen_string_literal: true

# 画像最適化の作業候補へ、既存のstrict構造監査をローカルIllustratorで実行する。

require "digest"
require "fileutils"
require "json"
require "open3"
require "pathname"

ROOT = Pathname.new(__dir__).join("..").expand_path
VERSION = "2026.08.06.1"
PREDECESSOR_VERSION = "2026.08.05.3"
ATTEMPT_ROOT = ROOT.join("work/normal-01-v312-20260806/attempt-03")
CANDIDATE_AI = ATTEMPT_ROOT.join("output/base_templete.ai")
PREDECESSOR_DIR = ROOT.join("templates/normal-01", PREDECESSOR_VERSION)
BUNDLE_DIR = ATTEMPT_ROOT.join("static-audits")
EVIDENCE_DIR = ATTEMPT_ROOT.join("evidence/static-audits")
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
    "git", "show", "#{AUDIT_COMMIT}:#{path}", chdir: ROOT.to_s,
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

  output
end

raise "candidate AI is missing: #{CANDIDATE_AI}" unless CANDIDATE_AI.file?
raise "predecessor bundle is missing: #{PREDECESSOR_DIR}" unless PREDECESSOR_DIR.directory?
raise "audit runner is missing: #{RUNNER}" unless RUNNER.file?
raise "audit bundle already exists: #{BUNDLE_DIR}" if BUNDLE_DIR.exist?

%w[input audits configs output].each do |directory|
  FileUtils.mkdir_p(BUNDLE_DIR.join(directory))
end
FileUtils.cp(CANDIDATE_AI, BUNDLE_DIR.join("input/base_templete.ai"), preserve: true)
FileUtils.cp(RUNNER, BUNDLE_DIR.join(RUNNER.basename), preserve: true)

audit_records = AUDITS.map do |audit|
  source = git_object(audit.fetch("source"))
  script_filename = File.basename(audit.fetch("source"))
  BUNDLE_DIR.join("audits", script_filename).write(source)
  config = JSON.parse(PREDECESSOR_DIR.join(audit.fetch("config")).read)
  config["inputAi"] = "../input/base_templete.ai"
  config["outputJson"] = "../output/#{audit.fetch("output")}"
  write_json(BUNDLE_DIR.join("configs", audit.fetch("config")), config)
  {
    "id" => audit.fetch("id"),
    "script" => "audits/#{script_filename}",
    "scriptSha256" => Digest::SHA256.hexdigest(source),
    "config" => "configs/#{audit.fetch("config")}",
    "output" => "output/#{audit.fetch("output")}",
  }
end

runner_config = {
  "version" => VERSION,
  "auditSourceCommit" => AUDIT_COMMIT,
  "candidateAi" => "input/base_templete.ai",
  "candidateAiSha256" => Digest::SHA256.file(CANDIDATE_AI).hexdigest,
  "summaryOutput" => "output/static-audit-summary.json",
  "audits" => audit_records,
}
write_json(BUNDLE_DIR.join("static-audits.config.json"), runner_config)
execute_illustrator!(BUNDLE_DIR.join(RUNNER.basename))

summary_path = BUNDLE_DIR.join("output/static-audit-summary.json")
raise "static audit summary is missing" unless summary_path.file?
summary = JSON.parse(summary_path.read)
raise "static audit failed: #{summary.inspect}" unless summary["status"] == "pass"
raise "audit inherited documents" unless summary.fetch("beforeDocuments").empty?
raise "audit left documents open" unless summary.fetch("afterDocuments").empty?
statuses = summary.fetch("audits").to_h { |audit| [audit.fetch("id"), audit.fetch("status")] }
%w[strict equipment property-version].each do |audit_id|
  raise "audit failed: #{audit_id}" unless statuses[audit_id] == "pass"
end

FileUtils.mkdir_p(EVIDENCE_DIR)
Dir.glob(BUNDLE_DIR.join("output/*.json")).each do |path|
  FileUtils.cp(path, EVIDENCE_DIR.join(File.basename(path)), preserve: true)
end
puts JSON.pretty_generate(
  "status" => "pass",
  "version" => VERSION,
  "candidateAiSha256" => Digest::SHA256.file(CANDIDATE_AI).hexdigest,
  "audits" => statuses,
  "evidenceDirectory" => EVIDENCE_DIR.to_s,
)
