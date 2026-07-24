#!/usr/bin/env ruby
# frozen_string_literal: true

# normal-03 2026.07.24.2のsource manifest、ローカル静的監査、
# source-reference差分、Windows VM長文結果を検証し、非上書きDEV intake bundleを作る。

require "digest"
require "fileutils"
require "json"
require "open3"

ROOT = File.expand_path("..", __dir__)
VERSION = "2026.07.24.2"
SOURCE_DIR = File.join(ROOT, "templates", "normal-03", VERSION)
WORK_DIR = File.join(ROOT, "work", "normal-03-2026.07.24.2-dev-candidate")
DERIVED_DIR = File.join(WORK_DIR, "derived")
OUTPUT_DIR = File.join(WORK_DIR, "dev-bundle-final")
SOURCE_MANIFEST = File.join(SOURCE_DIR, "manifest.json")
LOCAL_STATIC_DIR = File.join(WORK_DIR, "evidence", "local-static-current")
LOCAL_STATIC_REPORTS = %w[
  strict-illustrator-audit.json
  gate1-static-illustrator-audit.json
  equipment-contract-audit.json
  equipment-color-audit.json
  property-version-library-audit.json
  local-static-guard-report.json
].freeze
SOURCE_DIFF_REPORT = File.join(
  LOCAL_STATIC_DIR,
  "source-reference-diff",
  "source-reference-diff-metrics.json",
)
VM_RUN_ID = "20260724084928-7fdbb6"
VM_LOG = File.join(WORK_DIR, "evidence", "vm-long-run-#{VM_RUN_ID}.log")
VM_METADATA = File.join(
  WORK_DIR,
  "evidence",
  "vm-long-run-#{VM_RUN_ID}-text-frame-metadata.json",
)
DERIVED_FILES = %w[
  adjusted_text_bounds.json
  base_text_bounds.json
  base_templete_text_frame_metadata.json
  exporter-provenance.json
  inspection.json
].freeze
EXPECTED_AI_SHA256 =
  "52374ab6359097abd34c4d7de196be05096e8b0175d957744ffcd05af93a0088"
RUNTIME_COMMIT = "b41ac872c58a63ced3be5fa00ca5eea0d7dde1a0"
WORKER_BUNDLE_SHA256 =
  "458b61569f2c56afe03a0b487dc12c2fb7ae22a048c61bb750a68cfe0e1ef5c5"
ILLUSTRATOR_JSX_SHA256 =
  "7d3c497b9a38f579d5f23b63ad8b982ddf69d2261a179620f7d896baa1345a9a"
RUNNER_COM_SHA256 =
  "0722f1479b3d86e3b87a4bfc17118e5123fe227eec5518613ed3d918cbc0f05a"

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

abort("source manifest is missing: #{SOURCE_MANIFEST}") unless
  File.file?(SOURCE_MANIFEST)
abort("refusing to overwrite existing DEV bundle: #{OUTPUT_DIR}") if
  File.exist?(OUTPUT_DIR)

source_manifest = read_json(SOURCE_MANIFEST)
abort("source templateId mismatch") unless
  source_manifest["templateId"] == "normal-03"
abort("source version mismatch") unless source_manifest["version"] == VERSION
abort("source state mismatch") unless
  source_manifest["releaseState"] == "GENERATOR_VISUAL_PASS"
source_commit = source_manifest.fetch("sourceCommit")
abort("sourceCommit must be a full commit SHA") unless
  /\A[0-9a-f]{40}\z/.match?(source_commit)
git_output("cat-file", "-e", "#{source_commit}^{commit}")
source_entries = source_manifest.fetch("files").merge(
  source_manifest.fetch("sidecarFiles"),
)
verify_hashes!(SOURCE_DIR, source_entries)
abort("unexpected source AI SHA-256") unless
  source_manifest.dig("files", "base_templete.ai") == EXPECTED_AI_SHA256

DERIVED_FILES.each do |relative_path|
  abort("missing derived file: #{relative_path}") unless
    File.file?(File.join(DERIVED_DIR, relative_path))
end
derived = read_json(File.join(DERIVED_DIR, "adjusted_text_bounds.json"))
abort("runtime profile is missing") unless
  derived["runtimeProfile"] == "strict-named-contract-v1"
abort("fixed-text clearance contract is missing") unless
  derived["fixedTextClearanceContract"] ==
    read_json(File.join(SOURCE_DIR, "fixed_text_clearance_contract.json"))
exporter = read_json(File.join(DERIVED_DIR, "exporter-provenance.json"))
abort("derived source AI SHA mismatch") unless
  exporter["sourceAiSha256"] == EXPECTED_AI_SHA256 &&
    exporter["openDocumentCountAfterExport"].zero?

LOCAL_STATIC_REPORTS.each do |relative_path|
  report = read_json(File.join(LOCAL_STATIC_DIR, relative_path))
  abort("local static report failed: #{relative_path}") unless
    report["status"] == "pass" && Array(report["issues"]).empty?
end
static_guard = read_json(
  File.join(LOCAL_STATIC_DIR, "local-static-guard-report.json"),
)
abort("local static source mismatch") unless
  static_guard["sourceAiSha256"] == EXPECTED_AI_SHA256 &&
    static_guard["sourceUnchanged"] == true &&
    static_guard["openDocumentsAfter"].zero?

source_diff = read_json(SOURCE_DIFF_REPORT)
fixed_diff_pixels = source_diff.dig("result", "fixedRegionWhitePixels")
abort("source-reference fixed-region diff is too large") unless
  fixed_diff_pixels.is_a?(Numeric) && fixed_diff_pixels <= 200

abort("VM long log is missing") unless File.file?(VM_LOG)
abort("VM metadata is missing") unless File.file?(VM_METADATA)
vm_log = File.read(VM_LOG)
anomalies = vm_log.tr("\r", "\n").lines.map(&:strip).select do |line|
  line.match?(/\A\[(?:ERROR|WARN)\]/i) ||
    line.match?(/fallback/i) ||
    line.match?(/(?:unmatched|missingTargetFiles|failed)=[1-9]/i) ||
    line.match?(/result=fail/i)
end
abort("VM long log anomalies: #{anomalies.join(' | ')}") unless anomalies.empty?
%w[
  point2_point3_display
  point1
  room_name
  detail
  room_type
].each do |target|
  matches = read_json(VM_METADATA).fetch("textFrames").count do |frame|
    frame["name"] == target
  end
  abort("VM final target count #{target}=#{matches}") unless matches == 1
end
abort("VM long cleanup evidence is missing") unless
  vm_log.include?("[CLEANUP] closed document")
abort("VM long pipe_update evidence is missing") unless
  vm_log.include?("component=pipe_update")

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
source_manifest_commit = git_output(
  "log",
  "-n",
  "1",
  "--format=%H",
  "--",
  "templates/normal-03/#{VERSION}/manifest.json",
)

write_json(
  File.join(OUTPUT_DIR, "manifest.json"),
  {
    "schemaVersion" => 2,
    "templateId" => "normal-03-v1",
    "sourceTemplateKey" => "normal-03",
    "version" => VERSION,
    "sourceCommit" => source_commit,
    "sourceManifestCommit" => source_manifest_commit,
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
      "workerBundleSha256" => WORKER_BUNDLE_SHA256,
      "illustratorJsxSha256" => ILLUSTRATOR_JSX_SHA256,
      "runnerComSha256" => RUNNER_COM_SHA256,
    },
    "sourceAssetProvenance" => {
      "repository" => "templete_generator",
      "branch" => git_output("branch", "--show-current"),
      "canonicalPath" => "templates/normal-03/#{VERSION}",
      "sourceAiSha256" => EXPECTED_AI_SHA256,
    },
    "localStaticValidation" => {
      "status" => "pass",
      "reportSha256" => sha256(
        File.join(LOCAL_STATIC_DIR, "local-static-guard-report.json"),
      ),
      "openDocumentsAfter" => 0,
    },
    "sourceReferenceValidation" => {
      "status" => "pass",
      "reportSha256" => sha256(SOURCE_DIFF_REPORT),
      "fixedRegionWhitePixels" => fixed_diff_pixels,
    },
    "vmLongValidation" => {
      "status" => "pass",
      "runId" => VM_RUN_ID,
      "logSha256" => sha256(VM_LOG),
      "metadataSha256" => sha256(VM_METADATA),
      "warnErrorFallbackCount" => 0,
    },
    "releaseEligibility" => false,
    "releaseReady" => false,
    "releaseApproved" => false,
    "activationPerformed" => false,
    "releaseState" => "GENERATOR_VISUAL_PASS",
    "knownGateFailures" => [
      "DEV Blob/DB/API Gate 4 E2E has not been completed",
      "same-version user visual approval has not yet been recorded",
    ],
    "allowedNextStep" =>
      "upload this exact bundle to a new DEV Blob prefix and insert an inactive DEV DB record",
  },
)

present_files = Dir.children(OUTPUT_DIR).sort
expected_files = (all_hashes.keys + ["manifest.json"]).sort
abort("unexpected DEV bundle files") unless
  (present_files - expected_files).empty?
abort("missing DEV bundle files") unless
  (expected_files - present_files).empty?

puts "normal-03 final DEV bundle prepared: #{OUTPUT_DIR}"
puts "source commit: #{source_commit}"
puts "source manifest commit: #{source_manifest_commit}"
puts "base AI SHA-256: #{EXPECTED_AI_SHA256}"
puts "bundle SHA-256: #{bundle_sha256}"
puts "files: #{all_hashes.length}"
