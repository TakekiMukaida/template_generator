#!/usr/bin/env ruby
# frozen_string_literal: true

# gracevista-5 v296のAI/source bundleを導入した最初のlocal commitを
# manifest/provenanceへ固定する。

require "digest"
require "json"
require "pathname"

ROOT = Pathname(__dir__).parent
SOURCE_DIR = ROOT.join("templates/gracevista-5/2026.07.29.6")
SUMMARY_PATH = ROOT.join(
  "work/gracevista-5-2026.07.29.6-candidate/evidence/static-pass-summary.json",
)
SOURCE_COMMIT = ENV.fetch("GRACEVISTA_SOURCE_COMMIT")
GENERATOR_BRANCH = "codex/gracevista-05-20260729-v296"

def sha256(path)
  Digest::SHA256.file(path).hexdigest
end

def read_json(path)
  JSON.parse(path.read)
end

def write_json(path, payload)
  path.write("#{JSON.pretty_generate(payload)}\n")
end

head = `git -C #{ROOT} rev-parse HEAD`.strip
abort("unexpected generator HEAD: #{head}") unless head == SOURCE_COMMIT
branch = `git -C #{ROOT} branch --show-current`.strip
abort("unexpected generator branch: #{branch}") unless branch == GENERATOR_BRANCH

provenance_path = SOURCE_DIR.join("provenance.json")
provenance = read_json(provenance_path)
abort("source commit already pinned") unless
  provenance.dig("generator", "sourceCommit").nil?
provenance["generator"]["sourceCommit"] = SOURCE_COMMIT
write_json(provenance_path, provenance)

manifest_path = SOURCE_DIR.join("manifest.json")
manifest = read_json(manifest_path)
abort("manifest source commit already pinned") unless manifest["sourceCommit"].nil?
abort("manifest is not STATIC_PASS") unless
  manifest.fetch("releaseState") == "STATIC_PASS_VM_DEFERRED"
manifest["sourceCommit"] = SOURCE_COMMIT
manifest["knownGateFailures"] = manifest.fetch("knownGateFailures").reject do |entry|
  entry.include?("sourceCommit")
end
manifest["sidecarFiles"]["provenance.json"] = sha256(provenance_path)
write_json(manifest_path, manifest)

summary = read_json(SUMMARY_PATH)
abort("static pass summary already pinned") unless summary["sourceCommit"].nil?
summary["sourceCommit"] = SOURCE_COMMIT
write_json(SUMMARY_PATH, summary)

puts JSON.pretty_generate(
  "status" => manifest.fetch("releaseState"),
  "sourceCommit" => SOURCE_COMMIT,
  "provenanceSha256" => sha256(provenance_path),
  "manifestSha256" => sha256(manifest_path),
  "releaseReady" => manifest.fetch("releaseReady"),
)
