#!/usr/bin/env ruby
# frozen_string_literal: true

# Gate 1と実物件5件の合格証跡を、同一source bundleへ記録する。

require "digest"
require "json"
require "pathname"

ROOT = Pathname(__dir__).parent
VERSION = ENV.fetch("GRACEVISTA_VERSION", "2026.08.12.14")
SOURCE = ROOT.join("templates/gracevista-3", VERSION)
EVIDENCE = ROOT.join("work/gracevista-3-#{VERSION}-candidate/evidence")

def read_json(path)
  JSON.parse(path.read)
end

def write_json(path, payload)
  path.write("#{JSON.pretty_generate(payload)}\n")
end

def sha256(path)
  Digest::SHA256.file(path).hexdigest
end

manifest_path = SOURCE.join("manifest.json")
provenance_path = SOURCE.join("provenance.json")
gate1 = read_json(EVIDENCE.join("gate1/gate1-illustrator-summary.json"))
local_five = read_json(EVIDENCE.join("local-five/baseline-report.json"))
manifest = read_json(manifest_path)
provenance = read_json(provenance_path)

abort("Gate 1 did not pass") unless gate1.fetch("status") == "pass"
abort("local five did not pass") unless local_five.fetch("status") == "pass"
abort("local five did not cover exactly five properties") unless
  local_five.fetch("caseCount") == 5 && local_five.fetch("passedCount") == 5
abort("replacement asset gate did not run") unless
  local_five.fetch("replacementAssetsEnabled", false)
abort("local five contains diagnostics") unless local_five.fetch("records").all? do |record|
  record.fetch("diagnostics").empty? && record.fetch("failedItems").empty?
end
abort("Gate 1 source SHA mismatch") unless
  gate1.fetch("sourceAiSha256After") == manifest.dig("files", "base_templete.ai")
abort("local five source SHA mismatch") unless
  local_five.fetch("sourceAiSha256") == manifest.dig("files", "base_templete.ai")

provenance["releaseState"] = "LOCAL_GATE_PASS_DEV_PENDING"
provenance["localValidation"] = provenance.fetch("localValidation").merge(
  "status" => "pass",
  "gate1" => "pass",
  "apiEquivalentProperties" => "pass",
  "apiEquivalentPropertyCount" => 5,
  "warningCount" => 0,
  "fallbackCount" => 0,
  "missingCount" => 0,
  "photoReplacement" => "pass",
  "planReplacement" => "pass",
  "contactSheet" => EVIDENCE.join("local-five/contact-sheet.png").to_s,
  "report" => EVIDENCE.join("local-five/baseline-report.json").to_s,
)
write_json(provenance_path, provenance)

manifest["releaseState"] = "LOCAL_GATE_PASS_DEV_PENDING"
manifest["knownGateFailures"] = manifest.fetch("knownGateFailures").reject do |entry|
  entry.include?("local derived")
end
manifest["allowedNextStep"] =
  "pin sourceCommit, stage one immutable DEV bundle, and run same-version VM Gate; do not activate or push"
manifest["validation"] = manifest.fetch("validation").merge(
  "gate1" => "pass",
  "apiEquivalentProperties" => "pass",
  "apiEquivalentPropertyCount" => 5,
  "warningsFallbackMissing" => 0,
  "photoReplacement" => "pass",
  "planReplacement" => "pass",
)
manifest["sidecarFiles"]["provenance.json"] = sha256(provenance_path)
manifest["sidecarFiles"]["release-notes.md"] = sha256(SOURCE.join("release-notes.md"))
write_json(manifest_path, manifest)

puts JSON.pretty_generate(
  "status" => manifest.fetch("releaseState"),
  "version" => VERSION,
  "sourceAiSha256" => manifest.dig("files", "base_templete.ai"),
  "caseCount" => local_five.fetch("caseCount"),
  "warningCount" => 0,
  "manifestSha256" => sha256(manifest_path),
)
