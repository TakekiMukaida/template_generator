#!/usr/bin/env ruby
# frozen_string_literal: true

# normal-03 2026.07.24.3の凍結sourceとローカル/DEV VM Illustrator証跡を
# 検証し、上書き不可のDEV intake bundleを作る。

require "digest"
require "fileutils"
require "json"
require "open3"

ROOT = File.expand_path("..", __dir__)
VERSION = "2026.07.24.3"
SOURCE_DIR = File.join(ROOT, "templates", "normal-03", VERSION)
WORK_DIR = File.join(ROOT, "work", "normal-03-2026.07.24.3-candidate")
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
  point-background-audit.json
].freeze
LOCAL_RUNS = {
  "normal" => File.join(WORK_DIR, "local-jobs", "normal-final-run-1", "output"),
  "long" => File.join(WORK_DIR, "local-jobs", "long-final-run-1", "output"),
}.freeze
VM_RUNS = {
  "normal" => {
    "runId" => "20260724114320-f4cfe2",
    "directory" => File.join(
      WORK_DIR,
      "evidence",
      "vm-final",
      "20260724114320-f4cfe2",
    ),
  },
  "long" => {
    "runId" => "20260724115307-10c187",
    "directory" => File.join(
      WORK_DIR,
      "evidence",
      "vm-final",
      "20260724115307-10c187",
    ),
  },
}.freeze
VM_RUN_REPORT = File.join(WORK_DIR, "evidence", "vm-final", "vm-final-runs.json")
VM_METADATA_VALIDATION = File.join(
  WORK_DIR,
  "evidence",
  "vm-final-metadata",
  "vm-final-metadata-validation.json",
)
DERIVED_FILES = %w[
  adjusted_text_bounds.json
  base_text_bounds.json
  base_templete_text_frame_metadata.json
  exporter-provenance.json
  inspection.json
].freeze
EXPECTED_AI_SHA256 =
  "708bd07f5248d107d47fc9f1355d2f093d31dfc239716ded9fea16452a2c4738"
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

def validate_adjusted!(path, label)
  adjusted = read_json(path)
  failures = adjusted.fetch("items").filter_map do |target, item|
    next if item["fits"] == true && item["warning"].nil?

    "#{target}: fits=#{item["fits"].inspect} warning=#{item["warning"].inspect}"
  end
  abort("#{label} adjusted failures: #{failures.join(' | ')}") unless failures.empty?
end

def validate_runtime_log!(path, label, long_case:)
  normalized = File.read(path).tr("\r", "\n")
  anomalies = normalized.lines.map(&:strip).select do |line|
    line.match?(/\A\[(?:ERROR|WARN)\]/i) ||
      line.match?(/fallback/i) ||
      line.match?(/(?:unmatched|missingTargetFiles|failed)=[1-9]/i) ||
      line.match?(/result=fail/i)
  end
  abort("#{label} log anomalies: #{anomalies.join(' | ')}") unless anomalies.empty?
  abort("#{label} image replacement incomplete") unless
    normalized.include?("[IMG] summary configured=4 matched=4 replaced=4")
  abort("#{label} plan replacement missing") unless
    normalized.include?("[PLAN][OK] placed asset into bounds")
  abort("#{label} cleanup missing") unless
    normalized.include?("[CLEANUP] closed document")
  if long_case
    abort("#{label} pipe_update missing") unless
      normalized.include?("component=pipe_update")
    abort("#{label} equipment count mismatch") unless
      normalized.include?("imported=11 skipped=0 moved=11")
  else
    abort("#{label} equipment count mismatch") unless
      normalized.include?("imported=9 skipped=0 moved=9")
  end
end

abort("source manifest is missing: #{SOURCE_MANIFEST}") unless
  File.file?(SOURCE_MANIFEST)
abort("refusing to overwrite existing DEV bundle: #{OUTPUT_DIR}") if
  File.exist?(OUTPUT_DIR)

source_manifest = read_json(SOURCE_MANIFEST)
abort("source templateId mismatch") unless source_manifest["templateId"] == "normal-03"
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
abort("fixed-text clearance contract mismatch") unless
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

LOCAL_RUNS.each do |name, directory|
  validate_adjusted!(
    File.join(directory, "adjusted_text_bounds.json"),
    "local #{name}",
  )
  validate_runtime_log!(
    File.join(directory, "inject_content_to_final_output.log"),
    "local #{name}",
    long_case: name == "long",
  )
end

vm_run_report = read_json(VM_RUN_REPORT)
abort("VM run report failed") unless vm_run_report["status"] == "pass"
VM_RUNS.each do |name, run|
  validate_adjusted!(
    File.join(run.fetch("directory"), "adjusted_text_bounds.json"),
    "DEV VM #{name}",
  )
  validate_runtime_log!(
    File.join(run.fetch("directory"), "inject_content_to_final_output.log"),
    "DEV VM #{name}",
    long_case: name == "long",
  )
  record = vm_run_report.fetch("records").find do |entry|
    entry["runId"] == run.fetch("runId")
  end
  abort("DEV VM #{name} cleanup failed") unless
    record && record.dig("remoteCleanup", "status") == "pass" &&
      record.dig("remoteCleanup", "afterCount").zero?
end

metadata_validation = read_json(VM_METADATA_VALIDATION)
abort("VM final metadata validation failed") unless
  metadata_validation["status"] == "pass" &&
    metadata_validation["expectedDynamicTextFrameCount"] == 14 &&
    metadata_validation["remoteCleanup"] == "pass" &&
    metadata_validation.fetch("checks").all? do |check|
      check["countPass"] && check["contentsMatch"] &&
        check["fits"] == true && check["warning"].nil?
    end &&
    metadata_validation.fetch("pointBackgroundChecks").all? do |check|
      check["contained"] && check["bottomPaddingPass"] &&
        check["bandClearancePass"]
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
    "localIllustratorValidation" => {
      "status" => "pass",
      "cases" => LOCAL_RUNS.keys,
    },
    "devVmIllustratorValidation" => {
      "status" => "pass",
      "cases" => VM_RUNS.transform_values { |run| run.fetch("runId") },
      "metadataValidationSha256" => sha256(VM_METADATA_VALIDATION),
      "remoteCleanup" => "pass",
    },
    "pointBackgroundValidation" => {
      "status" => "pass",
      "minimumBottomPaddingPt" => 1.25,
      "minimumBandClearancePt" => 1.25,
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
abort("unexpected DEV bundle files") unless (present_files - expected_files).empty?
abort("missing DEV bundle files") unless (expected_files - present_files).empty?

puts "normal-03 final DEV bundle prepared: #{OUTPUT_DIR}"
puts "source commit: #{source_commit}"
puts "source manifest commit: #{source_manifest_commit}"
puts "base AI SHA-256: #{EXPECTED_AI_SHA256}"
puts "bundle SHA-256: #{bundle_sha256}"
puts "files: #{all_hashes.length}"
