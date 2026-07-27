#!/usr/bin/env ruby
# frozen_string_literal: true

# Guard付きレイヤー復元結果から、2026.07.26.6のimmutable正本候補を作る。

require "digest"
require "fileutils"
require "json"

ROOT = File.expand_path("..", __dir__)
PREDECESSOR_VERSION = "2026.07.26.5"
VERSION = "2026.07.26.6"
PREDECESSOR_DIR = File.join(ROOT, "templates", "normal-03", PREDECESSOR_VERSION)
CANDIDATE_DIR = File.join(ROOT, "templates", "normal-03", VERSION)
WORK_DIR = File.join(ROOT, "work", "normal-03-#{VERSION}-candidate")
AUTHORING_DIR = File.join(WORK_DIR, "authoring")
FINAL_AI = File.join(AUTHORING_DIR, "base_templete-final.ai")
EXPECTED_PREDECESSOR_SHA256 =
  "3ec37b797d34badb23a2e0bc5bdc84f3afa2520431318561a56def1547620354"
RUNTIME_COMMIT = "28f3895fe27e70ae117e91972b9e1ae0efa56ae6"

def read_json(path)
  JSON.parse(File.read(path))
end

def write_json(path, payload)
  File.write(path, "#{JSON.pretty_generate(payload)}\n")
end

def sha256(path)
  Digest::SHA256.file(path).hexdigest
end

abort("refusing to overwrite candidate: #{CANDIDATE_DIR}") if
  File.exist?(CANDIDATE_DIR)
abort("final authoring AI is missing: #{FINAL_AI}") unless File.file?(FINAL_AI)
abort("predecessor AI changed") unless
  sha256(File.join(PREDECESSOR_DIR, "base_templete.ai")) ==
    EXPECTED_PREDECESSOR_SHA256

guard_path = File.join(
  AUTHORING_DIR,
  "run-restore-layer-state.report.json",
)
guard = read_json(guard_path)
job = guard.fetch("jobs").fetch(0)
abort("layer-state guard failed") unless
  guard["status"] == "pass" &&
    job["status"] == "pass" &&
    job["inputChanged"] == false &&
    job["openDocumentsBefore"] == 0 &&
    job["openDocumentsAfter"] == 0
restore_report = read_json(
  File.join(AUTHORING_DIR, "restore-layer-state-report.json"),
)
abort("layer-state restore report failed") unless
  restore_report["status"] == "pass" &&
    restore_report.fetch("hiddenLayers").all? do |layer|
      layer["visible"] == false && layer["printable"] == false
    end &&
    restore_report.fetch("outputLayers").all? do |layer|
      layer["visible"] == true &&
        layer["printable"] == true &&
        layer["pageItemCount"].zero? &&
        layer["childLayerCount"].zero?
    end

temporary_dir = "#{CANDIDATE_DIR}.tmp-#{Process.pid}"
abort("temporary candidate already exists: #{temporary_dir}") if
  File.exist?(temporary_dir)
FileUtils.cp_r(PREDECESSOR_DIR, temporary_dir, preserve: true)
FileUtils.cp(FINAL_AI, File.join(temporary_dir, "base_templete.ai"), preserve: true)

candidate_ai_sha256 = sha256(File.join(temporary_dir, "base_templete.ai"))
predecessor_provenance = read_json(
  File.join(PREDECESSOR_DIR, "provenance.json"),
)
provenance = predecessor_provenance.merge(
  "version" => VERSION,
  "sourceAi" => "templates/normal-03/#{VERSION}/base_templete.ai",
  "sourceAiSha256" => candidate_ai_sha256,
  "predecessorVersion" => PREDECESSOR_VERSION,
  "predecessorAiSha256" => EXPECTED_PREDECESSOR_SHA256,
  "authoringScripts" => [
    "scripts/20260726114121_patch_normal_03_access_layout.jsx",
    "scripts/20260725_set_normal_03_station_bound_bottom.jsx",
    "scripts/20260726160500_copy_normal_03_with_restored_layer_state.jsx",
  ],
  "authoringReports" => [
    "work/normal-03-2026.07.26.5-candidate/authoring/" \
    "access-layout-patch-report.json",
    "work/normal-03-2026.07.26.5-candidate/authoring/" \
    "station-bound-resize-report.json",
    "work/normal-03-#{VERSION}-candidate/authoring/" \
    "restore-layer-state-report.json",
  ],
  "derivedBundleBuilder" =>
    "scripts/20260727131000_build_normal_03_layer_state_derived.rb",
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

    - 失敗候補 #{PREDECESSOR_VERSION} を上書きせずに作成した immutable successor。
    - Access座標・文字枠・policyは #{PREDECESSOR_VERSION} と同一。
    - strict正本契約に従い、authoring/debug layerを非表示・非印刷へ戻す。
    - 空のproperty-version/equipment output layerを表示・印刷へ戻す。
    - 共通API・Worker・Illustrator runtimeは変更しない。
  MARKDOWN
)

predecessor_manifest = read_json(
  File.join(PREDECESSOR_DIR, "manifest.json"),
)
primary_hashes = predecessor_manifest.fetch("files").keys.to_h do |relative_path|
  [relative_path, sha256(File.join(temporary_dir, relative_path))]
end
sidecar_hashes = predecessor_manifest.fetch("sidecarFiles").keys.to_h do |relative_path|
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
