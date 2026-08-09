#!/usr/bin/env ruby
# frozen_string_literal: true

# gracevista-3の既存契約を継承し、設備10件対応のsource bundleを固定する。

require "digest"
require "fileutils"
require "json"
require "pathname"

ROOT = Pathname(__dir__).parent
SOURCE_DIR = ROOT.join("templates/gracevista-3/2026.07.29.13")
TARGET_DIR = ROOT.join("templates/gracevista-3/2026.08.08.1")
VERSION = "2026.08.08.1"
INPUT_SHA = "0c2c1249015dbae9ce05884c03902728902bf64435311fdd6fc6f80b70725abd"
PIPE_UPDATE_SHA = "0ac531144b9162afb211a02862209d55645272b871bf3aba7deb4b291d824761"
RUNTIME_COMMIT = "9f9f7fb8c70b0dad42f0f76d0e24f9006d6b91f7"
COMPACT_SUFFIX = "__layout_7_compact"
CURRENT_EQUIPMENT_ITEM_IDS = %w[
  system_kitchen
  unit_bath
  washstand
  toilet
  fittings
  dishwasher
  pipe_update
  all_wallpaper
  flooring
  house_cleaning
].freeze
EXCHANGE_COMPONENT_IDS = CURRENT_EQUIPMENT_ITEM_IDS.first(7).freeze
SEVEN_ITEM_SLOT_NAMES = (1..7).map do |index|
  format("new_exchange.layout.7.item.%02d", index)
end.freeze

def sha256(path)
  Digest::SHA256.file(path).hexdigest
end

def read_json(path)
  JSON.parse(path.read)
end

def write_json(path, payload)
  path.write("#{JSON.pretty_generate(payload)}\n")
end

candidate_ai = TARGET_DIR.join("base_templete.ai")
abort("candidate AI is missing") unless candidate_ai.file?
candidate_ai_sha = sha256(candidate_ai)
abort("candidate AI must differ from predecessor") if candidate_ai_sha == INPUT_SHA

%w[
  canonical_render_contract.json
  image_replace.config.json
  text_layout_policy.config.json
  thumbnail.jpg
].each do |name|
  FileUtils.cp(SOURCE_DIR.join(name), TARGET_DIR.join(name), preserve: true)
end

%w[
  fixed_equipment_layer_contract.json
  image_layer_contract.json
].each do |name|
  payload = read_json(SOURCE_DIR.join(name))
  payload["version"] = VERSION
  write_json(TARGET_DIR.join(name), payload)
end

equipment = read_json(SOURCE_DIR.join("equipment_slot_contract.json"))
equipment["status"] = "local_illustrator_candidate"
equipment["version"] = VERSION
equipment["componentArtworkSource"] =
  "Gracevista-3 authored vectors plus the current residential pipe_update vector asset"
equipment["componentCounts"] = {
  "total" => 13,
  "items" => 10,
  "labels" => 3,
  "compactVariants" => 7,
  "libraryComponentLayers" => 20,
  "namedSlots" => 35,
  "maxSelectedItems" => 10,
}
exchange_group = equipment.dig("groups", "new_exchange")
exchange_group["orderedItemComponentIds"] = EXCHANGE_COMPONENT_IDS
exchange_group["itemSlots"] =
  (exchange_group.fetch("itemSlots") + SEVEN_ITEM_SLOT_NAMES).uniq
exchange_group["itemSlotLayoutsByCount"]["7"] = SEVEN_ITEM_SLOT_NAMES
exchange_group["componentVariantSuffixBySelectedCount"] = {
  "7" => COMPACT_SUFFIX,
}
exchange_group["variants"] = {
  "layout_7_compact" => {
    "scalePercent" => 70.0,
    "normalizationStage" => "illustrator_library_build",
    "runtimeScaling" => false,
    "componentIds" => EXCHANGE_COMPONENT_IDS,
  },
}
equipment["commonApi"] = {
  "groupIds" => %w[new_exchange new_replace other],
  "allItemIds" => CURRENT_EQUIPMENT_ITEM_IDS,
  "supportedItemIds" => CURRENT_EQUIPMENT_ITEM_IDS,
  "unsupportedItemIds" => [],
}
equipment["rules"]["libraryArtworkMayBeOutsideArtboard"] = true
equipment["rules"]["libraryLocation"] = "fully right of the artboard"
equipment["rules"]["unknownSelectedComponent"] = "error"
equipment["runtimeReady"] = true
equipment["releaseReady"] = false
write_json(TARGET_DIR.join("equipment_slot_contract.json"), equipment)

gate1 = read_json(SOURCE_DIR.join("gate1.config.json"))
gate1["version"] = VERSION
gate1["releaseReady"] = false
write_json(TARGET_DIR.join("gate1.config.json"), gate1)

provenance = read_json(SOURCE_DIR.join("provenance.json"))
provenance["version"] = VERSION
provenance["immediatePredecessor"] = {
  "version" => "2026.07.29.13",
  "sha256" => INPUT_SHA,
  "releaseState" => "STATIC_PASS_VM_PENDING",
}
provenance["sourceCandidate"] = {
  "relativePath" => "templates/gracevista-3/#{VERSION}/base_templete.ai",
  "sha256" => candidate_ai_sha,
  "sizeBytes" => candidate_ai.size,
  "status" => "saved_closed_reopened_equipment10_candidate",
}
provenance["conversion"] = {
  "mode" => "template_only_pipe_update_and_seven_item_compact_layout",
  "sourceSaved" => false,
  "candidateSaveCountForThisVersion" => 1,
  "reopened" => true,
  "canonicalMeaningChanged" => false,
  "sharedRuntimeChanged" => false,
  "commonApiChanged" => true,
  "apiInputValidation" => "strict_boolean_map_and_fail_closed_job_boundary",
  "templateBranchOrPositionFallbackAdded" => false,
  "pipeUpdateSourceSha256" => PIPE_UPDATE_SHA,
  "pipeUpdateEmbedded" => true,
  "sevenItemCompactScalePercent" => 70.0,
  "sevenItemSlotNames" => SEVEN_ITEM_SLOT_NAMES,
  "existingVisibleArtworkChanged" => false,
}
provenance["generator"]["branch"] = "codex/gracevista-03-dev-20260808"
provenance["generator"]["sourceCommit"] = nil
provenance["runtime"] = {
  "commit" => RUNTIME_COMMIT,
  "changed" => true,
  "commonApiChanged" => true,
  "workerChanged" => false,
  "illustratorRuntimeChanged" => false,
  "templateBranchOrPositionFallbackAdded" => false,
  "existingCapability" => "componentVariantSuffixBySelectedCount",
}
provenance["localValidation"] = {
  "status" => "pending",
  "gate1" => "pending",
  "gate2" => "pending",
  "gate3" => "pending",
  "sourceAiSha256Before" => INPUT_SHA,
  "sourceAiSha256After" => INPUT_SHA,
  "sourceChangedDuringDiagnostics" => false,
  "processFreshGate3Cases" => 0,
  "repeatRasterAe" => nil,
  "unexpectedCounts" => {
    "warning" => nil,
    "error" => nil,
    "fallback" => nil,
    "missing" => nil,
    "duplicate" => nil,
    "cleanup" => nil,
    "overflow" => nil,
  },
}
provenance["releaseState"] = "SOURCE_RECEIVED"
provenance["releaseReady"] = false
write_json(TARGET_DIR.join("provenance.json"), provenance)

repair = {
  "schemaVersion" => 1,
  "status" => "executed_saved_closed_and_reopened",
  "templateId" => "gracevista-3",
  "version" => VERSION,
  "originalFrozenInput" => provenance.fetch("frozenInput"),
  "immediatePredecessor" => {
    "version" => "2026.07.29.13",
    "sha256" => INPUT_SHA,
    "releaseState" => "STATIC_PASS_VM_PENDING",
  },
  "repair" => {
    "script" =>
      "../../../scripts/20260808211000_build_gracevista_03_v202608081_equipment.jsx",
    "changeScope" => [
      "embed template-local pipe_update component",
      "add seven compact component variants",
      "add seven exact named layout slots",
    ],
    "pipeUpdateSourceSha256" => PIPE_UPDATE_SHA,
    "componentVariantSuffix" => COMPACT_SUFFIX,
    "compactScalePercent" => 70.0,
    "sevenItemSlotNames" => SEVEN_ITEM_SLOT_NAMES,
    "saveCount" => 1,
    "closedAfterSave" => true,
    "reopenedForVerification" => true,
  },
  "sourceCandidate" => {
    "path" => "base_templete.ai",
    "sha256" => candidate_ai_sha,
    "status" => "saved_closed_and_reopened",
  },
  "mustPreserve" => {
    "canonicalLogicalFields" => 18,
    "physicalNamedTextFrames" => 14,
    "photoSlots" => 1,
    "planSlots" => 1,
    "equipmentComponents" => 13,
    "equipmentNamedSlots" => 35,
    "artboardCount" => 1,
    "pdfCompatible" => true,
  },
  "runtime" => {
    "commit" => RUNTIME_COMMIT,
    "changed" => true,
    "commonApiChanged" => true,
    "workerChanged" => false,
    "illustratorRuntimeChanged" => false,
    "genericCapability" => "componentVariantSuffixBySelectedCount",
  },
  "releaseReady" => false,
}
write_json(TARGET_DIR.join("source_repair_contract.json"), repair)

TARGET_DIR.join("release-notes.md").write(<<~MARKDOWN)
  # gracevista-3 #{VERSION}

  状態: SOURCE_RECEIVED / RELEASE BLOCKED

  - `2026.07.29.13`を上書きせず、設備10件対応のsuccessorとして作成しました。
  - current DEV equipment masterの`pipe_update`をtemplate-local libraryへ埋め込みました。
  - 新規交換7件では70%の既存generic compact variantとexact 7-slot layoutを使います。
  - 標準18項目、生活情報2 frame、写真1枠、間取り1枠、既存表示アートワークは維持しています。
  - 共通APIは設備選択を厳密なboolean mapとして検証し、不正なDB値もジョブ生成前に拒否します。
  - Worker、Illustrator runtime、既存テンプレート、Blob、DB、activation、PROD、goldenは変更していません。
  - Gate 1〜4とユーザー目視承認はこの時点では未実施です。
MARKDOWN

manifest = read_json(SOURCE_DIR.join("manifest.json"))
manifest["version"] = VERSION
manifest["sourceVersion"] = "gracevista-3/2026.07.29.13@#{INPUT_SHA}"
manifest["sourceCommit"] = nil
manifest["runtimeCommit"] = RUNTIME_COMMIT
manifest.delete("runtimeJsxSha256")
manifest["files"]["base_templete.ai"] = candidate_ai_sha
manifest["sourceAssetProvenance"] = {
  "sourceAi" => "templates/gracevista-3/2026.07.29.13/base_templete.ai",
  "sourceAiSha256" => INPUT_SHA,
  "pipeUpdateSourceAiSha256" => PIPE_UPDATE_SHA,
  "copyMode" => "immutable-template-only-equipment10-successor",
}
manifest["contract"]["equipmentComponents"] = 13
manifest["contract"]["equipmentNamedSlots"] = 35
manifest["releaseEligibility"] = false
manifest["releaseReady"] = false
manifest["releaseApproved"] = false
manifest["userVisualReviewApproved"] = false
manifest["activationPerformed"] = false
manifest["vmValidationStatus"] = "pending"
manifest["releaseState"] = "SOURCE_RECEIVED"
manifest["knownGateFailures"] = [
  "Gate 1 through Gate 4 have not run for this new AI SHA",
  "same-version user visual approval has not been requested",
]
manifest["allowedNextStep"] =
  "run manifest verification and local Gates 1-3; do not upload, activate, push, or update golden"
manifest["validation"] = {
  "gate1LocalIllustrator" => "pending",
  "gate2ActualAdapter" => "pending",
  "gate3ProcessFresh" => "pending",
  "windowsVmIllustrator" => "pending",
}
manifest["sidecarFiles"] = %w[
  canonical_render_contract.json
  image_layer_contract.json
  fixed_equipment_layer_contract.json
  equipment_slot_contract.json
  gate1.config.json
  provenance.json
  release-notes.md
  source_repair_contract.json
].to_h { |name| [name, sha256(TARGET_DIR.join(name))] }
write_json(TARGET_DIR.join("manifest.json"), manifest)
puts JSON.pretty_generate(manifest)
