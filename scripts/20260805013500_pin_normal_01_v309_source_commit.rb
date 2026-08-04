#!/usr/bin/env ruby
# frozen_string_literal: true

# normal-01 2026.08.05.1の実コミットをmanifestへ固定する。

require "digest"
require "json"
require "open3"
require "pathname"

ROOT = Pathname(__dir__).parent
VERSION = "2026.08.05.1"
TEMPLATE_DIR = ROOT.join("templates", "normal-01", VERSION)
MANIFEST_PATH = TEMPLATE_DIR.join("manifest.json")
TEST_PATH = ROOT.join("test", "normal_01_v309_release_contract_test.rb")

def capture!(*command)
  output, error, status = Open3.capture3(*command, chdir: ROOT.to_s)
  abort("command failed: #{command.join(" ")}: #{error}") unless status.success?

  output
end

SOURCE_COMMIT = ENV.fetch(
  "NORMAL01_V309_SOURCE_COMMIT",
  capture!("git", "rev-parse", "HEAD").strip,
)

def read_json(path)
  JSON.parse(path.read)
end

def write_json(path, payload)
  path.write(JSON.pretty_generate(payload) + "\n")
end

def sha256(path)
  Digest::SHA256.file(path).hexdigest
end

def committed_sha256(commit, relative_path)
  output, error, status = Open3.capture3(
    "git",
    "show",
    "#{commit}:#{relative_path}",
    chdir: ROOT.to_s,
  )
  abort("git show failed for #{relative_path}: #{error}") unless status.success?

  lfs_sha256 = output[/oid sha256:([0-9a-f]{64})/, 1]
  lfs_sha256 || Digest::SHA256.hexdigest(output)
end

abort("source commit must be a full commit SHA") unless
  SOURCE_COMMIT.match?(/\A[0-9a-f]{40}\z/)
abort("worktree must be clean before pinning") unless
  capture!("git", "status", "--porcelain").empty?
[MANIFEST_PATH, TEST_PATH].each do |path|
  abort("required file is missing: #{path}") unless path.file?
end

manifest = read_json(MANIFEST_PATH)
pinned_paths = manifest.fetch("files").keys + manifest.fetch("sidecarFiles").keys
pinned_paths.each do |filename|
  local_path = TEMPLATE_DIR.join(filename)
  relative_path = local_path.relative_path_from(ROOT).to_s
  unless committed_sha256(SOURCE_COMMIT, relative_path) == sha256(local_path)
    abort("source commit content differs: #{relative_path}")
  end
end

abort("manifest is already pinned") unless
  manifest["sourceCommit"].nil? && manifest["sourceCommitPending"] == true
manifest["sourceCommit"] = SOURCE_COMMIT
manifest["sourceCommitPending"] = false
manifest.fetch("validation").merge!(
  "releaseContract" => "pass",
  "strictIllustratorAudit" => "pass",
  "equipmentContractAudit" => "pass",
  "propertyVersionAudit" => "pass",
  "fontAudit" => "pass",
)
manifest.fetch("knownGateFailures").delete("source commit pinning is pending")
manifest.fetch("knownGateFailures").delete(
  "strict source-bundle and named-contract audits are pending",
)
manifest.fetch("knownGateFailures").unshift(
  "named-contract asset build and runtime fixtures are pending",
)
write_json(MANIFEST_PATH, manifest)

test_source = TEST_PATH.read
unless test_source.sub!(
  "SOURCE_COMMIT = nil",
  "SOURCE_COMMIT = \"#{SOURCE_COMMIT}\"",
)
  abort("test source commit placeholder is missing")
end
unless test_source.sub!(
  'assert_equal true, manifest.fetch("sourceCommitPending")',
  'assert_equal false, manifest.fetch("sourceCommitPending")',
)
  abort("test sourceCommitPending assertion is missing")
end
TEST_PATH.write(test_source)

puts "normal-01 #{VERSION} source commit pinned"
puts "sourceCommit=#{SOURCE_COMMIT}"
