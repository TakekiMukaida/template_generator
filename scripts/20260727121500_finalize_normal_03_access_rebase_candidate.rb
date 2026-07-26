#!/usr/bin/env ruby
# frozen_string_literal: true

# Guard付きIllustrator編集の結果から、Access以外を現行DEV正本と同一に保った正本候補を作る。

require "digest"
require "fileutils"
require "json"

ROOT = File.expand_path("..", __dir__)
PREDECESSOR_VERSION = "2026.07.24.3"
VERSION = "2026.07.26.5"
PREDECESSOR_DIR = File.join(ROOT, "templates", "normal-03", PREDECESSOR_VERSION)
CANDIDATE_DIR = File.join(ROOT, "templates", "normal-03", VERSION)
WORK_DIR = File.join(ROOT, "work", "normal-03-#{VERSION}-candidate")
AUTHORING_DIR = File.join(WORK_DIR, "authoring")
FINAL_AI = File.join(AUTHORING_DIR, "base_templete-final.ai")
EXPECTED_PREDECESSOR_SHA256 =
  "708bd07f5248d107d47fc9f1355d2f093d31dfc239716ded9fea16452a2c4738"
RUNTIME_COMMIT = "28f3895fe27e70ae117e91972b9e1ae0efa56ae6"
ACCESS_POLICY = {
  "walking_time" => {
    "verticalAlign" => "BOTTOM",
    "respectConfiguredAccessVerticalAlign" => true,
    "minSize" => 8,
    "preserveSourceCharacterTransforms" => true,
    "reuseSourceFrame" => true,
    "preserveSourceFramePlacement" => false,
    "preserveSourceTextRuns" => true,
  },
  "station_name" => {
    "verticalAlign" => "MIDDLE",
    "respectConfiguredAccessVerticalAlign" => true,
    "minSize" => 9.5,
    "sizeStep" => 0.01,
    "reuseSourceFrame" => true,
    "preserveSourceFramePlacement" => false,
    "preserveSourceTextRuns" => true,
  },
}.freeze

def read_json(path)
  JSON.parse(File.read(path))
end

def write_json(path, payload)
  File.write(path, "#{JSON.pretty_generate(payload)}\n")
end

def sha256(path)
  Digest::SHA256.file(path).hexdigest
end

def verify_guard_report!(path)
  report = read_json(path)
  abort("authoring guard failed: #{path}") unless report["status"] == "pass"
  job = report.fetch("jobs").fetch(0)
  abort("authoring job failed: #{path}") unless
    job["status"] == "pass" &&
      job["inputChanged"] == false &&
      job["openDocumentsBefore"] == 0 &&
      job["openDocumentsAfter"] == 0
end

abort("refusing to overwrite candidate: #{CANDIDATE_DIR}") if
  File.exist?(CANDIDATE_DIR)
abort("final authoring AI is missing: #{FINAL_AI}") unless File.file?(FINAL_AI)
abort("predecessor AI changed") unless
  sha256(File.join(PREDECESSOR_DIR, "base_templete.ai")) ==
    EXPECTED_PREDECESSOR_SHA256
%w[
  run-access-layout-patch.report.json
  run-station-bound-resize.report.json
].each do |relative_path|
  verify_guard_report!(File.join(AUTHORING_DIR, relative_path))
end
%w[
  access-layout-patch-report.json
  station-bound-resize-report.json
].each do |relative_path|
  report = read_json(File.join(AUTHORING_DIR, relative_path))
  abort("authoring report failed: #{relative_path}") unless
    report["status"] == "pass"
end

temporary_dir = "#{CANDIDATE_DIR}.tmp-#{Process.pid}"
abort("temporary candidate already exists: #{temporary_dir}") if
  File.exist?(temporary_dir)
FileUtils.mkdir_p(temporary_dir)
Dir.children(PREDECESSOR_DIR).each do |relative_path|
  next if %w[
    base_templete.ai
    manifest.json
    provenance.json
    release-notes.md
    text_layout_policy.config.json
  ].include?(relative_path)

  FileUtils.cp_r(
    File.join(PREDECESSOR_DIR, relative_path),
    File.join(temporary_dir, relative_path),
    preserve: true,
  )
end
FileUtils.cp(FINAL_AI, File.join(temporary_dir, "base_templete.ai"), preserve: true)

policy = read_json(
  File.join(PREDECESSOR_DIR, "text_layout_policy.config.json"),
)
ACCESS_POLICY.each do |name, item_policy|
  policy.fetch("items")[name] = item_policy
end
write_json(File.join(temporary_dir, "text_layout_policy.config.json"), policy)

predecessor_provenance = read_json(
  File.join(PREDECESSOR_DIR, "provenance.json"),
)
candidate_ai_sha256 = sha256(File.join(temporary_dir, "base_templete.ai"))
provenance = predecessor_provenance.merge(
  "version" => VERSION,
  "sourceAi" => "templates/normal-03/#{VERSION}/base_templete.ai",
  "sourceAiSha256" => candidate_ai_sha256,
  "predecessorVersion" => PREDECESSOR_VERSION,
  "predecessorAiSha256" => EXPECTED_PREDECESSOR_SHA256,
  "authoringScripts" => [
    "scripts/20260726114121_patch_normal_03_access_layout.jsx",
    "scripts/20260725_set_normal_03_station_bound_bottom.jsx",
  ],
  "authoringReports" => [
    "work/normal-03-#{VERSION}-candidate/authoring/" \
    "access-layout-patch-report.json",
    "work/normal-03-#{VERSION}-candidate/authoring/" \
    "station-bound-resize-report.json",
  ],
  "derivedBundleBuilder" =>
    "scripts/20260727122000_build_normal_03_access_rebase_derived.rb",
  "localStaticAudit" => { "status" => "pending" },
  "sourceVisualDiff" => { "status" => "pending" },
  "localRuntime" => { "status" => "pending" },
  "devVmRuntime" => { "status" => "pending" },
  "commonRuntimeChangedForThisVersion" => false,
  "runtimeProfile" => "strict-named-contract-v1",
  "runtimeCommit" => RUNTIME_COMMIT,
)
write_json(File.join(temporary_dir, "provenance.json"), provenance)

File.write(
  File.join(temporary_dir, "release-notes.md"),
  <<~MARKDOWN,
    # normal-03 #{VERSION}

    - 現行DEV正本 #{PREDECESSOR_VERSION} を土台にした immutable candidate。
    - 駅名の論理枠下端を下げ、3〜5文字駅名の字形下端を揃える。
    - 徒歩枠を2桁へ拡張し、動的な「分」を右へ配置できるようにする。
    - Access以外のAI契約・sidecar・thumbnailは #{PREDECESSOR_VERSION} と同一。
    - 共通API・Worker・Illustrator runtimeは変更しない。
  MARKDOWN
)

predecessor_manifest = read_json(
  File.join(PREDECESSOR_DIR, "manifest.json"),
)
primary_file_names = predecessor_manifest.fetch("files").keys
sidecar_file_names = predecessor_manifest.fetch("sidecarFiles").keys
primary_hashes = primary_file_names.to_h do |relative_path|
  [relative_path, sha256(File.join(temporary_dir, relative_path))]
end
sidecar_hashes = sidecar_file_names.to_h do |relative_path|
  [relative_path, sha256(File.join(temporary_dir, relative_path))]
end
manifest = predecessor_manifest.merge(
  "version" => VERSION,
  "sourceCommit" => nil,
  "files" => primary_hashes,
  "sidecarFiles" => sidecar_hashes,
  "releaseEligibility" => false,
  "releaseReady" => false,
  "releaseApproved" => false,
  "activationPerformed" => false,
  "localIllustratorValidation" => "pending",
  "devVmIllustratorValidation" => "pending",
  "devVmFinalMetadataValidation" => "pending",
  "fullDevGate4Validation" => "pending",
  "runtimeCommit" => RUNTIME_COMMIT,
  "devValidationStatus" => "local_and_vm_validation_pending",
  "releaseState" => "SOURCE_CANDIDATE",
  "knownGateFailures" => [
    "sourceCommit-backed manifest validation is pending",
    "local Illustrator fixtures and 300dpi visual comparison are pending",
    "DEV Blob/DB/API Gate 4 E2E is pending",
    "same-version user visual approval is pending",
  ],
)
write_json(File.join(temporary_dir, "manifest.json"), manifest)

FileUtils.mv(temporary_dir, CANDIDATE_DIR)
puts "normal-03 #{VERSION} source candidate finalized"
puts "predecessor AI SHA-256: #{EXPECTED_PREDECESSOR_SHA256}"
puts "candidate AI SHA-256: #{candidate_ai_sha256}"
puts "candidate directory: #{CANDIDATE_DIR}"
