#!/usr/bin/env ruby
# frozen_string_literal: true

# Gate3のprocess-fresh local Illustrator job matrixをtemporary copyとして構築する。

require "digest"
require "fileutils"
require "json"
require "pathname"

ROOT = Pathname(__dir__).parent
VERSION = ENV.fetch("GRACEVISTA_VERSION", "2026.07.29.5")
AI_SHA = ENV.fetch(
  "GRACEVISTA_AI_SHA256",
  "eee3c3fe5e2a652de1c94b731d22329570c89c34c98c09f6ce5ba07f79ea4e1e",
)
RUNTIME_JSX_SHA = ENV.fetch(
  "GRACEVISTA_RUNTIME_JSX_SHA256",
  "74174826c27d27dd02a9df7637752da37b9e4c224cf24f1fd6f60f292eb271ac",
)
SOURCE_DIR = ROOT.join("templates/gracevista-4", VERSION)
WORK_DIR = ROOT.join("work/gracevista-4-#{VERSION}-candidate")
DERIVED_DIR = WORK_DIR.join("derived")
GATE2_SUMMARY = WORK_DIR.join("evidence/gate2/gate2-summary.json")
JOBS_DIR = WORK_DIR.join("evidence/gate3/jobs")
RUNTIME_JSX = Pathname(
  "/Users/takekimukaida/.codex/worktrees/" \
    "gracevista-runtime-capabilities-20260729/residential-flyer/" \
    "packages/backend/illustrator/dist/inject_content_to_final_output.jsx",
)
PHOTO_SOURCE = Pathname(
  "/Users/takekimukaida/Documents/Internship/AITech/auto-flyer/" \
    "residential-flyer/output/pdf/" \
    "normal03-v1-2026.07.19.6-release-blockers-20260720/" \
    "demo-standard-full-source-head-baseline-same-input-v6-final/" \
    "job-packages/runtime/normal/before/input/img/living.jpg",
)
PLAN_SOURCE = Pathname(
  "/Users/takekimukaida/Documents/Internship/AITech/auto-flyer/" \
    "residential-flyer/output/pdf/" \
    "normal03-v1-2026.07.19.6-release-blockers-20260720/" \
    "room-normalization-and-plan-cover-e2e-v2/job-packages/plans/" \
    "chisan-ratio/runtime/input/plan.ai",
)

CASE_SPECS = {
  "source" => {text: :source, equipment: [], media: false},
  "normal-renovation" => {
    text: "normal-renovation",
    equipment: %w[system_kitchen unit_bath all_wallpaper house_cleaning],
    media: false,
  },
  "reform" => {text: "reform", equipment: %w[toilet], media: false},
  "long" => {
    text: "long",
    equipment: :all,
    media: false,
  },
  "empty" => {text: "empty", equipment: [], media: false},
  "bus-complete" => {
    text: "normal-renovation",
    bus: "complete",
    equipment: [],
    media: false,
  },
  "bus-empty" => {
    text: "normal-renovation",
    bus: "empty",
    equipment: [],
    media: false,
  },
  "bus-long" => {
    text: "normal-renovation",
    bus: "long",
    equipment: [],
    media: false,
  },
  "bus-partial" => {
    text: "normal-renovation",
    equipment: [],
    media: false,
    preflight_error: "bus_access_v1_partial",
  },
  "bus-malformed" => {
    text: "normal-renovation",
    equipment: [],
    media: false,
    preflight_error: "bus_access_v1_malformed",
  },
  "bus-negative" => {
    text: "normal-renovation",
    equipment: [],
    media: false,
    preflight_error: "bus_access_v1_negative",
  },
  "bus-excess" => {
    text: "normal-renovation",
    equipment: [],
    media: false,
    preflight_error: "bus_access_v1_excess",
  },
  "bus-repeat-a" => {
    text: "normal-renovation",
    bus: "repeat",
    equipment: [],
    media: false,
  },
  "bus-repeat-b" => {
    text: "normal-renovation",
    bus: "repeat",
    equipment: [],
    media: false,
  },
  "life-0" => {text: "life-0", equipment: [], media: false},
  "life-1" => {text: "life-1", equipment: [], media: false},
  "life-2" => {text: "life-2", equipment: [], media: false},
  "life-3" => {text: "life-3", equipment: [], media: false},
  "life-4" => {text: "life-4", equipment: [], media: false},
  "life-partial" => {
    text: "normal-renovation",
    equipment: [],
    media: false,
    preflight_error: "life_information_partial_pair",
  },
  "equipment-zero" => {
    text: "normal-renovation",
    equipment: [],
    media: false,
  },
  "equipment-one" => {
    text: "normal-renovation",
    equipment: %w[system_kitchen],
    media: false,
  },
  "equipment-partial" => {
    text: "normal-renovation",
    equipment: %w[system_kitchen toilet all_wallpaper],
    media: false,
  },
  "equipment-all" => {
    text: "normal-renovation",
    equipment: :all,
    media: false,
  },
  "equipment-unknown" => {
    text: "normal-renovation",
    equipment: %w[unknown_component],
    media: false,
    expected_error: "equipment_embedded_unknown_component",
  },
  "equipment-malformed" => {
    text: "normal-renovation",
    equipment: :malformed,
    media: false,
    expected_error: "equipment_selection_invalid",
  },
  "equipment-repeat" => {
    text: "normal-renovation",
    equipment: %w[toilet flooring],
    media: false,
  },
  "photo-plan" => {
    text: "normal-renovation",
    equipment: [],
    media: true,
  },
}.freeze

def read_json(path)
  JSON.parse(path.read)
end

def write_json(path, payload)
  FileUtils.mkdir_p(path.dirname)
  path.write("#{JSON.pretty_generate(payload)}\n")
end

def sha256(path)
  Digest::SHA256.file(path).hexdigest
end

def equipment_meta(contract)
  components = {}
  groups = {}
  contract.fetch("groups").each do |group_id, group|
    groups[group_id] = group.merge("labelId" => group.fetch("labelComponentId"))
    components[group.fetch("labelComponentId")] = {
      "kind" => "label",
      "group" => group_id,
      "order" => 0,
    }
    group.fetch("orderedItemComponentIds").each_with_index do |component_id, index|
      components[component_id] = {
        "kind" => "item",
        "group" => group_id,
        "order" => (index + 1) * 10,
      }
    end
  end
  {
    "version" => 3,
    "sourceMode" => contract.fetch("sourceMode"),
    "layoutProfile" => contract,
    "groups" => groups,
    "components" => components,
  }
end

abort("candidate AI SHA mismatch") unless
  sha256(SOURCE_DIR.join("base_templete.ai")) == AI_SHA
abort("runtime JSX SHA mismatch") unless
  RUNTIME_JSX.file? && sha256(RUNTIME_JSX) == RUNTIME_JSX_SHA
abort("photo source missing") unless PHOTO_SOURCE.file?
abort("plan source missing") unless PLAN_SOURCE.file?
abort("Gate2 did not pass") unless
  read_json(GATE2_SUMMARY).fetch("status") == "pass"
abort("jobs already exist: #{JOBS_DIR}") if JOBS_DIR.exist?

base_adjusted = read_json(DERIVED_DIR.join("adjusted_text_bounds.json"))
equipment_contract = read_json(SOURCE_DIR.join("equipment_slot_contract.json"))
equipment_icon_meta = equipment_meta(equipment_contract)
item_ids = equipment_contract.dig("commonApi", "supportedItemIds")
gate2 = read_json(GATE2_SUMMARY)
text_case_maps = gate2.fetch("adapterCases").filter_map do |entry|
  [entry.fetch("id"), entry.fetch("displayTextMap")] if entry["status"] == "pass"
end.to_h
bus_case_maps = gate2.fetch("busResolverCases").filter_map do |entry|
  [entry.fetch("id"), entry.fetch("busValues")] if entry["status"] == "pass"
end.to_h
source_display_map = base_adjusted.fetch("textBounds").to_h do |entry|
  [entry.fetch("name"), entry.dig("sourceTextFrame", "contents").to_s]
end
source_display_map["renovation_summary_inline"] =
  text_case_maps.fetch("source").fetch("renovation_summary_inline")
plan_sha = sha256(PLAN_SOURCE)

CASE_SPECS.each do |case_id, spec|
  case_dir = JOBS_DIR.join(case_id)
  input_dir = case_dir.join("input")
  output_dir = case_dir.join("output")
  FileUtils.mkdir_p(input_dir)
  FileUtils.mkdir_p(output_dir)
  FileUtils.cp(
    SOURCE_DIR.join("base_templete.ai"),
    input_dir.join("final_templete.ai"),
    preserve: true,
  )
  FileUtils.cp(RUNTIME_JSX, case_dir.join("inject_content_to_final_output.jsx"))
  adjusted = Marshal.load(Marshal.dump(base_adjusted))
  adjusted["displayTextMap"] =
    if spec.fetch(:text) == :source
      source_display_map
    else
      text_case_maps.fetch(spec.fetch(:text))
    end
  adjusted["displayTextMap"] =
    adjusted["displayTextMap"].merge(bus_case_maps.fetch(spec[:bus])) if spec[:bus]
  adjusted["displayRunsMap"] = {}
  adjusted["layoutDirectives"] = {}
  selected = spec.fetch(:equipment)
  selected = item_ids if selected == :all
  if selected == :malformed
    adjusted["equipmentSelection"] = "system_kitchen"
    selected_for_manifest = ["malformed:string"]
  else
    adjusted["equipmentSelection"] =
      item_ids.to_h { |id| [id, selected.include?(id)] }
    selected.each do |id|
      adjusted["equipmentSelection"][id] = true unless item_ids.include?(id)
    end
    selected_for_manifest = selected
  end
  adjusted["equipmentIconMeta"] = equipment_icon_meta
  adjusted["runtimeCapabilities"] = {
    "supportsBandOverride" => false,
    "supportsQr" => false,
  }
  adjusted["outputPurpose"] =
    "gracevista-4-#{VERSION}-#{case_id}-local-gate3"
  write_json(input_dir.join("adjusted_text_bounds.json"), adjusted)

  media = spec.fetch(:media)
  if media
    FileUtils.mkdir_p(input_dir.join("img"))
    FileUtils.mkdir_p(input_dir.join("plan"))
    FileUtils.cp(PHOTO_SOURCE, input_dir.join("img/living.jpg"))
    FileUtils.cp(PLAN_SOURCE, input_dir.join("plan/plan.ai"))
    FileUtils.cp(
      SOURCE_DIR.join("image_replace.config.json"),
      input_dir.join("image_replace.config.json"),
    )
  end
  config = {
    "inputAi" => "./input/final_templete.ai",
    "targetTextBoundsJson" => "./input/adjusted_text_bounds.json",
    "adjustedTextBoundsJson" => "./output/adjusted_text_bounds.json",
    "outputAi" => "./output/final_output.ai",
    "outputPdf" => "./output/final_output.pdf",
    "logFile" => "./output/inject_content_to_final_output.log",
    "imageReplaceConfigJson" =>
      media ? "./input/image_replace.config.json" : "",
    "bandReplace" => {"enabled" => false},
    "qrReplace" => {"enabled" => false},
    "planReplace" => if media
      {
        "enabled" => true,
        "sourceAi" => "./input/final_templete.ai",
        "targetLayer" => "__plan_bounds_debug__",
        "targetName" => "plan",
        "requireName" => true,
        "asset" => "./input/plan/plan.ai",
        "assetSha256" => plan_sha,
        "fitMode" => "cover",
        "alignAnchor" => "CENTER",
        "preserveRotation" => true,
        "cleanupLayer" => "図面",
        "destinationLayer" => "図面",
        "placeAt" => "BEGINNING",
      }
    else
      {"enabled" => false}
    end,
    "closeDocumentAfterExport" => true,
    "quitAppAtEnd" => false,
    "selfFitting" => true,
  }
  write_json(case_dir.join("inject_content_to_final_output.config.json"), config)
  write_json(
    case_dir.join("job-manifest.json"),
    {
      "caseId" => case_id,
      "version" => VERSION,
      "sourceAiSha256" => AI_SHA,
      "runtimeJsxSha256" => RUNTIME_JSX_SHA,
      "selectedEquipmentIds" => selected_for_manifest,
      "photoSlots" => media ? 1 : 0,
      "planSlots" => media ? 1 : 0,
      "expectedError" => spec[:expected_error],
      "preflightError" => spec[:preflight_error],
      "releaseReady" => false,
    },
  )
end

puts "gracevista-4 #{VERSION} Gate3 local matrix prepared"
puts "jobs: #{CASE_SPECS.keys.join(', ')}"
puts "source AI SHA-256: #{AI_SHA}"
