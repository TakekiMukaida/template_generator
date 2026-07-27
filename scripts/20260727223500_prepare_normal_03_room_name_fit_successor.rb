#!/usr/bin/env ruby
# frozen_string_literal: true

# normal-03 2026.07.27.1を上書きせず、物件名検証枠だけを修正する。

require "digest"
require "fileutils"
require "json"

ROOT = File.expand_path("..", __dir__)
TEMPLATE_ID = "normal-03"
PREDECESSOR_VERSION = "2026.07.27.1"
VERSION = "2026.07.27.2"
PREDECESSOR_DIR = File.join(
  ROOT,
  "templates",
  TEMPLATE_ID,
  PREDECESSOR_VERSION,
)
CANDIDATE_DIR = File.join(ROOT, "templates", TEMPLATE_ID, VERSION)
WORK_DIR = File.join(ROOT, "work", "#{TEMPLATE_ID}-#{VERSION}-candidate")
EXPECTED_AI_SHA256 =
  "97eb6cb45eaba8477d06d24be0f6d1a059fc972ebe7638b3bf8b5f896d1f6589"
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

predecessor_ai = File.join(PREDECESSOR_DIR, "base_templete.ai")
abort("predecessor is missing: #{PREDECESSOR_DIR}") unless
  File.directory?(PREDECESSOR_DIR)
abort("predecessor AI changed") unless
  sha256(predecessor_ai) == EXPECTED_AI_SHA256
abort("refusing to overwrite candidate: #{CANDIDATE_DIR}") if
  File.exist?(CANDIDATE_DIR)
abort("refusing to overwrite work directory: #{WORK_DIR}") if
  File.exist?(WORK_DIR)

temporary_dir = "#{CANDIDATE_DIR}.tmp-#{Process.pid}"
abort("temporary candidate already exists: #{temporary_dir}") if
  File.exist?(temporary_dir)
FileUtils.cp_r(PREDECESSOR_DIR, temporary_dir, preserve: true)

policy_path = File.join(temporary_dir, "text_layout_policy.config.json")
policy = read_json(policy_path)
room_name = policy.fetch("items").fetch("room_name")
abort("room_name must preserve source placement in predecessor") unless
  room_name.fetch("preserveSourceFramePlacement") == true
room_name["preserveSourceFramePlacement"] = false
write_json(policy_path, policy)

predecessor_provenance = read_json(
  File.join(PREDECESSOR_DIR, "provenance.json"),
)
provenance = predecessor_provenance.merge(
  "version" => VERSION,
  "predecessorVersion" => PREDECESSOR_VERSION,
  "predecessorAiSha256" => EXPECTED_AI_SHA256,
  "candidateAiSha256" => EXPECTED_AI_SHA256,
  "authoringScripts" => [
    "scripts/20260727223500_prepare_normal_03_room_name_fit_successor.rb",
  ],
  "authoringReports" => [
    "work/normal-03-#{VERSION}-candidate/room-name-fit-report.json",
  ],
  "policyChanges" => {
    "room_name.preserveSourceFramePlacement" => {
      "before" => true,
      "after" => false,
      "reason" =>
        "validate long one-line property names against the logical bounds",
    },
  },
  "localIllustratorRuntime" => { "status" => "pending" },
  "visualValidation" => { "status" => "pending" },
  "staticEvidence" => { "status" => "pending" },
  "commonRuntimeChanged" => false,
  "commonRuntimeChangedForThisVersion" => false,
  "runtimeRepositoryCommit" => RUNTIME_COMMIT,
  "windowsVmValidation" => "pending",
  "uploaded" => false,
  "activated" => false,
)
write_json(File.join(temporary_dir, "provenance.json"), provenance)

File.write(
  File.join(temporary_dir, "release-notes.md"),
  <<~MARKDOWN,
    # normal-03 #{VERSION} 物件名1行fit修正候補

    失敗候補 `#{PREDECESSOR_VERSION}` を上書きせず作成した
    immutable successor。

    - 元ネタ一致AI・白背景・間取り・m²・価格・完成予定日・Accessは
      `#{PREDECESSOR_VERSION}` と同一。
    - `room_name.preserveSourceFramePlacement`だけを`false`に変更し、
      長い1行物件名を元TextFrame幅ではなく論理枠で検証する。
    - 共通API・Worker・Illustrator runtimeとgracevista-01は変更しない。
    - ローカル、DEV VM、公開経路、有効化は未実施。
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
  "evidenceArtifacts" => {},
  "validation" => {
    "localIllustratorFixtures" => "pending",
    "gate1StaticIllustratorAudit" => "pending",
    "strictIllustratorAudit" => "pending",
    "pdfVisualInspection300Dpi" => "pending",
    "windowsVmIllustrator" => "pending",
    "publicRouteSmoke" => "pending",
  },
  "releaseEligibility" => false,
  "releaseReady" => false,
  "releaseApproved" => false,
  "activationPerformed" => false,
  "runtimeCommit" => RUNTIME_COMMIT,
  "devValidationStatus" => "source_candidate_validation_pending",
  "releaseState" => "SOURCE_CANDIDATE",
  "knownGateFailures" => [
    "local Illustrator fixtures and 300dpi comparison are pending",
    "DEV VM strict regression and public-route smoke are pending",
    "same-version user visual approval is pending",
  ],
)
write_json(File.join(temporary_dir, "manifest.json"), manifest)

FileUtils.mv(temporary_dir, CANDIDATE_DIR)
FileUtils.mkdir_p(WORK_DIR)
write_json(
  File.join(WORK_DIR, "room-name-fit-report.json"),
  {
    "status" => "pass",
    "version" => VERSION,
    "predecessorVersion" => PREDECESSOR_VERSION,
    "predecessorAiSha256Before" => EXPECTED_AI_SHA256,
    "predecessorAiSha256After" => sha256(predecessor_ai),
    "candidateAiSha256" => sha256(
      File.join(CANDIDATE_DIR, "base_templete.ai"),
    ),
    "policyChange" => {
      "name" => "room_name.preserveSourceFramePlacement",
      "before" => true,
      "after" => false,
    },
    "commonRuntimeChangedForThisVersion" => false,
    "gracevistaChanged" => false,
  },
)

puts "normal-03 #{VERSION} room-name fit successor prepared"
puts "AI SHA-256: #{EXPECTED_AI_SHA256}"
puts "candidate directory: #{CANDIDATE_DIR}"
