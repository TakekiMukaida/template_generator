#!/usr/bin/env ruby
# frozen_string_literal: true

# 2026.08.12.1 source bundleを最初に含むcommit identityを検証する。

require "digest"
require "json"
require "open3"
require "pathname"

ROOT = Pathname(__dir__).parent
SOURCE_DIR = ROOT.join("templates/gracevista-3/2026.08.12.1")
SOURCE_COMMIT = "b0e87b9622390f308c9b3ceba158e86c4984cf5a"

def read_json(path)
  JSON.parse(path.read)
end

def committed_sha256(relative_path)
  stdout, stderr, status = Open3.capture3(
    "git",
    "-C",
    ROOT.to_s,
    "show",
    "#{SOURCE_COMMIT}:templates/gracevista-3/2026.08.12.1/#{relative_path}",
  )
  abort("commit asset read failed: #{relative_path}: #{stderr}") unless status.success?

  lfs_sha256 = stdout[/^oid sha256:([0-9a-f]{64})$/, 1]
  lfs_sha256 || Digest::SHA256.hexdigest(stdout)
end

manifest = read_json(SOURCE_DIR.join("manifest.json"))
provenance = read_json(SOURCE_DIR.join("provenance.json"))
abort("manifest source commit mismatch") unless manifest.fetch("sourceCommit") == SOURCE_COMMIT
abort("provenance source commit mismatch") unless
  provenance.dig("generator", "sourceCommit") == SOURCE_COMMIT

declared_files = manifest.fetch("files").merge(manifest.fetch("sidecarFiles"))
first_commit_asset_failures = declared_files.filter_map do |relative_path, sha256|
  next if %w[manifest.json provenance.json].include?(relative_path)

  relative_path unless committed_sha256(relative_path) == sha256
end
abort("source commit asset mismatch: #{first_commit_asset_failures.join(", ")}") unless
  first_commit_asset_failures.empty?

puts JSON.pretty_generate(
  "status" => "pass",
  "version" => manifest.fetch("version"),
  "sourceCommit" => SOURCE_COMMIT,
  "assetCount" => declared_files.length,
)
