#!/usr/bin/env ruby
# frozen_string_literal: true

# gracevista-6 v303 source bundleを導入した最初のlocal commitを
# manifest/provenance/evidenceへ固定し、source bundle hashを再計算する。

require "digest"
require "json"
require "open3"
require "pathname"

ROOT = Pathname(__dir__).parent
VERSION = "2026.07.30.3"
SOURCE_DIR = ROOT.join("templates/gracevista-6", VERSION)
WORK_DIR = ROOT.join("work/gracevista-6-#{VERSION}-candidate")
SUMMARY_PATH = WORK_DIR.join("evidence/static-pass-summary.json")
DIFF_PATH = WORK_DIR.join("evidence/source-bundle-diff.json")
SOURCE_COMMIT = ENV.fetch("GRACEVISTA_SOURCE_COMMIT")
GENERATOR_BRANCH = "codex/gracevista-06-20260730-v301"

def sha256(path)
  Digest::SHA256.file(path).hexdigest
end

def read_json(path)
  JSON.parse(path.read)
end

def write_json(path, payload)
  path.write("#{JSON.pretty_generate(payload)}\n")
end

def git(*args)
  stdout, stderr, status = Open3.capture3("git", "-C", ROOT.to_s, *args)
  abort(stderr) unless status.success?
  stdout.strip
end

def source_bundle_hash(source_dir)
  records = source_dir.children.select(&:file?).reject do |path|
    path.basename.to_s == "manifest.json"
  end.sort_by { |path| path.basename.to_s }.map do |path|
    "#{path.basename}\u0000#{Digest::SHA256.file(path).hexdigest}\n"
  end
  Digest::SHA256.hexdigest(records.join)
end

abort("invalid source commit") unless SOURCE_COMMIT.match?(/\A[0-9a-f]{40}\z/)
abort("unexpected generator HEAD: #{git("rev-parse", "HEAD")}") unless
  git("rev-parse", "HEAD") == SOURCE_COMMIT
abort("unexpected generator branch: #{git("branch", "--show-current")}") unless
  git("branch", "--show-current") == GENERATOR_BRANCH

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
  manifest.fetch("releaseState") == "STATIC_PASS_VM_PROHIBITED"
manifest["sourceCommit"] = SOURCE_COMMIT
manifest["knownGateFailures"] = manifest.fetch("knownGateFailures").reject do |entry|
  entry.include?("sourceCommit")
end
manifest["sidecarFiles"]["provenance.json"] = sha256(provenance_path)
manifest["sourceBundleHashSha256"] = source_bundle_hash(SOURCE_DIR)
write_json(manifest_path, manifest)

summary = read_json(SUMMARY_PATH)
abort("static pass summary already pinned") unless summary["sourceCommit"].nil?
summary["sourceCommit"] = SOURCE_COMMIT
summary["sourceBundleHashSha256"] =
  manifest.fetch("sourceBundleHashSha256")
write_json(SUMMARY_PATH, summary)

bundle_diff = read_json(DIFF_PATH)
bundle_diff["sourceBundle"]["hashExcludingManifest"] =
  manifest.fetch("sourceBundleHashSha256")
bundle_diff["sourceBundle"]["files"] =
  SOURCE_DIR.children.select(&:file?).to_h do |path|
    [path.basename.to_s, sha256(path)]
  end
write_json(DIFF_PATH, bundle_diff)

puts JSON.pretty_generate(
  "status" => manifest.fetch("releaseState"),
  "sourceCommit" => SOURCE_COMMIT,
  "sourceBundleHashSha256" => manifest.fetch("sourceBundleHashSha256"),
  "provenanceSha256" => sha256(provenance_path),
  "manifestSha256" => sha256(manifest_path),
  "releaseReady" => manifest.fetch("releaseReady"),
)
