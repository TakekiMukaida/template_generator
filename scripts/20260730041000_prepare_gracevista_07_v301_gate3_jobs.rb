#!/usr/bin/env ruby
# frozen_string_literal: true

# Gate3のprocess-fresh local Illustrator job matrixをtemporary copyとして構築する。

require "digest"
require "fileutils"
require "json"
require "pathname"

ROOT = Pathname(__dir__).parent
VERSION = ENV.fetch("GRACEVISTA_VERSION", "2026.07.30.1")
AI_SHA = ENV.fetch("GRACEVISTA_AI_SHA")
RUNTIME_COMMIT = "1de6fa2cf5ca0d801dbcd871ead2a0d577bc1d38"
RUNTIME_JSX_SHA =
  "1afd50468e99c7c37ebd49a49753227c98bb3e5bb2b39aa034bec60a728004f5"
SOURCE_DIR = ROOT.join("templates/gracevista-7", VERSION)
WORK_DIR = ROOT.join("work/gracevista-7-#{VERSION}-candidate")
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
PHOTO_LANDSCAPE = RUNTIME_ROOT.join(
  "storage/blob-assets/property-photos/" \
    "019f471b-cdfc-7eab-b2ca-5eed4385c698_living.jpg",
)
PHOTO_PORTRAIT = RUNTIME_ROOT.join(
  "storage/blob-assets/property-photos/" \
    "019f471b-cdfc-71af-b79b-7aedd288903c_bathroom.jpg",
)
PLAN_PORTRAIT = WORK_DIR.join("evidence/gate3/assets/plan-portrait.ai")
PLAN_LANDSCAPE = WORK_DIR.join("evidence/gate3/assets/plan-landscape.ai")
CASE_SPECS = {
  "source" => {text: :source, equipment: []},
  "normal-renovation" => {text: "normal", equipment: []},
  "reform" => {text: "reform", equipment: []},
  "long" => {text: "long", equipment: []},
  "empty" => {text: "empty", equipment: []},
  "error-unknown-logical" => {
    text: "normal",
    equipment: [],
    preflight_error: "unknown_logical_field",
  },
  "selling-0" => {text: "normal", point: "count-0", equipment: []},
  "selling-1" => {text: "normal", point: "count-1", equipment: []},
  "selling-2" => {text: "normal", point: "count-2", equipment: []},
  "selling-3" => {text: "normal", point: "count-3", equipment: []},
  "selling-4" => {text: "normal", point: "count-4", equipment: []},
  "selling-5" => {text: "normal", point: "count-5", equipment: []},
  "selling-long" => {text: "normal", point: "long", equipment: []},
  "selling-excess" => {
    text: "normal",
    equipment: [],
    preflight_error: "additional_selling_points_v1_excess",
  },
  "selling-gap" => {
    text: "normal",
    equipment: [],
    preflight_error: "additional_selling_points_v1_gap",
  },
  "selling-duplicate" => {
    text: "normal",
    equipment: [],
    preflight_error: "additional_selling_points_v1_duplicate",
  },
  "selling-whitespace" => {
    text: "normal",
    equipment: [],
    preflight_error: "additional_selling_points_v1_whitespace",
  },
  "selling-malformed" => {
    text: "normal",
    equipment: [],
    preflight_error: "additional_selling_points_v1_malformed",
  },
  "selling-non-opt" => {
    text: "normal",
    equipment: [],
    clear_extensions: true,
  },
  "selling-repeat-a" => {text: "normal", point: "repeat", equipment: []},
  "selling-repeat-b" => {text: "normal", point: "repeat", equipment: []},
  "photo-landscape" => {
    text: "normal", equipment: [], photo: :landscape,
  },
  "photo-portrait" => {
    text: "normal", equipment: [], photo: :portrait,
  },
  "photo-missing" => {
    text: "normal", equipment: [], preflight_error: "photo_asset_missing",
  },
  "photo-duplicate" => {
    text: "normal", equipment: [], preflight_error: "photo_slot_duplicate",
  },
  "photo-repeat-a" => {
    text: "normal", equipment: [], photo: :landscape,
  },
  "photo-repeat-b" => {
    text: "normal", equipment: [], photo: :landscape,
  },
  "plan-portrait" => {
    text: "normal", equipment: [], plan: :portrait,
  },
  "plan-landscape" => {
    text: "normal", equipment: [], plan: :landscape,
  },
  "plan-containment" => {
    text: "normal", equipment: [], plan: :landscape,
  },
  "plan-cleanup" => {
    text: "normal", equipment: [], plan: :portrait,
  },
  "plan-missing" => {
    text: "normal", equipment: [], preflight_error: "plan_asset_missing",
  },
  "plan-repeat-a" => {
    text: "normal", equipment: [], plan: :portrait,
  },
  "plan-repeat-b" => {
    text: "normal", equipment: [], plan: :portrait,
  },
  "equipment-zero" => {text: "normal", equipment: []},
  "equipment-one" => {text: "normal", equipment: :one},
  "equipment-partial" => {text: "normal", equipment: :partial},
  "equipment-all" => {text: "normal", equipment: :all},
  "equipment-unknown" => {
    text: "normal",
    equipment: :unknown,
    expected_error: "equipment_embedded_unknown_component",
  },
  "equipment-malformed" => {
    text: "normal",
    equipment: :malformed,
    expected_error: "equipment_selection_invalid",
  },
  "equipment-repeat-a" => {text: "normal", equipment: :repeat},
  "equipment-repeat-b" => {text: "normal", equipment: :repeat},
}.freeze
SELLING_LONG_GATE3_VALUES = {
  "point1" => "全棟総戸数1324戸・管理体制良好・大規模コミュニティ",
  "point2" => "ペット飼育可・生活利便性良好",
  "point3" => "管理体制良好・安心の住環境",
  "additional_selling_point_4" =>
    "フラット対面キッチン\n＋ペンダントライト",
  "additional_selling_point_5" => "天井アクセントクロス",
}.freeze
LONG_GATE3_VALUES = {
  "detail" =>
    "●所在地／東京都江戸川区南葛西7-2-3 " \
    "●構造／SRC造13階建2階部分 ●専有面積／70.52㎡ " \
    "●バルコニー面積／9.75㎡ ●管理形態／一部委託 " \
    "●現況／空室 ●引渡／即時",
  "point3" => "管理体制良好・安心の住環境",
  "additional_selling_point_4" =>
    "フラット対面キッチン\n＋ペンダントライト",
  "additional_selling_point_5" => "天井アクセントクロス",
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
abort("runtime JSX mismatch") unless
  RUNTIME_JSX.file? && sha256(RUNTIME_JSX) == RUNTIME_JSX_SHA
abort("Gate2 did not pass") unless
  read_json(GATE2_SUMMARY).fetch("status") == "pass"
abort("photo landscape missing") unless PHOTO_LANDSCAPE.file?
abort("photo portrait missing") unless PHOTO_PORTRAIT.file?
abort("plan portrait missing") unless PLAN_PORTRAIT.file?
abort("plan landscape missing") unless PLAN_LANDSCAPE.file?
abort("jobs already exist") if JOBS_DIR.exist?

base_adjusted = read_json(DERIVED_DIR.join("adjusted_text_bounds.json"))
equipment_contract = read_json(SOURCE_DIR.join("equipment_slot_contract.json"))
equipment_icon_meta = equipment_meta(equipment_contract)
item_ids = equipment_contract.dig("commonApi", "supportedItemIds")
gate2 = read_json(GATE2_SUMMARY)
adapter_maps = gate2.fetch("adapterResults").filter_map do |entry|
  [entry.fetch("id"), entry.fetch("finalMap")] if entry["status"] == "pass"
end.to_h
point_maps = gate2.fetch("sellingPointResolverResults").filter_map do |entry|
  next unless entry["status"] == "pass"

  canonical_values = entry.fetch("canonicalPointValues")
  canonical_map = %w[point1 point2 point3].zip(canonical_values).to_h
  [
    entry.fetch("id"),
    canonical_map.merge(entry.fetch("additionalValues")),
  ]
end.to_h
equipment_choices = {
  [] => [],
  one: [item_ids.fetch(0)],
  partial: item_ids.values_at(0, 3, 6),
  all: item_ids,
  repeat: item_ids.values_at(1, 4),
}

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
      adapter_maps.fetch("source").dup :
      adapter_maps.fetch(spec.fetch(:text)).dup
  display_map.merge!(point_maps.fetch(spec[:point])) if spec[:point]
  display_map.merge!(LONG_GATE3_VALUES) if case_id == "long"
  display_map.merge!(SELLING_LONG_GATE3_VALUES) if case_id == "selling-long"
  if spec[:clear_extensions]
    display_map["additional_selling_point_4"] = ""
    display_map["additional_selling_point_5"] = ""
  end
  adjusted["displayTextMap"] = display_map
  adjusted["displayRunsMap"] = {}
  adjusted["layoutDirectives"] = {}

  equipment_spec = spec.fetch(:equipment)
  if equipment_spec == :malformed
    adjusted["equipmentSelection"] = "system_kitchen"
    selected = ["malformed:string"]
  else
    selected =
      equipment_spec == :unknown ?
        ["unknown_component"] :
        equipment_choices.fetch(equipment_spec)
    adjusted["equipmentSelection"] = item_ids.to_h { |id| [id, selected.include?(id)] }
    adjusted["equipmentSelection"]["unknown_component"] = true if
      equipment_spec == :unknown
  end
  adjusted["equipmentIconMeta"] = equipment_icon_meta
  adjusted["runtimeCapabilities"] = {
    "supportsBandOverride" => false,
    "supportsQr" => false,
  }
  adjusted["outputPurpose"] =
    "gracevista-7-#{VERSION}-#{case_id}-local-gate3"
  write_json(input_dir.join("adjusted_text_bounds.json"), adjusted)

  photo_kind = spec[:photo]
  if photo_kind
    photo_source =
      photo_kind == :portrait ? PHOTO_PORTRAIT : PHOTO_LANDSCAPE
    FileUtils.mkdir_p(input_dir.join("img"))
    FileUtils.cp(photo_source, input_dir.join("img/living.jpg"))
    FileUtils.cp(
      SOURCE_DIR.join("image_replace.config.json"),
      input_dir.join("image_replace.config.json"),
    )
  end
  plan_kind = spec[:plan]
  plan_source =
    plan_kind == :landscape ? PLAN_LANDSCAPE : PLAN_PORTRAIT
  if plan_kind
    FileUtils.mkdir_p(input_dir.join("plan"))
    FileUtils.cp(plan_source, input_dir.join("plan/plan.ai"))
  end
  config = {
    "inputAi" => "./input/final_templete.ai",
    "targetTextBoundsJson" => "./input/adjusted_text_bounds.json",
    "adjustedTextBoundsJson" => "./output/adjusted_text_bounds.json",
    "outputAi" => "./output/final_output.ai",
    "outputPdf" => "./output/final_output.pdf",
    "logFile" => "./output/inject_content_to_final_output.log",
    "imageReplaceConfigJson" =>
      photo_kind ? "./input/image_replace.config.json" : "",
    "bandReplace" => {"enabled" => false},
    "qrReplace" => {"enabled" => false},
    "planReplace" => if plan_kind
      {
        "enabled" => true,
        "sourceAi" => "./input/final_templete.ai",
        "targetLayer" => "__plan_bounds_debug__",
        "targetName" => "plan",
        "requireName" => true,
        "asset" => "./input/plan/plan.ai",
        "assetSha256" => sha256(plan_source),
        "fitMode" => "contain",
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
      "selectedEquipmentIds" => selected,
      "selectedEquipmentCount" =>
        selected.count { |id| item_ids.include?(id) },
      "photoKind" => photo_kind&.to_s,
      "photoExpected" => !photo_kind.nil?,
      "planKind" => plan_kind&.to_s,
      "planExpected" => !plan_kind.nil?,
      "expectedError" => spec[:expected_error],
      "preflightError" => spec[:preflight_error],
      "releaseReady" => false,
    },
  )
end
puts "gracevista-07 #{VERSION} Gate3 jobs prepared"
puts "case count: #{CASE_SPECS.length}"
puts CASE_SPECS.keys.join(", ")
