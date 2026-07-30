#!/usr/bin/env ruby
# frozen_string_literal: true

# normal-01 2026.07.30.4のAI・policy・契約を含む実コミットをmanifestへ固定する。

require "digest"
require "json"
require "open3"
require "pathname"

ROOT = Pathname(__dir__).parent
VERSION = "2026.07.30.4"
SOURCE_COMMIT = ENV.fetch(
  "NORMAL01_V304_SOURCE_COMMIT",
  "1499dc762cf3bbf594e426c7376120934da5de87",
)
TEMPLATE_DIR = ROOT.join("templates", "normal-01", VERSION)
MANIFEST_PATH = TEMPLATE_DIR.join("manifest.json")
PROVENANCE_PATH = TEMPLATE_DIR.join("provenance.json")
PINNED_PATHS = %w[
  base_templete.ai
  text_layout_policy.config.json
  property_type_typography_contract.json
  provenance.json
].freeze

def read_json(path)
  JSON.parse(path.read)
end

def write_json(path, payload)
  path.write("#{JSON.pretty_generate(payload)}\n")
end

def sha256(path)
  Digest::SHA256.file(path).hexdigest
end

def git_show(commit, relative_path)
  output, error, status = Open3.capture3(
    "git",
    "show",
    "#{commit}:#{relative_path}",
    chdir: ROOT.to_s,
  )
  abort("git show failed for #{relative_path}: #{error}") unless status.success?
  output
end

def committed_sha256(commit, relative_path)
  output = git_show(commit, relative_path)
  lfs_sha256 = output[/oid sha256:([0-9a-f]{64})/, 1]
  lfs_sha256 || Digest::SHA256.hexdigest(output)
end

abort("source commit must be a full commit SHA") unless
  SOURCE_COMMIT.match?(/\A[0-9a-f]{40}\z/)
[MANIFEST_PATH, PROVENANCE_PATH].each do |path|
  abort("required file is missing: #{path}") unless path.file?
end

PINNED_PATHS.each do |filename|
  local_path = TEMPLATE_DIR.join(filename)
  relative_path = local_path.relative_path_from(ROOT).to_s
  abort("source commit content differs: #{relative_path}") unless
    committed_sha256(SOURCE_COMMIT, relative_path) == sha256(local_path)
end

manifest = read_json(MANIFEST_PATH)
manifest["sourceCommit"] = SOURCE_COMMIT
manifest["sourceCommitPending"] = false
manifest["validation"]["releaseContract"] = "pass"
manifest["knownGateFailures"] = [
  "Windows DEV VM static and API E2E validation is pending",
  "strict regression and 300dpi visual comparison are pending",
  "same-version user visual approval is pending",
]
manifest.fetch("files").each_key do |filename|
  path = TEMPLATE_DIR.join(filename)
  abort("manifest file is missing: #{path}") unless path.file?
  manifest["files"][filename] = sha256(path)
end
manifest.fetch("sidecarFiles").each_key do |filename|
  path = TEMPLATE_DIR.join(filename)
  abort("manifest sidecar is missing: #{path}") unless path.file?
  manifest["sidecarFiles"][filename] = sha256(path)
end
write_json(MANIFEST_PATH, manifest)

puts "normal-01 #{VERSION} source commit pinned"
puts "sourceCommit=#{SOURCE_COMMIT}"
puts "AI SHA=#{sha256(TEMPLATE_DIR.join('base_templete.ai'))}"
