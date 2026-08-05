# frozen_string_literal: true

# normal-01 2026.08.05.3のAI・sidecar実コミットをmanifestへ固定する。

require "digest"
require "json"
require "open3"
require "pathname"

ROOT = Pathname(__dir__).parent
VERSION = "2026.08.05.3"
TEMPLATE_DIR = ROOT.join("templates", "normal-01", VERSION)
MANIFEST_PATH = TEMPLATE_DIR.join("manifest.json")
SOURCE_COMMIT = "3133ef77a6f97e508ef6f9e4697657818fa8510e"

def read_json(path)
  JSON.parse(path.read)
end

def write_json(path, payload)
  path.write("#{JSON.pretty_generate(payload)}\n")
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
abort("source commit does not exist") unless
  system("git", "cat-file", "-e", "#{SOURCE_COMMIT}^{commit}", chdir: ROOT.to_s)
abort("required file is missing: #{MANIFEST_PATH}") unless MANIFEST_PATH.file?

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
manifest.fetch("knownGateFailures").delete("source commit pinning is pending")
write_json(MANIFEST_PATH, manifest)

puts "normal-01 #{VERSION} source commit pinned"
puts "sourceCommit=#{SOURCE_COMMIT}"
