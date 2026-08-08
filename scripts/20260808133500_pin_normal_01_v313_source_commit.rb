# frozen_string_literal: true

# normal-01 2026.08.08.1のsource bundle実コミットをmanifestへ固定する。

require "digest"
require "json"
require "open3"
require "pathname"

ROOT = Pathname.new(__dir__).join("..").expand_path
VERSION = "2026.08.08.1"
SOURCE_COMMIT = "70dd231ad39c76f2f019096a3ae6d21ff7f83f4d"
TEMPLATE_DIR = ROOT.join("templates/normal-01", VERSION)
MANIFEST_PATH = TEMPLATE_DIR.join("manifest.json")

def read_json(path)
  JSON.parse(path.read)
end

def write_json(path, payload)
  path.write("#{JSON.pretty_generate(payload)}\n")
end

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

raise "source commit must be a full SHA" unless SOURCE_COMMIT.match?(/\A[0-9a-f]{40}\z/)
_output, error, status = Open3.capture3(
  "git", "cat-file", "-e", "#{SOURCE_COMMIT}^{commit}", chdir: ROOT.to_s,
)
raise "source commit does not exist: #{error}" unless status.success?
raise "manifest is missing: #{MANIFEST_PATH}" unless MANIFEST_PATH.file?

manifest = read_json(MANIFEST_PATH)
pinned_paths = manifest.fetch("files").keys + manifest.fetch("sidecarFiles").keys
pinned_paths.each do |filename|
  local_path = TEMPLATE_DIR.join(filename)
  relative_path = local_path.relative_path_from(ROOT).to_s
  raise "source commit differs: #{relative_path}" unless
    committed_sha256(relative_path) == sha256(local_path)
end
raise "manifest is already pinned" unless
  manifest["sourceCommit"].nil? && manifest["sourceCommitPending"] == true

manifest["sourceCommit"] = SOURCE_COMMIT
manifest["sourceCommitPending"] = false
manifest.fetch("knownGateFailures").delete("source commit pinning is pending")
write_json(MANIFEST_PATH, manifest)

puts JSON.pretty_generate(
  "status" => "source_commit_pinned",
  "version" => VERSION,
  "sourceCommit" => SOURCE_COMMIT,
)
