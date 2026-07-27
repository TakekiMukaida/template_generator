#!/usr/bin/env ruby
# frozen_string_literal: true

# 現行版を上書きせず、既知の元ネタ一致版を新しい後継候補として復元する。

require "digest"
require "fileutils"
require "json"

ROOT = File.expand_path("..", __dir__)
TEMPLATE_ID = "normal-03"
ACTIVE_VERSION = "2026.07.26.6"
RECOVERY_SOURCE_VERSION = "2026.07.26.4"
VERSION = "2026.07.27.1"
ACTIVE_DIR = File.join(ROOT, "templates", TEMPLATE_ID, ACTIVE_VERSION)
RECOVERY_SOURCE_DIR = File.join(
  ROOT,
  "templates",
  TEMPLATE_ID,
  RECOVERY_SOURCE_VERSION,
)
CANDIDATE_DIR = File.join(ROOT, "templates", TEMPLATE_ID, VERSION)
WORK_DIR = File.join(ROOT, "work", "#{TEMPLATE_ID}-#{VERSION}-candidate")
ACTIVE_AI_SHA256 =
  "1a81e5b50266865e4b57e2f833a5aca4d1469527e3ee9b3689684f55f8182ad0"
RECOVERY_AI_SHA256 =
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

active_ai = File.join(ACTIVE_DIR, "base_templete.ai")
recovery_ai = File.join(RECOVERY_SOURCE_DIR, "base_templete.ai")
abort("active version is missing: #{ACTIVE_DIR}") unless
  File.directory?(ACTIVE_DIR)
abort("recovery source is missing: #{RECOVERY_SOURCE_DIR}") unless
  File.directory?(RECOVERY_SOURCE_DIR)
abort("active AI changed") unless sha256(active_ai) == ACTIVE_AI_SHA256
abort("recovery source AI changed") unless
  sha256(recovery_ai) == RECOVERY_AI_SHA256
abort("refusing to overwrite candidate: #{CANDIDATE_DIR}") if
  File.exist?(CANDIDATE_DIR)
abort("refusing to overwrite work directory: #{WORK_DIR}") if
  File.exist?(WORK_DIR)

temporary_dir = "#{CANDIDATE_DIR}.tmp-#{Process.pid}"
abort("temporary candidate already exists: #{temporary_dir}") if
  File.exist?(temporary_dir)

FileUtils.cp_r(RECOVERY_SOURCE_DIR, temporary_dir, preserve: true)

recovery_provenance = read_json(
  File.join(RECOVERY_SOURCE_DIR, "provenance.json"),
)
provenance = recovery_provenance.merge(
  "version" => VERSION,
  "predecessorVersion" => ACTIVE_VERSION,
  "predecessorAiSha256" => ACTIVE_AI_SHA256,
  "recoverySourceVersion" => RECOVERY_SOURCE_VERSION,
  "recoverySourceAiSha256" => RECOVERY_AI_SHA256,
  "candidateAiSha256" => RECOVERY_AI_SHA256,
  "repairLineage" => (
    recovery_provenance.fetch("repairLineage", []) + [VERSION]
  ).uniq,
  "authoringScripts" => [
    "scripts/20260727211000_prepare_normal_03_source_parity_recovery.rb",
  ],
  "authoringReports" => [
    "work/normal-03-#{VERSION}-candidate/recovery-source-report.json",
  ],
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
    # normal-03 #{VERSION} 元ネタ文字組み復元候補

    現行DEV版 `#{ACTIVE_VERSION}` を上書きせず、元ネタ一致済みの
    `#{RECOVERY_SOURCE_VERSION}` を corrective source として作成した
    immutable successor。

    - 物件名を1行へ戻し、入力改行を半角空白へ畳む。
    - おすすめポイントの白背景2枚を元ネタの寸法・位置へ戻す。
    - 間取り、販売価格、完成予定日の元文字runと文字変形を復元する。
    - 専有面積の固定 `m²` アウトラインを復元する。
    - `.26.4` で合格済みの駅名・徒歩8/10/12/19/99分のAccess配置を維持する。
    - 共通API・Worker・Illustrator runtimeとgracevista-01は変更しない。
    - ローカル、DEV VM、公開経路、有効化は未実施。
  MARKDOWN
)

recovery_manifest = read_json(
  File.join(RECOVERY_SOURCE_DIR, "manifest.json"),
)
primary_hashes = recovery_manifest.fetch("files").keys.to_h do |relative_path|
  [relative_path, sha256(File.join(temporary_dir, relative_path))]
end
sidecar_hashes = recovery_manifest.fetch("sidecarFiles").keys.to_h do |relative_path|
  [relative_path, sha256(File.join(temporary_dir, relative_path))]
end
manifest = recovery_manifest.merge(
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
  File.join(WORK_DIR, "recovery-source-report.json"),
  {
    "status" => "pass",
    "version" => VERSION,
    "predecessorVersion" => ACTIVE_VERSION,
    "predecessorAiSha256Before" => ACTIVE_AI_SHA256,
    "predecessorAiSha256After" => sha256(active_ai),
    "recoverySourceVersion" => RECOVERY_SOURCE_VERSION,
    "recoverySourceAiSha256Before" => RECOVERY_AI_SHA256,
    "recoverySourceAiSha256After" => sha256(recovery_ai),
    "candidateAiSha256" => sha256(
      File.join(CANDIDATE_DIR, "base_templete.ai"),
    ),
    "commonRuntimeChangedForThisVersion" => false,
    "gracevistaChanged" => false,
  },
)

puts "normal-03 #{VERSION} source-parity recovery candidate prepared"
puts "active AI SHA-256: #{ACTIVE_AI_SHA256}"
puts "recovery AI SHA-256: #{RECOVERY_AI_SHA256}"
puts "candidate directory: #{CANDIDATE_DIR}"
