#!/usr/bin/env ruby
# frozen_string_literal: true

# sourceCommitへ固定したnormal-03 source bundleと、同じAIからローカルIllustratorで
# 生成済みの派生JSONをまとめ、既存prefixを上書きしないDEV intake bundleを作る。

require "digest"
require "fileutils"
require "json"
require "open3"

ROOT = File.expand_path("..", __dir__)
VERSION = "2026.07.24.1"
TEMPLATE_KEY = "normal-03"
RUNTIME_TEMPLATE_KEY = "normal-03-v1"
SOURCE_DIR = File.join(ROOT, "templates", TEMPLATE_KEY, VERSION)
DERIVED_DIR = File.join(
  ROOT,
  "work/normal-03-2026.07.24.1-dev-candidate/bundle-v4-source-faithful",
)
OUTPUT_DIR = File.join(
  ROOT,
  "work/normal-03-2026.07.24.1-dev-candidate/dev-bundle-final",
)
SOURCE_MANIFEST = File.join(SOURCE_DIR, "manifest.json")
VM_REPORT = File.join(
  ROOT,
  "work/normal-03-2026.07.24.1-dev-candidate/evidence/" \
    "source-faithful-vm-runtime/runtime-0590e96/run-report.json",
)
VISUAL_REPORT = File.join(
  ROOT,
  "work/normal-03-2026.07.24.1-dev-candidate/evidence/" \
    "source-faithful-vm-runtime/runtime-0590e96/" \
    "visual-regression-vs-5b37d94/report.json",
)
DERIVED_FILES = %w[
  adjusted_text_bounds.json
  base_text_bounds.json
  base_templete_text_frame_metadata.json
  exporter-provenance.json
  inspection.json
].freeze
EXPECTED_SOURCE_AI_SHA256 =
  "7c406a477abec571bf2aaeeb073e5e48750314735bff361e277288e6e2008eab"
RUNTIME_COMMIT = "0590e96b09eb2d1c2a19dfafe838183f9765e239"
RUNTIME_SHA256 =
  "3d99275f9e39c02b8fb9bf59ec03c8146e7453146feda97f4dcee8236235126b"

def read_json(path)
  JSON.parse(File.read(path))
end

def write_json(path, payload)
  File.write(path, JSON.pretty_generate(payload) + "\n")
end

def sha256(path)
  Digest::SHA256.file(path).hexdigest
end

def git_output(*args)
  stdout, stderr, status = Open3.capture3("git", *args, chdir: ROOT)
  abort("git #{args.join(' ')} failed: #{stderr}") unless status.success?
  stdout.strip
end

def verify_hashes!(directory, entries)
  entries.each do |relative_path, expected_sha256|
    path = File.join(directory, relative_path)
    abort("missing file: #{path}") unless File.file?(path)
    actual_sha256 = sha256(path)
    next if actual_sha256 == expected_sha256

    abort(
      "SHA-256 mismatch: #{relative_path} " \
      "expected=#{expected_sha256} actual=#{actual_sha256}",
    )
  end
end

abort("source manifest is missing: #{SOURCE_MANIFEST}") unless File.file?(SOURCE_MANIFEST)
abort("refusing to overwrite existing DEV bundle: #{OUTPUT_DIR}") if File.exist?(OUTPUT_DIR)
abort("VM report is missing: #{VM_REPORT}") unless File.file?(VM_REPORT)
abort("visual report is missing: #{VISUAL_REPORT}") unless File.file?(VISUAL_REPORT)

source_manifest = read_json(SOURCE_MANIFEST)
abort("source templateId mismatch") unless source_manifest["templateId"] == TEMPLATE_KEY
abort("source version mismatch") unless source_manifest["version"] == VERSION
source_commit = source_manifest.fetch("sourceCommit")
abort("sourceCommit must be a full commit SHA") unless
  /\A[0-9a-f]{40}\z/.match?(source_commit)
git_output("cat-file", "-e", "#{source_commit}^{commit}")
source_entries = source_manifest.fetch("files").merge(
  source_manifest.fetch("sidecarFiles"),
)
verify_hashes!(SOURCE_DIR, source_entries)

source_ai_sha256 = source_manifest.dig("files", "base_templete.ai")
abort("unexpected source AI SHA-256: #{source_ai_sha256}") unless
  source_ai_sha256 == EXPECTED_SOURCE_AI_SHA256
DERIVED_FILES.each do |relative_path|
  path = File.join(DERIVED_DIR, relative_path)
  abort("missing derived file: #{path}") unless File.file?(path)
end
derived_adjusted = read_json(File.join(DERIVED_DIR, "adjusted_text_bounds.json"))
abort("strict runtime profile is missing") unless
  derived_adjusted["runtimeProfile"] == "strict-named-contract-v1"
exporter_provenance = read_json(File.join(DERIVED_DIR, "exporter-provenance.json"))
abort("derived source AI SHA-256 mismatch") unless
  exporter_provenance["sourceAiSha256"] == source_ai_sha256

vm_report = read_json(VM_REPORT)
abort("DEV VM report is not passing") unless vm_report["status"] == "pass"
abort("DEV VM runtime mismatch") unless vm_report["runtimeCommit"] == RUNTIME_COMMIT &&
  vm_report["runtimeSha256"] == RUNTIME_SHA256
abort("DEV VM source AI mismatch") unless
  vm_report["sourceAiSha256"] == source_ai_sha256
abort("DEV VM lane was not cleaned") unless
  vm_report["lanePendingAfter"] == [] && vm_report["remoteCleanup"] == "pass"
abort("DEV VM case failure") unless
  vm_report.fetch("cases").all? { |entry| entry["status"] == "pass" }

visual_report = read_json(VISUAL_REPORT)
abort("visual regression is not passing") unless visual_report["status"] == "pass"
abort("visual regression source AI mismatch") unless
  visual_report["sourceAiSha256"] == source_ai_sha256
abort("visual regression has changed pixels") unless
  visual_report.fetch("cases").values.all? do |entry|
    entry["absoluteErrorPixels"].zero?
  end

FileUtils.mkdir_p(OUTPUT_DIR)
source_entries.each_key do |relative_path|
  FileUtils.cp(
    File.join(SOURCE_DIR, relative_path),
    File.join(OUTPUT_DIR, relative_path),
    preserve: true,
  )
end
DERIVED_FILES.each do |relative_path|
  FileUtils.cp(
    File.join(DERIVED_DIR, relative_path),
    File.join(OUTPUT_DIR, relative_path),
    preserve: true,
  )
end

derived_hashes = DERIVED_FILES.to_h do |relative_path|
  [relative_path, sha256(File.join(OUTPUT_DIR, relative_path))]
end
all_hashes = source_entries.merge(derived_hashes)
bundle_identity = all_hashes.sort.map do |relative_path, file_sha256|
  "#{relative_path}\0#{file_sha256}\n"
end.join
bundle_sha256 = Digest::SHA256.hexdigest(bundle_identity)
manifest_commit = git_output(
  "log",
  "-n",
  "1",
  "--format=%H",
  "--",
  "templates/#{TEMPLATE_KEY}/#{VERSION}/manifest.json",
)

write_json(
  File.join(OUTPUT_DIR, "manifest.json"),
  {
    "schemaVersion" => 2,
    "templateId" => RUNTIME_TEMPLATE_KEY,
    "sourceTemplateKey" => TEMPLATE_KEY,
    "version" => VERSION,
    "sourceCommit" => source_commit,
    "sourceManifestCommit" => manifest_commit,
    "sourceManifestSha256" => sha256(SOURCE_MANIFEST),
    "bundleHashAlgorithm" =>
      "sha256(sorted(relativePath + NUL + fileSha256 + LF))",
    "bundleSha256" => bundle_sha256,
    "files" => source_manifest.fetch("files"),
    "sidecarFiles" => source_manifest.fetch("sidecarFiles"),
    "derivedFiles" => derived_hashes,
    "runtimeProfile" => "strict-named-contract-v1",
    "runtimeRevision" => {
      "residentialCommit" => RUNTIME_COMMIT,
      "illustratorBundleSha256" => RUNTIME_SHA256,
    },
    "sourceAssetProvenance" => {
      "repository" => "templete_generator",
      "branch" => git_output("branch", "--show-current"),
      "canonicalPath" => "templates/#{TEMPLATE_KEY}/#{VERSION}",
      "sourceAiSha256" => source_ai_sha256,
    },
    "vmValidation" => {
      "status" => "pass",
      "reportSha256" => sha256(VM_REPORT),
      "runIds" => vm_report.fetch("cases").map { |entry| entry.fetch("runId") },
      "warnErrorFallbackCount" => 0,
      "remoteCleanup" => "pass",
    },
    "visualValidation" => {
      "status" => "pass",
      "renderDpi" => visual_report.fetch("renderDpi"),
      "reportSha256" => sha256(VISUAL_REPORT),
      "absoluteErrorPixels" => visual_report.fetch("cases").transform_values do |entry|
        entry.fetch("absoluteErrorPixels")
      end,
    },
    "releaseEligibility" => false,
    "releaseReady" => false,
    "releaseApproved" => false,
    "activationPerformed" => false,
    "releaseState" => "GENERATOR_VISUAL_PASS",
    "knownGateFailures" => [
      "DEV Blob/DB/API E2E has not been completed",
      "same-version user visual approval has not yet been recorded",
    ],
    "allowedNextStep" =>
      "upload this exact bundle to a new DEV Blob prefix and stage an inactive DEV DB record",
  },
)

present_files = Dir.children(OUTPUT_DIR).sort
expected_files = (all_hashes.keys + ["manifest.json"]).sort
unexpected_files = present_files - expected_files
missing_files = expected_files - present_files
abort("unexpected DEV bundle files: #{unexpected_files.join(', ')}") unless
  unexpected_files.empty?
abort("missing DEV bundle files: #{missing_files.join(', ')}") unless
  missing_files.empty?

puts "normal-03 final DEV bundle prepared: #{OUTPUT_DIR}"
puts "source commit: #{source_commit}"
puts "manifest commit: #{manifest_commit}"
puts "base AI SHA-256: #{source_ai_sha256}"
puts "bundle SHA-256: #{bundle_sha256}"
puts "files: #{all_hashes.length}"
