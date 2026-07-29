#!/usr/bin/env ruby
# frozen_string_literal: true

# gracevista-06のsource-authored sidecarだけをimmutable versionへ決定的に生成する。

require "digest"
require "fileutils"
require "json"
require "pathname"

ROOT = Pathname(__dir__).parent
VERSION = ENV.fetch("GRACEVISTA_VERSION", "2026.07.30.1")
PREDECESSOR_DIR = Pathname(
  "/Users/takekimukaida/Documents/Internship/AITech/auto-flyer/" \
    "templete_generator/work/uncommitted-template-source-archive-20260729/" \
    "templates/gracevista-6/2026.07.22.1",
)
PREDECESSOR_AI_SHA =
  "6c5df513d34bf0273f75c3e69886a1f8592099fc8f1806de1f05ce311e44d2fd"
TARGET_DIR = ROOT.join("templates/gracevista-6", VERSION)
CANDIDATE_AI_SHA = ENV.fetch(
  "GRACEVISTA_AI_SHA",
  "c9d675a2742e1db50be34c401b80e2eec18946c63d6a972981333eb17368bea4",
)
RUNTIME_COMMIT = "1de6fa2cf5ca0d801dbcd871ead2a0d577bc1d38"
RUNTIME_JSX_SHA =
  "1afd50468e99c7c37ebd49a49753227c98bb3e5bb2b39aa034bec60a728004f5"
ADDITIONAL_POINT_KEY = "additional_selling_point_4"
REPAIR_JSX = ENV.fetch(
  "GRACEVISTA_REPAIR_JSX",
  "20260730021000_repair_gracevista_06_v301_source.jsx",
)
TRAFFIC_MOVE_UNIT = ENV.fetch(
  "GRACEVISTA_TRAFFIC_MOVE_UNIT",
  "individual_text_frames",
)
EXISTING_VERSIONS = ENV.fetch(
  "GRACEVISTA_EXISTING_VERSIONS",
  "2026.07.22.1",
).split(",")
ALLOWED_EQUIPMENT_OVERLAP_PAIRS = JSON.parse(
  ENV.fetch("GRACEVISTA_EQUIPMENT_ALLOWED_OVERLAP_PAIRS_JSON", "[]"),
)
unless ALLOWED_EQUIPMENT_OVERLAP_PAIRS.all? do |pair|
  pair.is_a?(Array) &&
    pair.length == 2 &&
    pair.all? do |component_id|
      component_id.is_a?(String) && !component_id.empty?
    end
end
  abort("invalid equipment allowed-overlap pairs")
end

def sha256(path)
  Digest::SHA256.file(path).hexdigest
end

def read_json(path)
  JSON.parse(path.read)
end

def write_json(path, payload)
  path.write("#{JSON.pretty_generate(payload)}\n")
end

ai_path = TARGET_DIR.join("base_templete.ai")
abort("candidate AI is missing") unless ai_path.file?
abort("candidate AI SHA mismatch") unless sha256(ai_path) == CANDIDATE_AI_SHA
abort("predecessor AI changed") unless
  sha256(PREDECESSOR_DIR.join("base_templete.ai")) == PREDECESSOR_AI_SHA
abort("sidecars already exist") if TARGET_DIR.join("manifest.json").exist?

%w[image_replace.config.json thumbnail.jpg].each do |name|
  FileUtils.cp(PREDECESSOR_DIR.join(name), TARGET_DIR.join(name), preserve: true)
end

contract = read_json(PREDECESSOR_DIR.join("canonical_render_contract.json"))
contract["sourceMode"] =
  "canonical_named_with_derived_v1+non_rendered_control_v1+" \
    "embedded_library_slots_v1+additional_selling_points_v1"
contract.dig("physicalRenderTargets", "textFrames").map! do |name|
  name == "extra_point" ? ADDITIONAL_POINT_KEY : name
end
contract["canonicalBindings"]["point3"].delete("derivedTargets")
contract["derivedBindings"].delete("extra_point")
contract["templateExtensions"] = {
  "additional_selling_points_v1" => {
    "status" => "enabled",
    "inputPolicy" => "ordered_contiguous",
    "maxPointCount" => 4,
    "logicalFields" => [ADDITIONAL_POINT_KEY],
    "bindings" => {
      ADDITIONAL_POINT_KEY => {
        "kind" => "text_frame",
        "textFrame" => ADDITIONAL_POINT_KEY,
        "bounds" => ADDITIONAL_POINT_KEY,
        "sourceSortOrder" => 3,
      },
    },
  },
}
write_json(TARGET_DIR.join("canonical_render_contract.json"), contract)

policy = read_json(PREDECESSOR_DIR.join("text_layout_policy.config.json"))
policy["runtimeProfile"] = "strict-named-contract-v1"
policy["items"][ADDITIONAL_POINT_KEY] = policy["items"].delete("extra_point")
write_json(TARGET_DIR.join("text_layout_policy.config.json"), policy)

%w[
  image_layer_contract.json
  fixed_equipment_layer_contract.json
  equipment_slot_contract.json
].each do |name|
  payload = read_json(PREDECESSOR_DIR.join(name))
  payload["version"] = VERSION
  if name == "equipment_slot_contract.json"
    payload["status"] = "local_static_candidate"
    payload["releaseReady"] = false
    if ALLOWED_EQUIPMENT_OVERLAP_PAIRS.empty?
      payload.fetch("rules").delete("allowedOverlapComponentPairs")
    else
      payload.fetch("rules")["allowedOverlapComponentPairs"] =
        ALLOWED_EQUIPMENT_OVERLAP_PAIRS
    end
  end
  write_json(TARGET_DIR.join(name), payload)
end

gate1 = {
  "schemaVersion" => 1,
  "templateId" => "gracevista-6",
  "version" => VERSION,
  "runtimeProfile" => "strict-named-contract-v1",
  "artboard" => {
    "count" => 1,
    "widthPt" => 841.89,
    "heightPt" => 595.276,
    "tolerancePt" => 0.05,
  },
  "textLayer" => "テキスト",
  "textBoundsLayer" => "__text_bounds_debug__",
  "textTargets" => contract.dig("physicalRenderTargets", "textFrames"),
  "fixedTextTargets" => [],
  "photoSlots" => ["img_living"],
  "plan" => {
    "targetLayer" => "__plan_bounds_debug__",
    "targetName" => "plan",
    "cleanupLayer" => "図面",
  },
  "equipmentContract" => "equipment_slot_contract.json",
  "requirePdfCompatible" => true,
  "releaseReady" => false,
}
write_json(TARGET_DIR.join("gate1.config.json"), gate1)

frozen_input = {
  "version" => "2026.07.22.1",
  "path" => PREDECESSOR_DIR.join("base_templete.ai").to_s,
  "sha256" => PREDECESSOR_AI_SHA,
  "sizeBytes" => PREDECESSOR_DIR.join("base_templete.ai").size,
}
provenance = {
  "schemaVersion" => 1,
  "templateId" => "gracevista-6",
  "version" => VERSION,
  "frozenInput" => frozen_input,
  "existingVersionsObserved" => EXISTING_VERSIONS,
  "sourceCandidate" => {
    "relativePath" => "templates/gracevista-6/#{VERSION}/base_templete.ai",
    "sha256" => CANDIDATE_AI_SHA,
    "sizeBytes" => ai_path.size,
    "status" => "repaired_saved_closed_and_reopened",
  },
  "conversion" => {
    "mode" =>
      "template_only_#{TRAFFIC_MOVE_UNIT}_exact_layer_move_and_" \
        "additional_selling_point_key_rename",
    "sourceSaved" => false,
    "candidateSaveCountForThisVersion" => 1,
    "reopened" => true,
    "canonicalMeaningChanged" => false,
    "joinNonemptyFanoutCapability" => "supported_but_semantically_rejected",
    "joinNonemptyFanoutRejectionReason" =>
      "source point3 and extra_point are independent third/fourth values",
    "additionalSellingPointsExtension" => "additional_selling_points_v1",
    "additionalSellingPointsMaxPointCount" => 4,
    "equipmentAllowedOverlapComponentPairs" =>
      ALLOWED_EQUIPMENT_OVERLAP_PAIRS,
    "equipmentAllowedOverlapPolicy" =>
      ALLOWED_EQUIPMENT_OVERLAP_PAIRS.empty? ?
        "disabled" :
        "strict_template_only_opt_in",
    "sharedRuntimeChangedForGracevista06" => false,
  },
  "runtime" => {
    "repository" =>
      "/Users/takekimukaida/.codex/worktrees/" \
        "gracevista-runtime-capabilities-20260729/residential-flyer",
    "branch" => "codex/gracevista-runtime-capabilities-20260729",
    "commit" => RUNTIME_COMMIT,
    "jsxSha256" => RUNTIME_JSX_SHA,
    "templateBranchOrPositionFallbackAdded" => false,
  },
  "generator" => {
    "startingCommit" => "803db6ef4b7db1a5083fd1df34938658cd6f95ce",
    "branch" => "codex/gracevista-06-20260730-v301",
    "sourceCommit" => nil,
  },
  "illustrator" => {
    "application" => "Adobe Illustrator 2026",
    "openDocumentsBefore" => 0,
    "openDocumentsAfter" => 0,
    "sourceChangedDuringDiagnostics" => false,
  },
  "scope" => {
    "templateOnlyAiRepair" => true,
    "gracevista02Through05Changed" => false,
    "gracevista07Through16Changed" => false,
    "windowsVmUsed" => false,
    "residentialIntakeChanged" => false,
    "uploadPerformed" => false,
    "activationPerformed" => false,
    "pushPerformed" => false,
    "goldenUpdated" => false,
  },
  "releaseReady" => false,
}
write_json(TARGET_DIR.join("provenance.json"), provenance)

repair = {
  "schemaVersion" => 1,
  "status" => "executed_saved_closed_and_reopened",
  "templateId" => "gracevista-6",
  "version" => VERSION,
  "originalFrozenInput" => frozen_input,
  "repair" => {
    "script" =>
      "../../../scripts/#{REPAIR_JSX}",
    "changeScope" =>
      "exact-text-layer-#{TRAFFIC_MOVE_UNIT}-and-" \
        "additional-selling-point-exact-key-rename",
    "movedFrames" => %w[walking_time station_name route_display],
    "trafficMoveUnit" => TRAFFIC_MOVE_UNIT,
    "rename" => {"extra_point" => ADDITIONAL_POINT_KEY},
    "hiddenNonprintingLayers" => %w[
      __text_bounds_debug__
      __plan_bounds_debug__
      __equipment_library__
      __equipment_slots__
    ],
    "saveCount" => 1,
    "closedAfterSave" => true,
    "reopenedForVerification" => true,
  },
  "mustPreserve" => {
    "canonicalLogicalFields" => 18,
    "physicalNamedTextFrames" => 16,
    "photoSlots" => 1,
    "planSlots" => 1,
    "equipmentComponents" => 12,
    "equipmentNamedSlots" => 28,
    "artboardCount" => 1,
    "pdfCompatible" => true,
  },
  "runtime" => {
    "commit" => RUNTIME_COMMIT,
    "jsxSha256" => RUNTIME_JSX_SHA,
    "changedForGracevista06" => false,
    "genericCapability" => "additional_selling_points_v1 strict opt-in",
    "equipmentAllowedOverlapComponentPairs" =>
      ALLOWED_EQUIPMENT_OVERLAP_PAIRS,
  },
  "releaseReady" => false,
}
write_json(TARGET_DIR.join("source_repair_contract.json"), repair)

TARGET_DIR.join("release-notes.md").write(<<~MARKDOWN)
  # gracevista-6 #{VERSION}

  状態: LOCAL GATE IN PROGRESS / VM DEFERRED / RELEASE BLOCKED

  - 全refs/reflogs/unreachable、全Codex worktree/archive、LFS、residential履歴を再走査し、既存`2026.07.22.1`を上書きせず次の未使用immutable versionとして作成しました。
  - 実sourceで`point3`と`extra_point`が別意味の3件目/4件目と確定しました。`join_nonempty` fan-outはgenericに実行可能ですが意味を保持しないため採用していません。
  - 4件目を既存generic `additional_selling_points_v1`のstrict opt-in exact keyへ投影します。非opt-inへの漏洩を許しません。
  - 交通3枠を`間取り`からexact `テキスト`層へ移し、座標・内容を保存前後で一致確認しました。
  - candidate AIを1回だけ保存して閉じ、再openでexact names/layer flagsを確認しました。
  - 設備bbox交差許可は`#{ALLOWED_EQUIPMENT_OVERLAP_PAIRS.inspect}`だけを既存generic capabilityへstrict opt-inし、非opt-inペアはfail-closedのままです。
  - source bundleにderived bounds、metadata、adjusted、inspection、evidenceを混在させていません。
  - gracevista-02〜05/07〜16、shared runtime、residential intake、Blob、DB、activation、DEV/PROD、goldenは変更していません。
  - Windows VM Gate 4は意図的に実行しません。
MARKDOWN

manifest = {
  "templateId" => "gracevista-6",
  "version" => VERSION,
  "sourceVersion" => "gracevista-6/2026.07.22.1@#{PREDECESSOR_AI_SHA}",
  "sourceCommit" => nil,
  "schemaVersion" => 1,
  "runtimeProfile" => "strict-named-contract-v1",
  "runtimeCommit" => RUNTIME_COMMIT,
  "runtimeJsxSha256" => RUNTIME_JSX_SHA,
  "exporterProfile" => "named-contract-v2",
  "files" => {
    "base_templete.ai" => CANDIDATE_AI_SHA,
    "text_layout_policy.config.json" =>
      sha256(TARGET_DIR.join("text_layout_policy.config.json")),
    "image_replace.config.json" =>
      sha256(TARGET_DIR.join("image_replace.config.json")),
    "thumbnail.jpg" => sha256(TARGET_DIR.join("thumbnail.jpg")),
  },
  "sidecarFiles" => %w[
    canonical_render_contract.json
    image_layer_contract.json
    fixed_equipment_layer_contract.json
    equipment_slot_contract.json
    gate1.config.json
    provenance.json
    release-notes.md
    source_repair_contract.json
  ].to_h { |name| [name, sha256(TARGET_DIR.join(name))] },
  "sourceAssetProvenance" => {
    "sourceAi" => frozen_input.fetch("path"),
    "sourceAiSha256" => PREDECESSOR_AI_SHA,
    "copyMode" => "read_only_illustrator_input_with_immutable_repair",
  },
  "contract" => {
    "canonicalLogicalFields" => 18,
    "physicalNamedTextFrames" => 16,
    "propertyVersionPhysicalTarget" => false,
    "photoSlots" => 1,
    "planSlots" => 1,
    "equipmentComponents" => 12,
    "equipmentNamedSlots" => 28,
    "equipmentAllowedOverlapComponentPairs" =>
      ALLOWED_EQUIPMENT_OVERLAP_PAIRS,
    "additionalSellingPointsV1" => true,
    "additionalSellingPointsMaxPointCount" => 4,
    "fixedEquipmentLayer" => "改修済み設備",
    "debugBoundsVisible" => false,
    "debugBoundsPrintable" => false,
    "sourceTextFrameResolution" => "exact_name_and_layer_only",
    "spatialFallback" => false,
  },
  "releaseEligibility" => false,
  "releaseReady" => false,
  "releaseApproved" => false,
  "userVisualReviewApproved" => false,
  "activationPerformed" => false,
  "vmValidationStatus" => "prohibited_for_this_task",
  "releaseState" => "LOCAL_GATE_IN_PROGRESS_VM_PROHIBITED",
  "knownGateFailures" => [
    "local Gates 1 through 3 are not complete",
    "Windows VM Gate 4 is prohibited for this task",
    "sourceCommit is not pinned until local STATIC_PASS",
  ],
  "allowedNextStep" =>
    "run local Gates 1 through 3 against this exact AI SHA without intake, upload, activation, push, or golden updates",
}
write_json(TARGET_DIR.join("manifest.json"), manifest)
puts JSON.pretty_generate(manifest)
