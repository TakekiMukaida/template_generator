#!/usr/bin/env ruby
# frozen_string_literal: true

# normal-03候補のAIとpolicyを含む実コミットをmanifestへ固定する。

require "digest"
require "json"
require "open3"
require "pathname"

ROOT = Pathname(__dir__).parent
VERSION = ENV.fetch("NORMAL03_VERSION", "2026.07.27.2")
SOURCE_COMMIT = ENV.fetch(
  "NORMAL03_SOURCE_COMMIT",
  "e78efab1edb7478424287e149458d6ac010b4216",
)
TEMPLATE = ROOT.join("templates", "normal-03", VERSION)
MANIFEST_PATH = TEMPLATE.join("manifest.json")
PROVENANCE_PATH = TEMPLATE.join("provenance.json")
AI_PATH = "templates/normal-03/#{VERSION}/base_templete.ai"
POLICY_PATH =
  "templates/normal-03/#{VERSION}/text_layout_policy.config.json"
RUNTIME_IDENTITY = {
  "runtimeCommit" => "28f3895fe27e70ae117e91972b9e1ae0efa56ae6",
  "workerBundleSha256" =>
    "04a41be194b1902ce8ee75980a468a7b120d99294b96dfa42c4ea70e2ba89226",
  "illustratorJsxSha256" =>
    "ba51d5f34124b75e822fc4ecc5b05a6f569297fc4b7adcde97ec89c81fff38d8",
  "runnerComSha256" =>
    "0722f1479b3d86e3b87a4bfc17118e5123fe227eec5518613ed3d918cbc0f05a",
}.freeze

def read_json(path)
  JSON.parse(path.read)
end

def write_json(path, value)
  path.write("#{JSON.pretty_generate(value)}\n")
end

def sha256(path)
  Digest::SHA256.file(path).hexdigest
end

def git_show(commit, path)
  output, error, status = Open3.capture3(
    "git",
    "show",
    "#{commit}:#{path}",
    chdir: ROOT.to_s,
  )
  abort("git show failed for #{path}: #{error}") unless status.success?
  output
end

abort("source commit must be a full commit SHA") unless
  SOURCE_COMMIT.match?(/\A[0-9a-f]{40}\z/)
[MANIFEST_PATH, PROVENANCE_PATH].each do |path|
  abort("required file is missing: #{path}") unless path.file?
end

ai_pointer = git_show(SOURCE_COMMIT, AI_PATH)
committed_ai_sha = ai_pointer[/oid sha256:([0-9a-f]{64})/, 1]
abort("source commit does not contain a Git LFS AI pointer") unless
  committed_ai_sha
local_ai_sha = sha256(TEMPLATE.join("base_templete.ai"))
abort("source commit AI SHA does not match the local candidate") unless
  committed_ai_sha == local_ai_sha

committed_policy_sha = Digest::SHA256.hexdigest(
  git_show(SOURCE_COMMIT, POLICY_PATH),
)
local_policy_sha = sha256(TEMPLATE.join("text_layout_policy.config.json"))
abort("source commit policy SHA does not match the local candidate") unless
  committed_policy_sha == local_policy_sha

committed_provenance_sha = Digest::SHA256.hexdigest(
  git_show(SOURCE_COMMIT, "templates/normal-03/#{VERSION}/provenance.json"),
)
abort("local provenance differs from the source commit") unless
  committed_provenance_sha == sha256(PROVENANCE_PATH)

provenance = read_json(PROVENANCE_PATH)
provenance["sourceCommitBacked"] = true
write_json(PROVENANCE_PATH, provenance)

manifest = read_json(MANIFEST_PATH)
manifest["sourceCommit"] = SOURCE_COMMIT
manifest.merge!(RUNTIME_IDENTITY)
manifest.fetch("files").each_key do |filename|
  path = TEMPLATE.join(filename)
  abort("manifest file is missing: #{path}") unless path.file?
  manifest["files"][filename] = sha256(path)
end
manifest.fetch("sidecarFiles").each_key do |filename|
  path = TEMPLATE.join(filename)
  abort("manifest sidecar is missing: #{path}") unless path.file?
  manifest["sidecarFiles"][filename] = sha256(path)
end
write_json(MANIFEST_PATH, manifest)

puts "normal-03 #{VERSION} source commit pinned"
puts "sourceCommit=#{SOURCE_COMMIT}"
puts "AI SHA=#{local_ai_sha}"
