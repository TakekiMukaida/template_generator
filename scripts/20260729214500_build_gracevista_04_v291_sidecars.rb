#!/usr/bin/env ruby
# frozen_string_literal: true

# gracevista-4 2026.07.29.1のsource-authored sidecarだけを決定的に生成する。

require "digest"
require "fileutils"
require "json"
require "pathname"

ROOT = Pathname(__dir__).parent
VERSION = "2026.07.29.1"
PREDECESSOR_DIR = Pathname(
  "/Users/takekimukaida/Documents/Internship/AITech/auto-flyer/" \
    "templete_generator/work/uncommitted-template-source-archive-20260729/" \
    "templates/gracevista-4/2026.07.23.1",
)
PREDECESSOR_AI_SHA =
  "97a881dfef377e34c82b5ae1f5fea56b52261a375932e5ab47ed57989de01780"
TARGET_DIR = ROOT.join("templates", "gracevista-4", VERSION)
RUNTIME_COMMIT = "7b05bebb179edb5c5595b1b51028d42da58a4d59"
RUNTIME_JSX_SHA =
  "74174826c27d27dd02a9df7637752da37b9e4c224cf24f1fd6f60f292eb271ac"
BUS_KEYS = %w[
  bus_ride_time_display
  bus_stop_quoted
  bus_stop_walking_time
].freeze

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
  "embedded_library_slots_v1+bus_access_v1"
contract.dig("physicalRenderTargets", "textFrames").map! do |name|
  {
    "primary_access_time" => "bus_ride_time_display",
    "secondary_station_name" => "bus_stop_quoted",
    "secondary_walking_time" => "bus_stop_walking_time",
    "life_information_full" => "life_information_name",
  }.fetch(name, name)
end
life_index =
  contract.dig("physicalRenderTargets", "textFrames").index("life_information_name")
contract.dig("physicalRenderTargets", "textFrames").insert(
  life_index + 1,
  "life_information_distance",
)
contract.dig("physicalRenderTargets", "fixedDecorations") <<
  "life_information_bullets_fixed"
contract.dig("physicalRenderTargets", "nonRenderedCanonicalFields") <<
  "walking_time"
contract["canonicalBindings"]["walking_time"] = {
  "kind" => "non_rendered_control",
  "renderBehavior" => "omit",
}
%w[life_information_name life_information_distance].each do |name|
  contract["canonicalBindings"][name] = {
    "kind" => "text_frame",
    "textFrame" => name,
    "bounds" => name,
  }
end
%w[
  primary_access_time
  secondary_station_name
  secondary_walking_time
  life_information_full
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
}
write_json(TARGET_DIR.join("canonical_render_contract.json"), contract)

policy = read_json(PREDECESSOR_DIR.join("text_layout_policy.config.json"))
policy["runtimeProfile"] = "strict-named-contract-v1"
%w[
  primary_access_time
  secondary_station_name
  secondary_walking_time
  life_information_full
].each { |name| policy["items"].delete(name) }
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
policy["items"]["life_information_name"] = {
  "horizontalAlign" => "LEFT",
  "verticalAlign" => "TOP",
  "maxLines" => 4,
  "maxInputLines" => 4,
  "allowWrap" => false,
  "minSize" => 5.5,
  "sharedFontGroup" => "life_information",
  "sharedFontPriority" => 10,
  "preserveSharedFontMemberPlacement" => true,
}
policy["items"]["life_information_distance"] = {
  "horizontalAlign" => "LEFT",
  "verticalAlign" => "TOP",
  "maxLines" => 4,
  "maxInputLines" => 4,
  "allowWrap" => false,
  "minSize" => 5.5,
  "sharedFontGroup" => "life_information",
  "sharedFontPriority" => 20,
  "preserveSharedFontMemberPlacement" => true,
}
write_json(TARGET_DIR.join("text_layout_policy.config.json"), policy)

image_layer = read_json(PREDECESSOR_DIR.join("image_layer_contract.json"))
image_layer["version"] = VERSION
write_json(TARGET_DIR.join("image_layer_contract.json"), image_layer)

fixed_equipment =
  read_json(PREDECESSOR_DIR.join("fixed_equipment_layer_contract.json"))
fixed_equipment["version"] = VERSION
write_json(TARGET_DIR.join("fixed_equipment_layer_contract.json"), fixed_equipment)

equipment = read_json(PREDECESSOR_DIR.join("equipment_slot_contract.json"))
equipment["version"] = VERSION
equipment["status"] = "local_static_candidate"
write_json(TARGET_DIR.join("equipment_slot_contract.json"), equipment)

gate1 = {
  "schemaVersion" => 1,
  "templateId" => "gracevista-4",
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
    station_name_suffix
    life_information_bullets_fixed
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
  "version" => "2026.07.23.1",
  "path" => PREDECESSOR_DIR.join("base_templete.ai").to_s,
  "sha256" => PREDECESSOR_AI_SHA,
  "sizeBytes" => PREDECESSOR_DIR.join("base_templete.ai").size,
  "modifiedAt" => "2026-07-23T09:37:20+0900",
}
provenance = {
  "schemaVersion" => 1,
  "templateId" => "gracevista-4",
  "version" => VERSION,
  "frozenInput" => frozen_input,
  "existingVersionsObserved" => ["2026.07.22.1", "2026.07.23.1"],
  "sourceCandidate" => {
    "relativePath" => "templates/gracevista-4/#{VERSION}/base_templete.ai",
    "sha256" => ai_sha,
    "sizeBytes" => ai_path.size,
    "status" => "repaired_saved_closed_and_reopened",
  },
  "conversion" => {
    "mode" =>
      "template_only_bus_exact_key_rename_and_life_information_physical_split",
    "sourceSaved" => false,
    "candidateSaveCountForThisVersion" => 1,
    "reopened" => true,
    "canonicalMeaningChanged" => false,
    "busExtension" => "bus_access_v1",
    "busExtensionInputPolicy" => "all_or_none",
    "lifeInformationPhysicalTargets" => 2,
    "lifeInformationFixedDecoration" => "life_information_bullets_fixed",
    "sharedRuntimeChanged" => false,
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
    "startingCommit" => "b6c2f7b43616894a1dc300d545c06fc5330c780b",
    "branch" => "codex/gracevista-04-20260729-v291",
    "sourceCommit" => nil,
  },
  "illustrator" => {
    "application" => "Adobe Illustrator 2026",
    "version" => "30.4.0",
    "openDocumentsBefore" => 0,
    "openDocumentsAfter" => 0,
    "sourceChangedDuringDiagnostics" => false,
  },
  "scope" => {
    "templateOnly" => true,
    "gracevista02And03Changed" => false,
    "gracevista05Through16Changed" => false,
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
  "templateId" => "gracevista-4",
  "version" => VERSION,
  "originalFrozenInput" => frozen_input,
  "repair" => {
    "script" => "../../../scripts/20260729213500_repair_gracevista_04_v291_source.jsx",
    "changeScope" =>
      "bus-exact-name-and-life-information-template-only-physical-split",
    "busRenames" => {
      "primary_access_time" => "bus_ride_time_display",
      "secondary_station_name" => "bus_stop_quoted",
      "secondary_walking_time" => "bus_stop_walking_time",
    },
    "lifeSplit" => {
      "source" => "life_information_full",
      "dynamicTargets" => %w[
        life_information_name
        life_information_distance
      ],
      "fixedDecoration" => "life_information_bullets_fixed",
      "actualAiMaximumRows" => 4,
    },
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
    "changed" => false,
  },
  "releaseReady" => false,
}
write_json(TARGET_DIR.join("source_repair_contract.json"), repair)

TARGET_DIR.join("release-notes.md").write(<<~MARKDOWN)
  # gracevista-4 #{VERSION}

  状態: LOCAL GATE IN PROGRESS / VM DEFERRED / RELEASE BLOCKED

  - 全refs、全worktree、archive、LFSを確認し、既存`2026.07.22.1`と`2026.07.23.1`を上書きせず、次の未使用immutable versionとして作成しました。
  - unsupported custom bus operationを既存generic `bus_access_v1`のexact 3 key direct bindingへ置換しました。
  - `walking_time`はバス停徒歩と混同せずnon-rendered canonical controlにし、バス停徒歩の固定表示形式はtemplate value patternで`徒歩N分`を維持します。
  - `life_information_full`をcanonical name/distance 2 physical frames・2 exact bounds・fixed square bulletsへtemplate-only splitしました。実AI上限は4行です。
  - source AIは保存せず、candidateを1回だけ保存して閉じ、再openでexact names/layer flagsを確認しました。
  - source bundleにderived bounds、metadata、inspection、evidenceを混在させていません。
  - shared runtime、gracevista-02/03/05〜16、Blob、DB、activation、PROD、goldenは変更していません。
  - Windows VM Gate 4はgracevista-02〜16のlocal Gate 1〜3完了後まで意図的に保留です。
MARKDOWN

manifest = {
  "templateId" => "gracevista-4",
  "version" => VERSION,
  "sourceVersion" => "gracevista-4/2026.07.23.1@#{PREDECESSOR_AI_SHA}",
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
    "physicalNamedTextFrames" => 16,
    "propertyVersionPhysicalTarget" => false,
    "lifeInformationPhysicalTargets" => 2,
    "lifeInformationMaximumRows" => 4,
    "photoSlots" => 1,
    "planSlots" => 1,
    "equipmentComponents" => 12,
    "equipmentNamedSlots" => 28,
    "busAccessV1" => true,
    "busAccessInputPolicy" => "all_or_none",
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
    "sourceCommit is not pinned until the first local source commit",
  ],
  "allowedNextStep" =>
    "run local Gates 1 through 3 against this exact AI SHA without upload, activation, push, or golden updates",
}
write_json(TARGET_DIR.join("manifest.json"), manifest)
puts JSON.pretty_generate(manifest)
