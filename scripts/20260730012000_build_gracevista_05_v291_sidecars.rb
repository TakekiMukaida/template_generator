#!/usr/bin/env ruby
# frozen_string_literal: true

# gracevista-5 2026.07.29.1のsource-authored sidecarだけを決定的に生成する。

require "digest"
require "fileutils"
require "json"
require "pathname"

ROOT = Pathname(__dir__).parent
VERSION = "2026.07.29.1"
PREDECESSOR_DIR = Pathname(
  "/Users/takekimukaida/Documents/Internship/AITech/auto-flyer/" \
    "templete_generator/work/uncommitted-template-source-archive-20260729/" \
    "templates/gracevista-5/2026.07.22.1",
)
PREDECESSOR_AI_SHA =
  "cb50d61ad7d2d10c90e23ca4dba05d69a9a46465faff3ae47b94d783df4be83c"
TARGET_DIR = ROOT.join("templates", "gracevista-5", VERSION)
RUNTIME_COMMIT = "bc5b35421f590a5829bf743f80febc7a12cfd820"
RUNTIME_JSX_SHA =
  "1afd50468e99c7c37ebd49a49753227c98bb3e5bb2b39aa034bec60a728004f5"
BUS_KEYS = %w[
  bus_ride_time_display
  bus_stop_quoted
  bus_stop_walking_time
].freeze
ADDITIONAL_POINT_KEY = "additional_selling_point_4"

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
ai_sha = sha256(ai_path)
abort("predecessor AI changed") unless
  sha256(PREDECESSOR_DIR.join("base_templete.ai")) == PREDECESSOR_AI_SHA
abort("sidecars already exist") if TARGET_DIR.join("manifest.json").exist?

%w[
  image_replace.config.json
  thumbnail.jpg
].each do |name|
  FileUtils.cp(PREDECESSOR_DIR.join(name), TARGET_DIR.join(name), preserve: true)
end

contract = read_json(PREDECESSOR_DIR.join("canonical_render_contract.json"))
contract["sourceMode"] =
  "canonical_named_with_derived_v1+non_rendered_control_v1+" \
  "embedded_library_slots_v1+bus_access_v1+additional_selling_points_v1"
rename_map = {
  "primary_access_time" => "bus_ride_time_display",
  "secondary_station_name" => "bus_stop_quoted",
  "secondary_walking_time" => "bus_stop_walking_time",
  "extra_point" => ADDITIONAL_POINT_KEY,
}
contract.dig("physicalRenderTargets", "textFrames").map! do |name|
  rename_map.fetch(name, name)
end
non_rendered = contract.dig(
  "physicalRenderTargets",
  "nonRenderedCanonicalFields",
)
non_rendered << "walking_time" unless non_rendered.include?("walking_time")
contract["canonicalBindings"]["walking_time"] = {
  "kind" => "non_rendered_control",
  "renderBehavior" => "omit",
}
contract["canonicalBindings"]["point3"] = {
  "kind" => "text_frame",
  "textFrame" => "point3",
  "bounds" => "point3",
}
%w[
  primary_access_time
  secondary_station_name
  secondary_walking_time
  point3
  extra_point
].each do |name|
  contract["derivedBindings"].delete(name)
end
contract["templateExtensions"] = {
  "bus_access_v1" => {
    "status" => "enabled",
    "inputPolicy" => "all_or_none",
    "logicalFields" => BUS_KEYS,
    "bindings" => BUS_KEYS.to_h do |name|
      [
        name,
        {"kind" => "text_frame", "textFrame" => name, "bounds" => name},
      ]
    end,
  },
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
%w[
  primary_access_time
  secondary_station_name
  secondary_walking_time
  extra_point
].each { |name| policy["items"].delete(name) }
policy["items"]["point3"].delete("displayValueNormalization")
policy["items"]["bus_ride_time_display"] = {
  "horizontalAlign" => "CENTER",
  "minSize" => 8,
  "templateValuePattern" => {
    "numericOnly" => true,
    "stripInputPrefixes" => ["バス"],
    "stripInputSuffixes" => ["分"],
    "prefix" => "バス",
    "suffix" => "分",
    "preserveSourceNumericStyle" => true,
  },
}
policy["items"]["bus_stop_quoted"] = {
  "horizontalAlign" => "CENTER",
  "minSize" => 7,
  "templateValuePattern" => {
    "stripInputPrefixes" => ["「"],
    "stripInputSuffixes" => ["」"],
    "prefix" => "「",
    "suffix" => "」",
  },
}
policy["items"]["bus_stop_walking_time"] = {
  "horizontalAlign" => "CENTER",
  "minSize" => 7,
  "templateValuePattern" => {
    "numericOnly" => true,
    "stripInputPrefixes" => ["停歩", "徒歩", "歩"],
    "stripInputSuffixes" => ["分"],
    "prefix" => "徒歩",
    "suffix" => "分",
    "preserveSourceNumericStyle" => true,
  },
}
policy["items"][ADDITIONAL_POINT_KEY] = {
  "horizontalAlign" => "CENTER",
  "minSize" => 7,
}
write_json(TARGET_DIR.join("text_layout_policy.config.json"), policy)

%w[
  image_layer_contract.json
  fixed_equipment_layer_contract.json
  equipment_slot_contract.json
].each do |name|
  payload = read_json(PREDECESSOR_DIR.join(name))
  payload["version"] = VERSION
  payload["status"] = "local_static_candidate" if name == "equipment_slot_contract.json"
  write_json(TARGET_DIR.join(name), payload)
end

gate1 = {
  "schemaVersion" => 1,
  "templateId" => "gracevista-5",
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
  "fixedTextTargets" => %w[
    photo_caption_living
  ],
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
  "templateId" => "gracevista-5",
  "version" => VERSION,
  "frozenInput" => frozen_input,
  "existingVersionsObserved" => ["2026.07.22.1"],
  "sourceCandidate" => {
    "relativePath" => "templates/gracevista-5/#{VERSION}/base_templete.ai",
    "sha256" => ai_sha,
    "sizeBytes" => ai_path.size,
    "status" => "repaired_saved_closed_and_reopened",
  },
  "conversion" => {
    "mode" =>
      "template_only_bus_and_additional_selling_point_exact_key_rename",
    "sourceSaved" => false,
    "candidateSaveCountForThisVersion" => 1,
    "reopened" => true,
    "canonicalMeaningChanged" => false,
    "busExtension" => "bus_access_v1",
    "busExtensionInputPolicy" => "all_or_none",
    "additionalSellingPointsExtension" => "additional_selling_points_v1",
    "additionalSellingPointsMaxPointCount" => 4,
    "sharedRuntimeChanged" => true,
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
    "startingCommit" => "b29dded741fd51b120b9cdd45cffecd6f5558552",
    "branch" => "codex/gracevista-04-20260729-v298",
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
    "gracevista02Through04Changed" => false,
    "gracevista06Through16Changed" => false,
    "windowsVmUsed" => false,
    "uploadPerformed" => false,
    "activationPerformed" => false,
    "pushPerformed" => false,
  },
  "releaseReady" => false,
}
write_json(TARGET_DIR.join("provenance.json"), provenance)

repair = {
  "schemaVersion" => 1,
  "status" => "executed_saved_closed_and_reopened",
  "templateId" => "gracevista-5",
  "version" => VERSION,
  "originalFrozenInput" => frozen_input,
  "repair" => {
    "script" =>
      "../../../scripts/20260730011000_repair_gracevista_05_v291_source.jsx",
    "changeScope" =>
      "bus-and-additional-selling-point-template-only-exact-key-rename",
    "renames" => rename_map,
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
  "sourceCandidate" => {
    "path" => "base_templete.ai",
    "sha256" => ai_sha,
    "status" => "repaired_and_reopened",
  },
  "mustPreserve" => {
    "canonicalLogicalFields" => 18,
    "physicalNamedTextFrames" => 18,
    "photoSlots" => 1,
    "planSlots" => 1,
    "equipmentComponents" => 13,
    "equipmentNamedSlots" => 35,
    "artboardCount" => 1,
    "pdfCompatible" => true,
  },
  "runtime" => {
    "commit" => RUNTIME_COMMIT,
    "jsxSha256" => RUNTIME_JSX_SHA,
    "changed" => true,
    "genericChange" => "additional_selling_points_v1 strict opt-in",
  },
  "releaseReady" => false,
}
write_json(TARGET_DIR.join("source_repair_contract.json"), repair)

TARGET_DIR.join("release-notes.md").write(<<~MARKDOWN)
  # gracevista-5 #{VERSION}

  状態: LOCAL GATE IN PROGRESS / VM DEFERRED / RELEASE BLOCKED

  - 全refs、全worktree、archive、LFSを確認し、既存`2026.07.22.1`を上書きせず、次の未使用immutable versionとして作成しました。
  - unsupported custom bus operationをgeneric `bus_access_v1`のexact 3 key direct bindingへ置換しました。
  - canonical point1〜3と別意味の4件目をgeneric `additional_selling_points_v1`のdeclared row4へ投影します。最大4件、ordered contiguous、strict opt-inです。
  - source AIは保存せず、candidateを1回だけ保存して閉じ、再openでexact names/layer flagsを確認しました。
  - source bundleにderived bounds、metadata、inspection、evidenceを混在させていません。
  - gracevista-02〜04/06〜16、Blob、DB、activation、PROD、goldenは変更していません。
  - Windows VM Gate 4はgracevista-02〜16のlocal Gate 1〜3完了後まで意図的に保留です。
MARKDOWN

manifest = {
  "templateId" => "gracevista-5",
  "version" => VERSION,
  "sourceVersion" => "gracevista-5/2026.07.22.1@#{PREDECESSOR_AI_SHA}",
  "sourceCommit" => nil,
  "schemaVersion" => 1,
  "runtimeProfile" => "strict-named-contract-v1",
  "runtimeCommit" => RUNTIME_COMMIT,
  "runtimeJsxSha256" => RUNTIME_JSX_SHA,
  "exporterProfile" => "named-contract-v2",
  "files" => {
    "base_templete.ai" => ai_sha,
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
    "physicalNamedTextFrames" => 18,
    "propertyVersionPhysicalTarget" => false,
    "photoSlots" => 1,
    "planSlots" => 1,
    "equipmentComponents" => 13,
    "equipmentNamedSlots" => 35,
    "busAccessV1" => true,
    "busAccessInputPolicy" => "all_or_none",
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
  "vmValidationStatus" =>
    "deferred_until_gracevista_02_through_16_local_static_pass",
  "releaseState" => "LOCAL_GATE_IN_PROGRESS_VM_DEFERRED",
  "knownGateFailures" => [
    "local Gates 1 through 3 are not complete",
    "Windows VM Gate 4 is intentionally deferred",
    "sourceCommit is not pinned until local STATIC_PASS",
  ],
  "allowedNextStep" =>
    "run local Gates 1 through 3 against this exact AI SHA without upload, activation, push, or golden updates",
}
write_json(TARGET_DIR.join("manifest.json"), manifest)
puts JSON.pretty_generate(manifest)
