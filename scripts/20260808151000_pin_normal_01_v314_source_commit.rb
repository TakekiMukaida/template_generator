# frozen_string_literal: true

# normal-01 2026.08.08.2のsource bundle実コミットをmanifestへ固定する。

require "digest"
require "json"
require "open3"
require "pathname"

ROOT = Pathname.new(__dir__).join("..").expand_path
VERSION = "2026.08.08.2"
SOURCE_COMMIT = "b071e322a6b1c18ddb6511c87090024f6db99ed9"
TEMPLATE_DIR = ROOT.join("templates/normal-01", VERSION)
MANIFEST_PATH = TEMPLATE_DIR.join("manifest.json")

def sha256(path)
  Digest::SHA256.file(path).hexdigest
end

def committed_sha256(relative_path)
  output, error, status = Open3.capture3(
    "git", "show", "#{SOURCE_COMMIT}:#{relative_path}", chdir: ROOT.to_s,
  )
  raise "git show failed for #{relative_path}: #{error}" unless status.success?

  output[/oid sha256:([0-9a-f]{64})/, 1] || Digest::SHA256.hexdigest(output)
end

manifest = JSON.parse(MANIFEST_PATH.read)
raise "source commit must be a full SHA" unless SOURCE_COMMIT.match?(/\A[0-9a-f]{40}\z/)
manifest.fetch("files").keys.concat(manifest.fetch("sidecarFiles").keys).each do |filename|
  path = TEMPLATE_DIR.join(filename)
  relative_path = path.relative_path_from(ROOT).to_s
  raise "source commit differs: #{relative_path}" unless
    committed_sha256(relative_path) == sha256(path)
end
raise "manifest is already pinned" unless
  manifest["sourceCommit"].nil? && manifest["sourceCommitPending"] == true

manifest["sourceCommit"] = SOURCE_COMMIT
manifest["sourceCommitPending"] = false
manifest.fetch("knownGateFailures").delete("source commit pinning is pending")
MANIFEST_PATH.write("#{JSON.pretty_generate(manifest)}\n")

puts JSON.pretty_generate(
  "status" => "source_commit_pinned",
  "version" => VERSION,
  "sourceCommit" => SOURCE_COMMIT,
)
