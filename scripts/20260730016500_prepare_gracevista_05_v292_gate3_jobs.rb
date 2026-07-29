#!/usr/bin/env ruby
# frozen_string_literal: true

# Gate3のprocess-fresh local Illustrator job matrixをtemporary copyとして構築する。

require "digest"
require "fileutils"
require "json"
require "pathname"

ROOT = Pathname(__dir__).parent
VERSION = ENV.fetch("GRACEVISTA_VERSION", "2026.07.29.2")
AI_SHA = ENV.fetch(
  "GRACEVISTA_AI_SHA",
  "1693c3de53e075c90208c9f9da7ac62de53eccd01e625276d6d38b2980e39a30",
)
RUNTIME_COMMIT = "1de6fa2cf5ca0d801dbcd871ead2a0d577bc1d38"
RUNTIME_JSX_SHA = "1afd50468e99c7c37ebd49a49753227c98bb3e5bb2b39aa034bec60a728004f5"
SOURCE_DIR = ROOT.join("templates/gracevista-5", VERSION)
WORK_DIR = ROOT.join("work/gracevista-5-#{VERSION}-candidate")
DERIVED_DIR = WORK_DIR.join("derived")
GATE2_SUMMARY = WORK_DIR.join("evidence/gate2/gate2-summary.json")
JOBS_DIR = WORK_DIR.join("evidence/gate3/jobs")
RUNTIME_ROOT = Pathname(
  "/Users/takekimukaida/.codex/worktrees/" \
    "gracevista-runtime-capabilities-20260729/residential-flyer",
)
RUNTIME_JSX = RUNTIME_ROOT.join(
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
  "source" => {text: :source, equipment: []},
  "normal-renovation" => {
    text: "normal",
    equipment: %w[system_kitchen unit_bath all_wallpaper house_cleaning],
  },
  "reform" => {text: "reform", equipment: %w[toilet]},
  "long" => {
    text: "long",
    display_overrides: {
      "additional_selling_point_4" => "ペット飼育可（細則有・犬猫合計2匹まで）",
      "bus_stop_quoted" => "「佐賀駅バスセンター」",
    },
    equipment: :all,
  },
  "empty" => {text: "empty", equipment: []},
  "bus-complete" => {text: "normal", bus: "complete", equipment: []},
  "bus-empty" => {text: "normal", bus: "empty", equipment: []},
  "bus-long" => {text: "normal", bus: "long", equipment: []},
  "bus-partial" => {
    text: "normal", equipment: [], preflight_error: "bus_access_v1_partial",
  },
  "bus-malformed" => {
    text: "normal", equipment: [], preflight_error: "bus_access_v1_malformed",
  },
  "bus-negative" => {
    text: "normal", equipment: [], preflight_error: "bus_access_v1_negative",
  },
  "bus-excess" => {
    text: "normal", equipment: [], preflight_error: "bus_access_v1_excess",
  },
  "bus-repeat-a" => {text: "normal", bus: "repeat", equipment: []},
  "bus-repeat-b" => {text: "normal", bus: "repeat", equipment: []},
  "selling-0" => {text: "normal", point: "count-0", equipment: []},
  "selling-1" => {text: "normal", point: "count-1", equipment: []},
  "selling-2" => {text: "normal", point: "count-2", equipment: []},
  "selling-3" => {text: "normal", point: "count-3", equipment: []},
  "selling-4" => {text: "normal", point: "count-4", equipment: []},
  "selling-long" => {
    text: "normal",
    point: "count-4",
    display_overrides: {
      "additional_selling_point_4" => "ペット飼育可（細則有・犬猫合計2匹まで）",
    },
    equipment: [],
  },
  "selling-excess" => {
    text: "normal", equipment: [], preflight_error: "additional_selling_points_v1_excess",
  },
  "selling-gap" => {
    text: "normal", equipment: [], preflight_error: "additional_selling_points_v1_gap",
  },
  "selling-duplicate" => {
    text: "normal", equipment: [], preflight_error: "additional_selling_points_v1_duplicate",
  },
  "selling-negative" => {
    text: "normal", equipment: [], preflight_error: "additional_selling_points_v1_negative",
  },
  "selling-whitespace" => {
    text: "normal", equipment: [], preflight_error: "additional_selling_points_v1_whitespace",
  },
  "selling-malformed" => {
    text: "normal", equipment: [], preflight_error: "additional_selling_points_v1_malformed",
  },
  "selling-repeat-a" => {text: "normal", point: "repeat", equipment: []},
  "selling-repeat-b" => {text: "normal", point: "repeat", equipment: []},
  "life-0" => {text: "normal", life_rows: 0, equipment: []},
  "life-1" => {text: "normal", life_rows: 1, equipment: []},
  "life-2" => {text: "normal", life_rows: 2, equipment: []},
  "life-3" => {text: "normal", life_rows: 3, equipment: []},
  "life-4" => {text: "normal", life_rows: 4, equipment: []},
  "life-5" => {text: "normal", life_rows: 5, equipment: []},
  "equipment-zero" => {text: "normal", equipment: []},
  "equipment-one" => {text: "normal", equipment: %w[system_kitchen]},
  "equipment-partial" => {
    text: "normal", equipment: %w[system_kitchen toilet all_wallpaper],
  },
  "equipment-all" => {text: "normal", equipment: :all},
  "equipment-unknown" => {
    text: "normal",
    equipment: %w[unknown_component],
    expected_error: "equipment_embedded_unknown_component",
  },
  "equipment-malformed" => {
    text: "normal",
    equipment: :malformed,
    expected_error: "equipment_selection_invalid",
  },
  "equipment-repeat-a" => {
    text: "normal", equipment: %w[toilet flooring],
  },
  "equipment-repeat-b" => {
    text: "normal", equipment: %w[toilet flooring],
  },
  "photo-only" => {text: "normal", equipment: [], photo: true},
  "plan-only" => {text: "normal", equipment: [], plan: true},
  "photo-plan" => {
    text: "normal", equipment: [], photo: true, plan: true,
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
abort("runtime commit mismatch") unless
  `git -C #{RUNTIME_ROOT} rev-parse HEAD`.strip == RUNTIME_COMMIT
abort("runtime JSX SHA mismatch") unless
  RUNTIME_JSX.file? && sha256(RUNTIME_JSX) == RUNTIME_JSX_SHA
abort("photo source missing") unless PHOTO_SOURCE.file?
abort("plan source missing") unless PLAN_SOURCE.file?
abort("Gate2 did not pass") unless read_json(GATE2_SUMMARY).fetch("status") == "pass"
abort("jobs already exist: #{JOBS_DIR}") if JOBS_DIR.exist?

base_adjusted = read_json(DERIVED_DIR.join("adjusted_text_bounds.json"))
equipment_contract = read_json(SOURCE_DIR.join("equipment_slot_contract.json"))
equipment_icon_meta = equipment_meta(equipment_contract)
item_ids = equipment_contract.dig("commonApi", "supportedItemIds")
gate2 = read_json(GATE2_SUMMARY)
text_case_maps = gate2.fetch("adapterResults").filter_map do |entry|
  [entry.fetch("id"), entry.fetch("displayTextMap")] if entry["status"] == "pass"
end.to_h
bus_case_maps = gate2.fetch("busResolverResults").filter_map do |entry|
  [entry.fetch("id"), entry.fetch("values")] if entry["status"] == "pass"
end.to_h
point_case_maps = gate2.fetch("sellingPointResolverResults").filter_map do |entry|
  next unless entry["status"] == "pass" && entry.fetch("additionalValues").any?

  [
    entry.fetch("id"),
    entry.fetch("canonicalPointValues").merge(entry.fetch("additionalValues")),
  ]
end.to_h
source_display_map = base_adjusted.fetch("textBounds").to_h do |entry|
  [entry.fetch("name"), entry.dig("sourceTextFrame", "contents").to_s]
end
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
  display_map =
    spec.fetch(:text) == :source ?
      source_display_map.dup :
      text_case_maps.fetch(spec.fetch(:text)).dup
  display_map.merge!(bus_case_maps.fetch(spec[:bus])) if spec[:bus]
  display_map.merge!(point_case_maps.fetch(spec[:point])) if spec[:point]
  if spec.key?(:life_rows)
    count = spec.fetch(:life_rows)
    display_map["life_information_name"] =
      Array.new(count) { |index| "周辺施設#{index + 1}" }.join("\n")
    display_map["life_information_distance"] =
      Array.new(count) { |index| "約#{(index + 1) * 100}m" }.join("\n")
  end
  display_map.merge!(spec.fetch(:display_overrides, {}))
  adjusted["displayTextMap"] = display_map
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
    "gracevista-5-#{VERSION}-#{case_id}-local-gate3"
  write_json(input_dir.join("adjusted_text_bounds.json"), adjusted)

  photo = spec.fetch(:photo, false)
  plan = spec.fetch(:plan, false)
  if photo
    FileUtils.mkdir_p(input_dir.join("img"))
    FileUtils.cp(PHOTO_SOURCE, input_dir.join("img/living.jpg"))
    FileUtils.cp(
      SOURCE_DIR.join("image_replace.config.json"),
      input_dir.join("image_replace.config.json"),
    )
  end
  if plan
    FileUtils.mkdir_p(input_dir.join("plan"))
    FileUtils.cp(PLAN_SOURCE, input_dir.join("plan/plan.ai"))
  end
  config = {
    "inputAi" => "./input/final_templete.ai",
    "targetTextBoundsJson" => "./input/adjusted_text_bounds.json",
    "adjustedTextBoundsJson" => "./output/adjusted_text_bounds.json",
    "outputAi" => "./output/final_output.ai",
    "outputPdf" => "./output/final_output.pdf",
    "logFile" => "./output/inject_content_to_final_output.log",
    "imageReplaceConfigJson" =>
      photo ? "./input/image_replace.config.json" : "",
    "bandReplace" => {"enabled" => false},
    "qrReplace" => {"enabled" => false},
    "planReplace" => if plan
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
      "runtimeCommit" => RUNTIME_COMMIT,
      "runtimeJsxSha256" => RUNTIME_JSX_SHA,
      "selectedEquipmentIds" => selected_for_manifest,
      "photoSlots" => photo ? 1 : 0,
      "planSlots" => plan ? 1 : 0,
      "expectedError" => spec[:expected_error],
      "preflightError" => spec[:preflight_error],
      "releaseReady" => false,
    },
  )
end

puts "gracevista-5 #{VERSION} Gate3 local matrix prepared"
puts "case count: #{CASE_SPECS.length}"
puts "jobs: #{CASE_SPECS.keys.join(', ')}"
puts "source AI SHA-256: #{AI_SHA}"
