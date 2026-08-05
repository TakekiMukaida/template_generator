# frozen_string_literal: true

require "digest"
require "fileutils"
require "json"
require "pathname"
require "tmpdir"

ROOT = Pathname.new(__dir__).join("..").expand_path
RESIDENTIAL_ROOT = ROOT.join("../residential-flyer").expand_path
VERSION = "2026.08.05.3"
PREDECESSOR_VERSION = "2026.08.05.1"
PREDECESSOR_AI_SHA256 =
  "e9395702f4165b5d2b047e5b45f1eb4c5f120ac175457a688c72daaf14282a5e"
EXPECTED_SCALE_PERCENT = 90.0
RUNTIME_COMMIT = "427e061e3f2c34cf07fe2d693c2d40b0da69f6e3"
AUTHORING_VM_RUN_ID = "20260805131102-a1cc1c"
RESIZED_COMPONENT_IDS = %w[
  system_kitchen
  unit_bath
  washstand
  toilet
  fittings
  dishwasher
  pipe_update
].freeze
WORK_ROOT = ROOT.join("work/normal-01-v311-20260805")
PREDECESSOR_DIR = WORK_ROOT.join("predecessor-source", PREDECESSOR_VERSION)
TARGET_DIR = ROOT.join("templates/normal-01", VERSION)
EVIDENCE_ROOT = WORK_ROOT.join("evidence")
GENERATOR_VM_ROOT = EVIDENCE_ROOT.join("generator-vm")
VM_OUTPUT_ROOT = RESIDENTIAL_ROOT.join(
  "outputs/illustrator-adhoc",
  AUTHORING_VM_RUN_ID,
)

def read_json(path)
  JSON.parse(path.read)
end

def write_json(path, payload)
  path.write("#{JSON.pretty_generate(payload)}\n")
end

def sha256(path)
  Digest::SHA256.file(path).hexdigest
end

def validate_build_report!(report)
  raise "VM build report failed" unless report["status"] == "pass"
  raise "VM build did not complete" unless report["phase"] == "complete"
  raise "VM build inherited open documents" unless report.fetch("beforeDocuments").empty?
  raise "VM build left open documents" unless report.fetch("afterDocuments").empty?
  raise "VM reopen audit failed" unless report.dig("reopenedAudit", "status") == "pass"
  reports = report.fetch("resizedComponents")
  raise "resized component IDs mismatch" unless
    reports.map { |entry| entry.fetch("componentId") } == RESIZED_COMPONENT_IDS
  reports.each do |entry|
    raise "scale mismatch: #{entry.fetch("componentId")}" unless
      entry.fetch("scalePercent") == EXPECTED_SCALE_PERCENT &&
        (entry.fetch("widthRatio") - 0.9).abs <= 0.001 &&
        (entry.fetch("heightRatio") - 0.9).abs <= 0.001
    raise "center changed: #{entry.fetch("componentId")}" unless
      (entry.dig("before", "centerX") - entry.dig("after", "centerX")).abs <= 0.01 &&
        (entry.dig("before", "centerY") - entry.dig("after", "centerY")).abs <= 0.01
  end
  raise "untouched components changed" unless
    report.fetch("untouchedBefore") == report.fetch("untouchedAfter") &&
      report.fetch("untouchedBefore") ==
        report.dig("reopenedAudit", "untouchedBounds")
  raise "equipment output is not empty" unless
    report.dig("reopenedAudit", "output", "pageItemCount").zero? &&
      report.dig("reopenedAudit", "output", "layerCount").zero?
end

def update_manifest!(directory, candidate_ai_sha256)
  manifest_path = directory.join("manifest.json")
  manifest = read_json(manifest_path)
  manifest["version"] = VERSION
  manifest["sourceCommit"] = nil
  manifest["sourceCommitPending"] = true
  manifest["sourceAiSha256"] = candidate_ai_sha256
  manifest["releaseEligibility"] = false
  manifest["releaseReady"] = false
  manifest["releaseApproved"] = false
  manifest["activationPerformed"] = false
  manifest["uploaded"] = false
  manifest["sharedRuntimeChanged"] = false
  manifest["runtimeCommit"] = RUNTIME_COMMIT
  manifest["devValidationStatus"] = "source_candidate"
  manifest["releaseState"] = "SOURCE_CANDIDATE"
  manifest["validation"] = {
    "releaseContract" => "pass",
    "strictIllustratorAudit" => "pending",
    "equipmentContractAudit" => "pending",
    "propertyVersionAudit" => "pending",
    "fontAudit" => "pending",
    "namedContractBuild" => "pending",
    "canonicalFixtures" => "pending",
    "fullCapabilityFixture" => "pending",
    "emptyOptionalFixture" => "pending",
    "warnings" => nil,
    "errors" => nil,
    "fallbacks" => nil,
    "localVisualReview" => "generator_empty_visual_pass",
    "windowsVmIllustrator" => "authoring_build_pass_runtime_e2e_pending",
    "publicRouteSmoke" => "not_run",
  }
  manifest["knownGateFailures"] = [
    "source commit pinning is pending",
    "strict source-bundle and named-contract audits are pending",
    "Windows DEV VM equipment matrix runtime E2E is pending",
    "same-version user visual approval is pending",
    "same-version DEV activation approval is pending",
  ]
  manifest.fetch("files").keys.each do |filename|
    manifest["files"][filename] = sha256(directory.join(filename))
  end
  manifest.fetch("sidecarFiles").keys.each do |filename|
    manifest["sidecarFiles"][filename] = sha256(directory.join(filename))
  end
  write_json(manifest_path, manifest)
end

def update_source_files!(directory, candidate_ai_sha256)
  equipment_path = directory.join("equipment_slot_contract.json")
  equipment = read_json(equipment_path)
  equipment["version"] = VERSION
  equipment["status"] = "local_illustrator_complete_vm_pending"
  write_json(equipment_path, equipment)

  equipment_audit_path = directory.join("equipment-audit.config.json")
  equipment_audit = read_json(equipment_audit_path)
  equipment_audit["outputJson"] =
    "../../../work/normal-01-v311-20260805/evidence/static-audits/equipment-audit.json"
  write_json(equipment_audit_path, equipment_audit)

  provenance = {
    "schemaVersion" => 1,
    "templateId" => "normal-01",
    "runtimeTemplateKey" => "normal-01",
    "version" => VERSION,
    "predecessorVersion" => PREDECESSOR_VERSION,
    "sourceAi" => "templates/normal-01/#{PREDECESSOR_VERSION}/base_templete.ai",
    "sourceAiSha256" => PREDECESSOR_AI_SHA256,
    "candidateAi" => "templates/normal-01/#{VERSION}/base_templete.ai",
    "candidateAiSha256" => candidate_ai_sha256,
    "sourceAiUnchanged" => false,
    "sourceCommitBacked" => false,
    "sourceCommit" => nil,
    "transformation" => {
      "kind" => "scale_embedded_normal_equipment_safe_area",
      "componentIds" => RESIZED_COMPONENT_IDS,
      "scalePercent" => EXPECTED_SCALE_PERCENT,
      "allNormalComponentsPreScaled" => true,
      "sevenItemCompactVariantsUnchanged" => true,
      "runtimeScaling" => false,
      "sharedRuntimeChanged" => false,
    },
    "runtime" => {
      "repository" => "residential-flyer",
      "observedCommit" => RUNTIME_COMMIT,
      "commonRuntimeChangedForThisVersion" => false,
      "runtimeProfile" => "strict-named-contract-v1",
    },
    "localValidation" => {
      "releaseContract" => "pass",
      "authoringVmBuild" => "pass",
      "authoringVmReopenAudit" => "pass",
      "emptyBaseVisualRegression" => {
        "status" => "pass",
        "threshold8PercentChangedPixels" => 0,
      },
      "equipmentMatrixRuntimeFixtures" => "pending",
      "strictIllustratorAudit" => "pending",
      "equipmentContractAudit" => "pending",
      "propertyVersionAudit" => "pending",
      "fontAudit" => "pending",
      "namedContractBuild" => "pending",
      "runtimeFixtures" => "pending",
      "webApplicationE2e" => "user_operated_pending",
      "visualApproval" => "pending",
    },
    "evidence" => {
      "root" => "work/normal-01-v311-20260805/evidence",
      "authoringVmRunId" => AUTHORING_VM_RUN_ID,
      "v310RuntimeMatrixReport" =>
        "../residential-flyer/output/pdf/normal-01-2026.08.05.2-equipment-matrix/release-gate.json",
    },
    "windowsVmValidation" => "authoring_build_pass_runtime_e2e_pending",
    "uploaded" => false,
    "activated" => false,
  }
  write_json(directory.join("provenance.json"), provenance)

  release_notes = <<~MARKDOWN
    # normal-01 #{VERSION} 通常版設備の安全域修正候補

    `#{PREDECESSOR_VERSION}`を上書きせず、4〜6項目配置で通常版設備が
    `equipment_embedded_region_overflow`になる組み合わせをまとめて修正する。

    - `system_kitchen`、`unit_bath`、`washstand`、`toilet`、`fittings`、`dishwasher`、
      `pipe_update`を
      中心位置を維持したまま90%へ事前縮小する。
    - 7項目用のcompact variant 7種は変更しない。
    - runtimeでの拡大縮小や共通API・Worker・Illustrator runtime変更は行わない。
    - Windows DEV VMで保存後に再オープンし、未変更8設備のbounds一致と空outputを確認済み。
    - v310との空テンプレート300dpi比較は8%閾値で変更0画素。
    - v310実機matrixでは元のWeb失敗入力、7項目、全設備、pipeなし回帰は成功したが、
      5項目の`fittings`が領域外となったためv310を最終候補にしない。
    - v311のruntime E2E、Blob upload、DEV DB登録、視覚承認、有効化は未実施。
  MARKDOWN
  directory.join("release-notes.md").write(release_notes)
end

raise "Predecessor bundle is missing: #{PREDECESSOR_DIR}" unless PREDECESSOR_DIR.directory?
raise "Target bundle already exists: #{TARGET_DIR}" if TARGET_DIR.exist?
raise "VM output is missing: #{VM_OUTPUT_ROOT}" unless VM_OUTPUT_ROOT.directory?

FileUtils.mkdir_p(GENERATOR_VM_ROOT)
%w[base_templete.ai base-empty-output.png build-report.json].each do |filename|
  source = VM_OUTPUT_ROOT.join(filename)
  raise "VM artifact is missing: #{source}" unless source.file?

  FileUtils.cp(source, GENERATOR_VM_ROOT.join(filename))
end
build_report = read_json(GENERATOR_VM_ROOT.join("build-report.json"))
validate_build_report!(build_report)
candidate_ai = GENERATOR_VM_ROOT.join("base_templete.ai")
candidate_ai_sha256 = sha256(candidate_ai)
raise "Candidate AI unexpectedly matches predecessor" if
  candidate_ai_sha256 == PREDECESSOR_AI_SHA256

Dir.mktmpdir("normal-01-v311-") do |temporary_root|
  temporary_directory = Pathname.new(temporary_root).join(VERSION)
  FileUtils.cp_r(PREDECESSOR_DIR, temporary_directory)
  FileUtils.cp(candidate_ai, temporary_directory.join("base_templete.ai"))
  update_source_files!(temporary_directory, candidate_ai_sha256)
  update_manifest!(temporary_directory, candidate_ai_sha256)
  FileUtils.mkdir_p(TARGET_DIR.parent)
  FileUtils.mv(temporary_directory, TARGET_DIR)
end

puts JSON.pretty_generate(
  "status" => "source_candidate_created",
  "version" => VERSION,
  "targetDirectory" => TARGET_DIR.to_s,
  "candidateAiSha256" => candidate_ai_sha256,
  "sourceCommitPending" => true,
  "sharedRuntimeChanged" => false,
  "authoringVmRunId" => AUTHORING_VM_RUN_ID,
)
