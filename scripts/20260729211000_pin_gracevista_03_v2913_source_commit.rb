#!/usr/bin/env ruby
# frozen_string_literal: true

# AI/source bundleを導入した最初のlocal commitをmanifest/provenanceへ固定する。

require "digest"
require "json"
require "pathname"

ROOT = Pathname(__dir__).parent
SOURCE_DIR = ROOT.join("templates/gracevista-3/2026.07.29.13")
SOURCE_COMMIT = "57f7ad4229a95d619e2f4d692ad95b735af967cb"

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
