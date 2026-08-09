#!/usr/bin/env ruby
# frozen_string_literal: true

# 2026.08.09.1 source bundleを最初に含めたcommitをmanifestとprovenanceへ固定する。

require "digest"
require "json"
require "open3"
require "pathname"

ROOT = Pathname(__dir__).parent
SOURCE_DIR = ROOT.join("templates/gracevista-3/2026.08.09.1")
SOURCE_COMMIT = "850bdde5cbf948f58f83fb8b54a2feb3dabe11e1"

def sha256(path)
  Digest::SHA256.file(path).hexdigest
end

def read_json(path)
  JSON.parse(path.read)
end

def write_json(path, payload)
  path.write("#{JSON.pretty_generate(payload)}\n")
end

head, status = Open3.capture2("git", "-C", ROOT.to_s, "rev-parse", "HEAD")
abort("failed to resolve generator HEAD") unless status.success?
abort("unexpected generator HEAD: #{head.strip}") unless
  head.strip == SOURCE_COMMIT

provenance_path = SOURCE_DIR.join("provenance.json")
provenance = read_json(provenance_path)
abort("source commit already pinned") unless
  provenance.dig("generator", "sourceCommit").nil?
provenance["generator"]["sourceCommit"] = SOURCE_COMMIT
write_json(provenance_path, provenance)

manifest_path = SOURCE_DIR.join("manifest.json")
manifest = read_json(manifest_path)
abort("manifest source commit already pinned") unless manifest["sourceCommit"].nil?
manifest["sourceCommit"] = SOURCE_COMMIT
manifest["knownGateFailures"] = manifest.fetch("knownGateFailures").reject do |entry|
  entry.include?("sourceCommit")
end
manifest["sidecarFiles"]["provenance.json"] = sha256(provenance_path)
write_json(manifest_path, manifest)

puts JSON.pretty_generate(
  "sourceCommit" => SOURCE_COMMIT,
  "provenanceSha256" => sha256(provenance_path),
  "manifestSha256" => sha256(manifest_path),
)
