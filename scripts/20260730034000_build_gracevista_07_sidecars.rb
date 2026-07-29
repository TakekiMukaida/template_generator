#!/usr/bin/env ruby
# frozen_string_literal: true

# gracevista-07のsource-authored sidecarだけを決定的に生成する。

require "digest"
require "fileutils"
require "json"
require "pathname"

ROOT = Pathname(__dir__).parent
VERSION = ENV.fetch("GRACEVISTA_VERSION", "2026.07.30.1")
PREDECESSOR_DIR = Pathname(
  "/Users/takekimukaida/Documents/Internship/AITech/auto-flyer/" \
    "templete_generator/work/uncommitted-template-source-archive-20260729/" \
    "templates/gracevista-7/2026.07.23.1",
)
PREDECESSOR_AI_SHA =
  "14aa03d5928485472c236e45c9b4766a5404d555e93664f481e8e45200e00332"
TARGET_DIR = Pathname(
  ENV.fetch(
    "GRACEVISTA_TARGET_DIR",
    ROOT.join("templates/gracevista-7", VERSION).to_s,
  ),
)
CANDIDATE_AI_SHA = ENV.fetch("GRACEVISTA_AI_SHA")
RUNTIME_COMMIT = "1de6fa2cf5ca0d801dbcd871ead2a0d577bc1d38"
RUNTIME_JSX_SHA =
  "1afd50468e99c7c37ebd49a49753227c98bb3e5bb2b39aa034bec60a728004f5"
ADDITIONAL_POINT_KEYS = %w[
  additional_selling_point_4
  additional_selling_point_5
].freeze
LIFE_KEYS = %w[
  life_information_name
  life_information_distance
].freeze
FIXED_TEXT_TARGETS = [
  {"name" => "life_information_bullets_fixed", "token" => "■"},
  {"name" => "selling_point_bullets_fixed", "token" => "■"},
].freeze
EXISTING_VERSIONS = ENV.fetch(
  "GRACEVISTA_EXISTING_VERSIONS",
  "2026.07.22.1,2026.07.23.1",
).split(",")
ALLOWED_EQUIPMENT_OVERLAP_PAIRS = JSON.parse(
  ENV.fetch("GRACEVISTA_EQUIPMENT_ALLOWED_OVERLAP_PAIRS_JSON", "[]"),
)
unless ALLOWED_EQUIPMENT_OVERLAP_PAIRS.all? do |pair|
  pair.is_a?(Array) &&
    pair.length == 2 &&
    pair.all? { |component_id| component_id.is_a?(String) && !component_id.empty? }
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

def bundle_hash(directory)
  rows =
    directory.children.select(&:file?).reject do |path|
      path.basename.to_s == "manifest.json"
    end.sort_by { |path| path.basename.to_s }.map do |path|
      "#{path.basename}\0#{Digest::SHA256.file(path).hexdigest}\n"
    end
  Digest::SHA256.hexdigest(rows.join)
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
  case name
  when "life_information_full" then LIFE_KEYS
  when "feature_points_full" then ADDITIONAL_POINT_KEYS
  else name
  end
end
contract.dig("physicalRenderTargets", "textFrames").flatten!
contract.dig("physicalRenderTargets", "fixedDecorations").concat(
  FIXED_TEXT_TARGETS.map { |entry| entry.fetch("name") },
)
layers = contract.fetch("physicalTextLayersByName")
layers.delete("life_information_full")
layers.delete("feature_points_full")
(LIFE_KEYS + ADDITIONAL_POINT_KEYS).each { |name| layers[name] = "テキスト" }
layers["renovation_summary_inline"] = "テキスト"
LIFE_KEYS.each do |name|
  contract["canonicalBindings"][name] = {
    "kind" => "text_frame",
    "textFrame" => name,
    "bounds" => name,
  }
end
contract["canonicalBindings"]["point3"].delete("derivedTargets")
contract["derivedBindings"].delete("life_information_full")
contract["derivedBindings"].delete("feature_points_full")
renovation_binding =
  contract.fetch("derivedBindings").fetch("renovation_summary_inline")
renovation_binding["separator"] = "\u241F"
renovation_binding["consumeSources"] = true
contract.fetch("plan")["fitMode"] = "contain"
contract.fetch("plan")["clipToBounds"] = true
contract["templateExtensions"] = {
  "additional_selling_points_v1" => {
    "status" => "enabled",
    "inputPolicy" => "ordered_contiguous",
    "maxPointCount" => 5,
    "logicalFields" => ADDITIONAL_POINT_KEYS,
    "bindings" => ADDITIONAL_POINT_KEYS.each_with_index.to_h do |name, index|
      [
        name,
        {
          "kind" => "text_frame",
          "textFrame" => name,
          "bounds" => name,
          "sourceSortOrder" => index + 3,
        },
      ]
    end,
  },
}
write_json(TARGET_DIR.join("canonical_render_contract.json"), contract)

policy = read_json(PREDECESSOR_DIR.join("text_layout_policy.config.json"))
policy["runtimeProfile"] = "strict-named-contract-v1"
items = policy.fetch("items")
life_source = items.delete("life_information_full")
feature_source = items.delete("feature_points_full")
items["life_information_name"] = life_source.merge(
  "horizontalAlign" => "LEFT",
  "verticalAlign" => "TOP",
  "maxLines" => 5,
  "maxInputLines" => 5,
  "allowWrap" => false,
  "minSize" => 5.5,
  "sharedFontGroup" => "life_information",
  "sharedFontPriority" => 10,
  "preserveSharedFontMemberPlacement" => true,
)
items["life_information_distance"] = life_source.merge(
  "horizontalAlign" => "LEFT",
  "verticalAlign" => "TOP",
  "maxLines" => 5,
  "maxInputLines" => 5,
  "allowWrap" => false,
  "minSize" => 5.5,
  "sharedFontGroup" => "life_information",
  "sharedFontPriority" => 20,
  "preserveSharedFontMemberPlacement" => true,
)
items["additional_selling_point_4"] = feature_source.merge(
  "horizontalAlign" => "LEFT",
  "verticalAlign" => "TOP",
  "maxLines" => 2,
  "maxInputLines" => 2,
  "allowWrap" => false,
  "minSize" => 5.5,
)
items["additional_selling_point_5"] = feature_source.merge(
  "horizontalAlign" => "LEFT",
  "verticalAlign" => "TOP",
  "maxLines" => 1,
  "maxInputLines" => 1,
  "allowWrap" => false,
  "minSize" => 5.5,
)
items["renovation_summary_inline"] = items.fetch(
  "renovation_summary_inline",
).merge(
  "horizontalAlign" => "CENTER",
  "verticalAlign" => "TOP",
  "maxLines" => 1,
  "maxInputLines" => 1,
  "allowWrap" => false,
  "minSize" => 7,
  "displayValueNormalization" => {
    "rule" => "gracevista_renovation_summary_inline_v1",
    "source" =>
      "canonical property_type, completion_date, and is_it_done " \
      "joined with U+241F",
    "inputPattern" =>
      "^([^\\r\\n\\u241f]+)\\u241f([^\\r\\n\\u241f]+)" \
      "\\u241f([^\\r\\n\\u241f]+)$",
    "replacement" => "$1 <$2$3 >",
    "normalizedPattern" => "^[^\\r\\n]+ <[^\\r\\n]+ >$",
  },
)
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
  "templateId" => "gracevista-7",
  "version" => VERSION,
  "runtimeProfile" => "strict-named-contract-v1",
  "artboard" => {
    "count" => 1,
    "widthPt" => 841.89,
    "heightPt" => 595.276,
    "tolerancePt" => 0.05,
  },
  "textLayer" => "テキスト",
  "textLayerByName" => {},
  "textBoundsLayer" => "__text_bounds_debug__",
  "textTargets" => contract.dig("physicalRenderTargets", "textFrames"),
  "fixedTextTargets" => FIXED_TEXT_TARGETS,
  "photoSlots" => ["img_living"],
  "plan" => {
    "targetLayer" => "__plan_bounds_debug__",
    "targetName" => "plan",
    "sourceLayer" => "Layer 1",
    "cleanupLayer" => "図面",
    "fitMode" => "contain",
  },
  "equipmentContract" => "equipment_slot_contract.json",
  "requirePdfCompatible" => true,
  "releaseReady" => false,
}
write_json(TARGET_DIR.join("gate1.config.json"), gate1)

frozen_input = {
  "version" => "2026.07.23.1",
  "path" => PREDECESSOR_DIR.join("base_templete.ai").to_s,
  "sha256" => PREDECESSOR_AI_SHA,
  "sizeBytes" => PREDECESSOR_DIR.join("base_templete.ai").size,
}
provenance = {
  "schemaVersion" => 1,
  "templateId" => "gracevista-7",
  "version" => VERSION,
  "frozenInput" => frozen_input,
  "existingVersionsObserved" => EXISTING_VERSIONS,
  "sourceCandidate" => {
    "relativePath" =>
      TARGET_DIR.relative_path_from(ROOT).join("base_templete.ai").to_s,
    "sha256" => CANDIDATE_AI_SHA,
    "sizeBytes" => ai_path.size,
    "status" => "repaired_saved_closed_and_reopened",
  },
  "conversion" => {
    "mode" =>
      "template_only_exact_composite_split_to_direct_canonical_frames",
    "sourceSaved" => false,
    "candidateSaveCountForThisVersion" => 1,
    "reopened" => true,
    "canonicalMeaningChanged" => false,
    "lifeInformationPhysicalTargets" => LIFE_KEYS,
    "fixedLifeDecoration" => "life_information_bullets_fixed",
    "additionalSellingPointsExtension" => "additional_selling_points_v1",
    "additionalSellingPointsMaxPointCount" => 5,
    "additionalSellingPointTargets" => ADDITIONAL_POINT_KEYS,
    "fixedSellingPointDecoration" => "selling_point_bullets_fixed",
    "planFitMode" => "contain",
    "renovationSummaryJoinSeparator" => "U+241F",
    "renovationSummaryDisplayValueNormalization" =>
      "gracevista_renovation_summary_inline_v1",
    "renovationSummarySourceLayer" => "テキスト",
    "renovationSummaryEmptyRenderBehavior" => "remove_source_frame",
    "equipmentAllowedOverlapComponentPairs" =>
      ALLOWED_EQUIPMENT_OVERLAP_PAIRS,
    "sharedRuntimeChangedForGracevista07" => false,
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
    "startingCommit" => "bd1c31f55af59b6ad900a0ea5162ce79a269d1ab",
    "branch" => "codex/gracevista-07-20260730-v301",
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
    "gracevista02Through06Changed" => false,
    "gracevista08Through16Changed" => false,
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
  "templateId" => "gracevista-7",
  "version" => VERSION,
  "originalFrozenInput" => frozen_input,
  "repair" => {
    "script" =>
      "../../../scripts/20260730032000_repair_gracevista_07_v301_source.jsx",
    "changeScope" =>
      "exact-composite-life-and-selling-point-frame-split",
    "removedCompositeTargets" =>
      %w[life_information_full feature_points_full],
    "addedDynamicTargets" => LIFE_KEYS + ADDITIONAL_POINT_KEYS,
    "addedFixedDecorations" => FIXED_TEXT_TARGETS.map { |entry| entry["name"] },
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
    "physicalNamedTextFrames" => 17,
    "photoSlots" => 1,
    "planSlots" => 1,
    "equipmentComponents" => 14,
    "equipmentNamedSlots" => 30,
    "artboardCount" => 1,
    "pdfCompatible" => true,
  },
  "runtime" => {
    "commit" => RUNTIME_COMMIT,
    "jsxSha256" => RUNTIME_JSX_SHA,
    "changedForGracevista07" => false,
    "genericCapability" => "additional_selling_points_v1 strict opt-in",
  },
  "releaseReady" => false,
}
write_json(TARGET_DIR.join("source_repair_contract.json"), repair)

TARGET_DIR.join("release-notes.md").write(<<~MARKDOWN)
  # gracevista-7 #{VERSION}

  状態: LOCAL GATE IN PROGRESS / VM DEFERRED / RELEASE BLOCKED

  - frozen `2026.07.23.1`を上書きせず、実sourceとactual production REDから新規生成しました。
  - `life_information_full`をcanonical name/distance exact framesとfixed bulletへ分割しました。
  - point1〜3とは別意味の2件を既存generic `additional_selling_points_v1` row4/5へstrict opt-inしました。
  - ordered contiguous、trim、gap/duplicate/malformed/excess hard error、empty tail、non-opt-in leakage 0を要求します。
  - planは既存generic `contain`契約を宣言し、cleanup layer `図面`を維持します。
  - shared API/Worker/Illustrator runtime/schema/builderは変更していません。
  - source bundleにderived bounds、metadata、adjusted、inspection、evidenceを混在させていません。
  - Windows VM Gate 4、residential intake、Blob/DB、upload、activation、push、golden updateは実行しません。
MARKDOWN

source_bundle_hash = bundle_hash(TARGET_DIR)
manifest = {
  "templateId" => "gracevista-7",
  "version" => VERSION,
  "sourceVersion" => "gracevista-7/2026.07.23.1@#{PREDECESSOR_AI_SHA}",
  "sourceCommit" => nil,
  "sourceBundleHash" => source_bundle_hash,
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
    "physicalNamedTextFrames" => 17,
    "propertyVersionPhysicalTarget" => false,
    "photoSlots" => 1,
    "planSlots" => 1,
    "planFitMode" => "contain",
    "equipmentComponents" => 14,
    "equipmentNamedSlots" => 30,
    "equipmentAllowedOverlapComponentPairs" =>
      ALLOWED_EQUIPMENT_OVERLAP_PAIRS,
    "additionalSellingPointsV1" => true,
    "additionalSellingPointsMaxPointCount" => 5,
    "fixedEquipmentLayer" => "改修済み設備",
    "debugBoundsVisible" => false,
    "debugBoundsPrintable" => false,
    "sourceTextFrameResolution" => "exact_name_and_layer_only",
    "spatialFallback" => false,
    "contentFallback" => false,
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
