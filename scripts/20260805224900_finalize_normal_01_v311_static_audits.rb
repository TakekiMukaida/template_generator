# frozen_string_literal: true

require "digest"
require "json"
require "pathname"

ROOT = Pathname.new(__dir__).join("..").expand_path
VERSION = "2026.08.05.3"
SOURCE_DIR = ROOT.join("templates/normal-01", VERSION)
EVIDENCE_DIR = ROOT.join(
  "work/normal-01-v311-20260805/evidence/static-audits",
)
STATIC_AUDIT_RUN_ID = "20260805132102-6b127a"

def read_json(path)
  JSON.parse(path.read)
end

def write_json(path, payload)
  path.write("#{JSON.pretty_generate(payload)}\n")
end

def sha256(path)
  Digest::SHA256.file(path).hexdigest
end

summary = read_json(EVIDENCE_DIR.join("static-audit-summary.json"))
raise "Static audit summary failed" unless summary["status"] == "pass"
raise "Static audit inherited documents" unless summary.fetch("beforeDocuments").empty?
raise "Static audit left documents open" unless summary.fetch("afterDocuments").empty?
audit_statuses = summary.fetch("audits").to_h do |audit|
  [audit.fetch("id"), audit.fetch("status")]
end
%w[strict equipment property-version].each do |audit_id|
  raise "Static audit failed: #{audit_id}" unless audit_statuses[audit_id] == "pass"
end

provenance_path = SOURCE_DIR.join("provenance.json")
provenance = read_json(provenance_path)
provenance["localValidation"]["strictIllustratorAudit"] = "pass"
provenance["localValidation"]["equipmentContractAudit"] = "pass"
provenance["localValidation"]["propertyVersionAudit"] = "pass"
provenance["evidence"]["staticAuditRunId"] = STATIC_AUDIT_RUN_ID
write_json(provenance_path, provenance)

manifest_path = SOURCE_DIR.join("manifest.json")
manifest = read_json(manifest_path)
manifest["validation"]["strictIllustratorAudit"] = "pass"
manifest["validation"]["equipmentContractAudit"] = "pass"
manifest["validation"]["propertyVersionAudit"] = "pass"
manifest["knownGateFailures"] = manifest.fetch("knownGateFailures").reject do |failure|
  failure.include?("strict source-bundle")
end
manifest.fetch("files").keys.each do |filename|
  manifest["files"][filename] = sha256(SOURCE_DIR.join(filename))
end
manifest.fetch("sidecarFiles").keys.each do |filename|
  manifest["sidecarFiles"][filename] = sha256(SOURCE_DIR.join(filename))
end
write_json(manifest_path, manifest)

puts JSON.pretty_generate(
  "status" => "pass",
  "version" => VERSION,
  "candidateAiSha256" => sha256(SOURCE_DIR.join("base_templete.ai")),
  "audits" => audit_statuses,
  "sourceCommitPending" => manifest["sourceCommitPending"],
  "staticAuditRunId" => STATIC_AUDIT_RUN_ID,
)
