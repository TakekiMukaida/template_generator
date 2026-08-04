# frozen_string_literal: true

require "digest"
require "fileutils"
require "json"

ROOT = File.expand_path("..", __dir__)
VERSION = "2026.08.05.1"
PREDECESSOR_VERSION = "2026.08.04.1"
PREDECESSOR_DIR = File.join(ROOT, "templates", "normal-01", PREDECESSOR_VERSION)
CANDIDATE_DIR = File.join(ROOT, "templates", "normal-01", VERSION)
WORK_ROOT = File.join(ROOT, "work", "normal-01-v309-20260805")
PREDECESSOR_AI_SHA256 =
  "7b5d50b7bcb0bde5d484df9040925fa2277308ebba369773615c27d668603f00"
PIPE_UPDATE_SOURCE_AI_SHA256 =
  "0ac531144b9162afb211a02862209d55645272b871bf3aba7deb4b291d824761"
RUNTIME_COMMIT = "427e061e3f2c34cf07fe2d693c2d40b0da69f6e3"
EXCHANGE_COMPONENT_IDS = %w[
  system_kitchen
  unit_bath
  washstand
  toilet
  fittings
  dishwasher
  pipe_update
].freeze
COMPACT_SUFFIX = "__layout_7_compact"
SEVEN_ITEM_SLOTS = (1..7).map do |index|
  format("new_exchange.layout.7.item.%02d", index)
end.freeze

def read_json(path)
  JSON.parse(File.read(path))
end

def write_json(path, payload)
  File.write(path, JSON.pretty_generate(payload) + "\n")
end

def sha256(path)
  Digest::SHA256.file(path).hexdigest
end

def verify_build!(build_dir)
  required_files = %w[
    base_templete.ai
    build-report.json
    all-selected.pdf
    all-selected.png
    base-empty-output.png
  ]
  required_files.each do |filename|
    path = File.join(build_dir, filename)
    raise "Missing VM build output: #{path}" unless File.file?(path)
  end

  base_ai = File.join(build_dir, "base_templete.ai")
  raise "VM-built AI is unexpectedly small" if File.size(base_ai) < 50_000_000

  report = read_json(File.join(build_dir, "build-report.json"))
  raise "VM build report failed" unless report["status"] == "pass"
  raise "VM build did not complete" unless report["phase"] == "complete"
  raise "VM build inherited open documents" unless report.fetch("beforeDocuments").empty?
  raise "VM build left open documents" unless report.fetch("afterDocuments").empty?
  reopened = report.fetch("reopenedAudit")
  raise "Reopened AI audit failed" unless reopened["status"] == "pass"
  raise "Equipment output is not empty" unless reopened["outputItemCount"] == 0
  raise "Equipment output has child layers" unless reopened["outputLayerCount"] == 0
  raise "pipe_update was not imported" unless report.dig("pipeUpdate", "id") == "pipe_update"
  raise "Compact variant count mismatch" unless report.fetch("compactVariants").length == 7
  raise "Seven-item slot count mismatch" unless report.fetch("slots").length == 7

  report
end

build_dir = File.expand_path(ARGV.fetch(0))
raise "Predecessor bundle is missing: #{PREDECESSOR_DIR}" unless Dir.exist?(PREDECESSOR_DIR)
raise "Candidate already exists: #{CANDIDATE_DIR}" if File.exist?(CANDIDATE_DIR)
unless sha256(File.join(PREDECESSOR_DIR, "base_templete.ai")) == PREDECESSOR_AI_SHA256
  raise "Predecessor AI SHA-256 mismatch"
end
build_report = verify_build!(build_dir)

temporary_dir = File.join(
  File.dirname(CANDIDATE_DIR),
  ".#{File.basename(CANDIDATE_DIR)}.tmp-#{Process.pid}",
)
raise "Temporary candidate exists: #{temporary_dir}" if File.exist?(temporary_dir)

begin
  FileUtils.cp_r(PREDECESSOR_DIR, temporary_dir)
  candidate_ai = File.join(temporary_dir, "base_templete.ai")
  FileUtils.cp(File.join(build_dir, "base_templete.ai"), candidate_ai)
  candidate_ai_sha256 = sha256(candidate_ai)
  raise "Candidate AI unexpectedly matches predecessor" if candidate_ai_sha256 == PREDECESSOR_AI_SHA256

  canonical = read_json(File.join(temporary_dir, "canonical_render_contract.json"))
  dynamic_equipment = canonical.fetch("dynamicEquipment")
  dynamic_equipment["supportedItemIds"] = (
    dynamic_equipment.fetch("supportedItemIds") + ["pipe_update"]
  ).uniq
  write_json(File.join(temporary_dir, "canonical_render_contract.json"), canonical)

  equipment = read_json(File.join(temporary_dir, "equipment_slot_contract.json"))
  equipment["version"] = VERSION
  equipment["componentCounts"] = {
    "total" => 13,
    "items" => 10,
    "labels" => 3,
    "compactVariants" => 7,
    "libraryComponentLayers" => 20,
    "namedSlots" => 35,
    "maxSelectedItems" => 10,
  }
  exchange = equipment.dig("groups", "new_exchange")
  exchange["orderedItemComponentIds"] = EXCHANGE_COMPONENT_IDS
  exchange.fetch("itemSlotLayoutsByCount")["7"] = SEVEN_ITEM_SLOTS
  exchange["componentVariantSuffixBySelectedCount"] = { "7" => COMPACT_SUFFIX }
  exchange["variants"] = {
    "layout_7_compact" => {
      "scalePercent" => 78.0,
      "normalizationStage" => "illustrator_library_build",
      "runtimeScaling" => false,
      "componentIds" => EXCHANGE_COMPONENT_IDS,
    },
  }
  common_api = equipment.fetch("commonApi")
  common_api["supportedItemIds"] = (
    common_api.fetch("supportedItemIds") + ["pipe_update"]
  ).uniq
  common_api["unsupportedSourceItemIds"] = []
  common_api["unsupportedBehavior"] =
    "all declared common API equipment values are embedded; undeclared values fail as unknown"
  write_json(File.join(temporary_dir, "equipment_slot_contract.json"), equipment)

  equipment_audit = read_json(File.join(temporary_dir, "equipment-audit.config.json"))
  equipment_audit["outputJson"] =
    "../../../work/normal-01-v309-20260805/evidence/source-bundle-v309-equipment-audit.json"
  equipment_audit.dig("componentsByGroup", "new_exchange").replace(
    ["new_exchange_label"] +
      EXCHANGE_COMPONENT_IDS +
      EXCHANGE_COMPONENT_IDS.map { |component_id| component_id + COMPACT_SUFFIX },
  )
  equipment_audit.dig("slotsByGroup", "new_exchange").concat(SEVEN_ITEM_SLOTS)
  write_json(File.join(temporary_dir, "equipment-audit.config.json"), equipment_audit)

  %w[font property-version strict].each do |audit_name|
    filename = "#{audit_name}-audit.config.json"
    audit = read_json(File.join(temporary_dir, filename))
    audit["outputJson"] =
      "../../../work/normal-01-v309-20260805/evidence/source-bundle-v309-#{audit_name}-audit.json"
    write_json(File.join(temporary_dir, filename), audit)
  end

  fixed_equipment = read_json(
    File.join(temporary_dir, "fixed_equipment_layer_contract.json"),
  )
  fixed_equipment["version"] = VERSION
  write_json(
    File.join(temporary_dir, "fixed_equipment_layer_contract.json"),
    fixed_equipment,
  )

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
      "kind" => "add_embedded_pipe_update_and_seven_item_layout",
      "pipeUpdateSourceRepository" => "residential-flyer",
      "pipeUpdateSourceAi" => "storage/blob-assets/equipment-icons/pipe_update.ai",
      "pipeUpdateSourceAiSha256" => PIPE_UPDATE_SOURCE_AI_SHA256,
      "pipeUpdateStyle" => "remove source tile fill and normalize foreground vectors to CMYK white",
      "sevenItemCompactScalePercent" => 78.0,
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
        "normalizedRmse" => 0.0000163852,
        "psnrDb" => 130.414,
        "threshold8PercentChangedPixels" => 0,
      },
      "strictIllustratorAudit" => "pending",
      "equipmentContractAudit" => "pending",
      "propertyVersionAudit" => "pending",
      "fontAudit" => "pending",
      "namedContractBuild" => "pending",
      "runtimeFixtures" => "pending",
      "webApplicationE2e" => "pending",
      "visualApproval" => "pending",
    },
    "evidence" => {
      "root" => "work/normal-01-v309-20260805/evidence",
      "authoringVmRunId" => "20260804163002-d41c77",
    },
    "windowsVmValidation" => "authoring_build_pass_runtime_e2e_pending",
    "uploaded" => false,
    "activated" => false,
  }
  write_json(File.join(temporary_dir, "provenance.json"), provenance)

  release_notes = <<~MARKDOWN
    # normal-01 #{VERSION} pipe_update対応候補

    `#{PREDECESSOR_VERSION}` の文字・写真枠・間取り・帯・QR・既存設備を維持し、
    共通APIが受け付ける `pipe_update`（配管更新）をテンプレート内の設備ライブラリへ追加する。

    - `pipe_update` 原本の緑背景を非表示化し、図柄を既存設備と同じCMYK白へ正規化する。
    - 新規交換7項目を2段で配置する専用スロットと、78%の事前生成済みベクターバリアントを追加する。
    - runtimeでの拡大縮小は行わず、共通runtimeは変更しない。
    - Windows DEV VMのIllustratorで編集、PDF互換保存、再オープン、空出力を確認済み。
    - v308との空テンプレート視覚比較は8%閾値で変更0画素。
    - Blob upload、DEV DB登録、runtime E2E、WebアプリE2E、視覚承認、有効化は未実施。
    - 前版、Blob、DEV DB公開行は上書きしない。
  MARKDOWN
  File.write(File.join(temporary_dir, "release-notes.md"), release_notes)

  manifest = read_json(File.join(temporary_dir, "manifest.json"))
  manifest["version"] = VERSION
  manifest["sourceCommit"] = nil
  manifest["sourceCommitPending"] = true
  manifest["sourceAiSha256"] = candidate_ai_sha256
  manifest.fetch("capabilities")["supportedEquipmentItems"] = 10
  manifest.fetch("validation").merge!(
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
    "localVisualReview" => "generator_static_pass",
    "windowsVmIllustrator" => "authoring_build_pass_runtime_e2e_pending",
    "publicRouteSmoke" => "not_run",
  )
  manifest["releaseEligibility"] = false
  manifest["releaseReady"] = false
  manifest["releaseApproved"] = false
  manifest["activationPerformed"] = false
  manifest["uploaded"] = false
  manifest["sharedRuntimeChanged"] = false
  manifest["runtimeCommit"] = RUNTIME_COMMIT
  manifest["devValidationStatus"] = "source_candidate"
  manifest["releaseState"] = "SOURCE_CANDIDATE"
  manifest["knownGateFailures"] = [
    "source commit pinning is pending",
    "strict source-bundle and named-contract audits are pending",
    "Windows DEV VM pipe_update=true runtime E2E is pending",
    "Web application pipe_update=true E2E is pending",
    "same-version user visual approval is pending",
    "same-version DEV activation approval is pending",
  ]
  manifest.fetch("files").keys.each do |filename|
    manifest["files"][filename] = sha256(File.join(temporary_dir, filename))
  end
  manifest.fetch("sidecarFiles").keys.each do |filename|
    manifest["sidecarFiles"][filename] = sha256(File.join(temporary_dir, filename))
  end
  write_json(File.join(temporary_dir, "manifest.json"), manifest)

  FileUtils.mv(temporary_dir, CANDIDATE_DIR)

  evidence_dir = File.join(WORK_ROOT, "evidence", "generator-vm")
  FileUtils.mkdir_p(evidence_dir)
  %w[
    build-report.json
    all-selected.pdf
    all-selected.png
    base-empty-output.png
  ].each do |filename|
    FileUtils.cp(File.join(build_dir, filename), File.join(evidence_dir, filename))
  end
  write_json(
    File.join(evidence_dir, "artifact-sha256.json"),
    Dir.glob("*", base: evidence_dir).sort.to_h do |filename|
      [filename, sha256(File.join(evidence_dir, filename))]
    end,
  )

  puts JSON.generate(
    "status" => "pass",
    "candidateDir" => CANDIDATE_DIR,
    "candidateAiSha256" => candidate_ai_sha256,
    "buildReportStatus" => build_report.fetch("status"),
  )
rescue StandardError
  FileUtils.rm_rf(temporary_dir) if File.exist?(temporary_dir)
  raise
end
