#!/usr/bin/env ruby
# frozen_string_literal: true

# 最終source bundleを最初に含むcommitをmanifestとprovenanceへ固定する。

require "digest"
require "json"
require "open3"
require "pathname"

ROOT = Pathname(__dir__).parent
VERSION = "2026.08.12.14"
SOURCE = ROOT.join("templates/gracevista-3", VERSION)
SOURCE_COMMIT = "2d7aca7832087c755434771c863f3ce32344669f"

def read_json(path)
  JSON.parse(path.read)
end

def write_json(path, payload)
  path.write("#{JSON.pretty_generate(payload)}\n")
end

def sha256(path)
  Digest::SHA256.file(path).hexdigest
end

def committed_sha256(name)
  stdout, stderr, status = Open3.capture3(
    "git", "-C", ROOT.to_s, "show",
    "#{SOURCE_COMMIT}:templates/gracevista-3/#{VERSION}/#{name}",
  )
  abort("source commit asset read failed: #{name}: #{stderr}") unless status.success?

  stdout[/^oid sha256:([0-9a-f]{64})$/, 1] || Digest::SHA256.hexdigest(stdout)
end

head, stderr, status = Open3.capture3("git", "-C", ROOT.to_s, "rev-parse", "HEAD")
abort("generator HEAD read failed: #{stderr}") unless status.success?
abort("unexpected generator HEAD: #{head.strip}") unless head.strip == SOURCE_COMMIT

manifest_path = SOURCE.join("manifest.json")
provenance_path = SOURCE.join("provenance.json")
manifest = read_json(manifest_path)
provenance = read_json(provenance_path)
abort("manifest source commit already pinned") unless manifest["sourceCommit"].nil?
abort("provenance source commit already pinned") unless
  provenance.dig("generator", "sourceCommit").nil?

declared_files = manifest.fetch("files").merge(manifest.fetch("sidecarFiles"))
source_mismatches = declared_files.filter_map do |name, digest|
  name unless committed_sha256(name) == digest
end
abort("source commit asset mismatch: #{source_mismatches.join(", ")}") unless
  source_mismatches.empty?

provenance["generator"]["sourceCommit"] = SOURCE_COMMIT
write_json(provenance_path, provenance)

manifest["sourceCommit"] = SOURCE_COMMIT
manifest["knownGateFailures"] = manifest.fetch("knownGateFailures").reject do |entry|
  entry.include?("sourceCommit")
end
manifest["sidecarFiles"]["provenance.json"] = sha256(provenance_path)
write_json(manifest_path, manifest)

puts JSON.pretty_generate(
  "status" => "pass",
  "version" => VERSION,
  "sourceCommit" => SOURCE_COMMIT,
  "assetCount" => declared_files.length,
  "provenanceSha256" => sha256(provenance_path),
  "manifestSha256" => sha256(manifest_path),
)
