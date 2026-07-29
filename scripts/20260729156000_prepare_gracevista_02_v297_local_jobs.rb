#!/usr/bin/env ruby
# frozen_string_literal: true

# Gate 2/3のlocal Illustrator runtime matrixをfresh temporary job copyで作る。

require "digest"
require "fileutils"
require "json"
require "pathname"

ROOT = Pathname(__dir__).parent
VERSION = "2026.07.29.7"
AI_SHA256 = "f0c90e1a9d4286a6da36564a0567e7d44f96814cbf785091187fafc4fc4564c3"
SOURCE_DIR = ROOT.join("templates", "gracevista-2", VERSION)
DERIVED_DIR = ROOT.join("work", "gracevista-2-#{VERSION}-candidate", "derived")
GATE2_DIR = ROOT.join(
  "work",
  "gracevista-2-#{VERSION}-candidate",
  "evidence",
  "gate2",
)
JOBS_DIR = GATE2_DIR.join("local-jobs")
RUNTIME_JSX = Pathname(
  "/Users/takekimukaida/.codex/worktrees/" \
    "gracevista-runtime-capabilities-20260729/residential-flyer/" \
    "packages/backend/illustrator/dist/" \
    "inject_content_to_final_output.jsx",
)
PHOTO_SOURCE_DIR = Pathname(
  "/Users/takekimukaida/Documents/Internship/AITech/auto-flyer/" \
    "residential-flyer/output/pdf/" \
    "normal03-v1-2026.07.19.6-release-blockers-20260720/" \
    "demo-standard-full-source-head-baseline-same-input-v6-final/" \
    "job-packages/runtime/normal/before/input/img",
)
PLAN_SOURCE = Pathname(
  "/Users/takekimukaida/Documents/Internship/AITech/auto-flyer/" \
    "residential-flyer/output/pdf/" \
    "normal03-v1-2026.07.19.6-release-blockers-20260720/" \
    "room-normalization-and-plan-cover-e2e-v2/job-packages/plans/" \
    "chisan-ratio/runtime/input/plan.ai",
)
CASE_SPECS = {
  "source" => {payload: nil, equipment: [], media: false},
  "normal" => {
    payload: "api-payload-normal.json",
    equipment: %w[system_kitchen unit_bath all_wallpaper house_cleaning],
    media: true,
  },
  "long" => {
    payload: "api-payload-long.json",
    equipment: %w[
      system_kitchen unit_bath washstand toilet fittings dishwasher
      all_wallpaper flooring house_cleaning
    ],
    media: true,
  },
  "empty" => {payload: :empty, equipment: [], media: false},
  "reform" => {
    payload: "api-payload-reform.json",
    equipment: %w[toilet fittings flooring],
    media: true,
  },
  "repeat-a" => {
    payload: "api-payload-normal.json",
    equipment: %w[system_kitchen unit_bath all_wallpaper house_cleaning],
    media: true,
  },
  "repeat-b" => {
    payload: "api-payload-normal.json",
    equipment: %w[system_kitchen unit_bath all_wallpaper house_cleaning],
    media: true,
  },
  "unknown-equipment" => {
    payload: "api-payload-normal.json",
    equipment: %w[unknown_component],
    media: false,
    expectedError: "equipment_embedded_unknown_component",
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
  sha256(SOURCE_DIR.join("base_templete.ai")) == AI_SHA256
abort("runtime JSX SHA mismatch") unless
  sha256(RUNTIME_JSX) ==
    "5d8bad12f3f5996e50f7144085c58419772865423134719fd4bd8950ce16dd4b"
abort("missing photo source") unless PHOTO_SOURCE_DIR.join("kitchen.jpg").file?
abort("missing photo source") unless PHOTO_SOURCE_DIR.join("living.jpg").file?
abort("missing plan source") unless PLAN_SOURCE.file?
requested_case_id = ENV["CASE_ID"]
case_specs = if requested_case_id
  abort("unknown CASE_ID: #{requested_case_id}") unless
    CASE_SPECS.key?(requested_case_id)
  {requested_case_id => CASE_SPECS.fetch(requested_case_id)}
else
  CASE_SPECS
end
case_specs.each_key do |case_id|
  case_dir = JOBS_DIR.join(case_id)
  abort("refusing to overwrite local job: #{case_dir}") if case_dir.exist?
end

base_adjusted = read_json(DERIVED_DIR.join("adjusted_text_bounds.json"))
contract = read_json(SOURCE_DIR.join("equipment_slot_contract.json"))
equipment_icon_meta = equipment_meta(contract)
item_ids = equipment_icon_meta.fetch("components").filter_map do |id, spec|
  id if spec.fetch("kind") == "item"
end
source_display_map = base_adjusted.fetch("textBounds").to_h do |entry|
  source_frame = entry.fetch("sourceTextFrame")
  [entry.fetch("name"), source_frame.fetch("contents")]
end
source_room_pair = [
  source_display_map.fetch("room_name"),
  source_display_map.fetch("room_number"),
].join("\n")
source_display_map["room_name"] = source_room_pair
source_display_map["room_number"] = source_room_pair
empty_display_map = source_display_map.transform_values { "" }
plan_sha256 = sha256(PLAN_SOURCE)

case_specs.each do |case_id, spec|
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
  payload_spec = spec.fetch(:payload)
  if payload_spec.nil?
    adjusted["displayTextMap"] = source_display_map
    adjusted["displayRunsMap"] = {}
    adjusted["layoutDirectives"] = {}
  elsif payload_spec == :empty
    adjusted["displayTextMap"] = empty_display_map
    adjusted["displayRunsMap"] = {}
    adjusted["layoutDirectives"] = {}
  else
    payload = read_json(GATE2_DIR.join(payload_spec))
    %w[displayTextMap displayRunsMap layoutDirectives].each do |key|
      adjusted[key] = payload.fetch(key)
    end
    if case_id == "long"
      %w[point1 point2 point3].each do |key|
        adjusted.fetch("displayTextMap")[key] = source_display_map.fetch(key)
      end
    end
  end
  selected_ids = spec.fetch(:equipment)
  adjusted["equipmentSelection"] = item_ids.to_h do |id|
    [id, selected_ids.include?(id)]
  end
  selected_ids.each do |id|
    adjusted["equipmentSelection"][id] = true unless item_ids.include?(id)
  end
  adjusted["equipmentIconMeta"] = equipment_icon_meta
  adjusted["runtimeCapabilities"] = {
    "supportsBandOverride" => false,
    "supportsQr" => false,
  }
  adjusted["outputPurpose"] = "gracevista-2-#{VERSION}-#{case_id}-local-gate"
  write_json(input_dir.join("adjusted_text_bounds.json"), adjusted)

  media = spec.fetch(:media)
  if media
    FileUtils.mkdir_p(input_dir.join("img"))
    FileUtils.mkdir_p(input_dir.join("plan"))
    FileUtils.cp(
      PHOTO_SOURCE_DIR.join("kitchen.jpg"),
      input_dir.join("img", "exterior.jpg"),
    )
    FileUtils.cp(
      PHOTO_SOURCE_DIR.join("living.jpg"),
      input_dir.join("img", "living.jpg"),
    )
    FileUtils.cp(PLAN_SOURCE, input_dir.join("plan", "plan.ai"))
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
        "assetSha256" => plan_sha256,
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
      "sourceAiSha256" => AI_SHA256,
      "runtimeJsxSha256" => sha256(RUNTIME_JSX),
      "selectedEquipmentIds" => selected_ids,
      "photoSlots" => media ? 2 : 0,
      "planSlots" => media ? 1 : 0,
      "expectedError" => spec[:expectedError],
      "releaseReady" => false,
    },
  )
end

puts "gracevista-2 #{VERSION} local matrix prepared"
puts "jobs: #{case_specs.keys.join(', ')}"
puts "source AI SHA-256: #{AI_SHA256}"
