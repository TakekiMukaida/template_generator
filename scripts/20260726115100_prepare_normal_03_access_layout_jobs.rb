#!/usr/bin/env ruby
# frozen_string_literal: true

require "digest"
require "fileutils"
require "json"
require "pathname"

ROOT = Pathname(__dir__).parent
VERSION = ENV.fetch("NORMAL03_VERSION", "2026.07.26.1")
CANDIDATE = ROOT / "work/normal-03-#{VERSION}-candidate"
BUNDLE = ROOT / ENV.fetch(
  "NORMAL03_SOURCE_BUNDLE",
  "work/normal-03-#{VERSION}-candidate/source-bundle",
)
DERIVED = CANDIDATE / "derived/adjusted_text_bounds.json"
OUTPUT_VARIANT = ENV.fetch(
  "NORMAL03_ACCESS_OUTPUT_VARIANT",
  "access-layout-jobs",
)
OUTPUT_ROOT = CANDIDATE / OUTPUT_VARIANT
STATION_VERTICAL_ALIGN = ENV["NORMAL03_STATION_VERTICAL_ALIGN"]
STATION_BOUND_TRANSLATE_Y = ENV.fetch(
  "NORMAL03_STATION_BOUND_TRANSLATE_Y",
  "0",
).to_f
PREDECESSOR_AI = ROOT / ENV.fetch(
  "NORMAL03_PREDECESSOR_AI",
  "work/normal-03-2026.07.25.21-candidate/source-bundle/base_templete.ai",
)
PREDECESSOR_JOBS = ROOT /
  "work/normal-03-2026.07.25.21-candidate/additional-property-jobs"
RUNTIME_JSX = ROOT.parent / "residential-flyer/packages/backend/illustrator" /
  "dist/inject_content_to_final_output.jsx"

CASES = [
  {
    "id" => "walk-8-station-3",
    "prototype" => "eclair-komatsushima-301",
    "walkingTime" => "8 分",
    "stationName" => "澄川駅",
    "stationLength" => 3,
    "kind" => "fixture",
  },
  {
    "id" => "walk-10-station-4",
    "prototype" => "eclair-komatsushima-301",
    "walkingTime" => "10 分",
    "stationName" => "一乗寺駅",
    "stationLength" => 4,
    "kind" => "fixture",
  },
  {
    "id" => "walk-12-station-5",
    "prototype" => "eclair-komatsushima-301",
    "walkingTime" => "12 分",
    "stationName" => "東照宮前駅",
    "stationLength" => 5,
    "kind" => "fixture",
  },
  {
    "id" => "walk-19-station-4",
    "prototype" => "eclair-komatsushima-301",
    "walkingTime" => "19 分",
    "stationName" => "東照宮駅",
    "stationLength" => 4,
    "kind" => "fixture",
  },
  {
    "id" => "walk-99-station-5",
    "prototype" => "eclair-komatsushima-301",
    "walkingTime" => "99 分",
    "stationName" => "千歳船橋駅",
    "stationLength" => 5,
    "kind" => "fixture",
  },
  {
    "id" => "eclair-komatsushima-301",
    "prototype" => "eclair-komatsushima-301",
    "walkingTime" => "12 分",
    "stationName" => "東照宮駅",
    "stationLength" => 4,
    "kind" => "property",
  },
  {
    "id" => "chisan-ichijoji-307",
    "prototype" => "chisan-ichijoji-307",
    "walkingTime" => "8 分",
    "stationName" => "一乗寺駅",
    "stationLength" => 4,
    "kind" => "property",
  },
].freeze

def read_json(path)
  JSON.parse(path.read)
end

def write_json(path, value)
  path.write(JSON.pretty_generate(value) + "\n")
end

def deep_copy(value)
  Marshal.load(Marshal.dump(value))
end

def sha256(path)
  Digest::SHA256.file(path).hexdigest
end

def copy_prototype_input(source, destination)
  FileUtils.mkdir_p(destination)
  source.children.each do |entry|
    next if %w[
      adjusted_text_bounds.json
      base_templete.ai
      final_templete.ai
      property_input.json
    ].include?(entry.basename.to_s)

    FileUtils.cp_r(entry, destination / entry.basename)
  end
end

def walking_time_runs(text)
  space_index = text.index(" ")
  raise "walking_time must contain a space: #{text.inspect}" unless space_index

  [
    {
      "start" => space_index,
      "end" => space_index + 1,
      "style" => {"baseFontSize" => 6},
      "label" => "space_before_minute_unit",
    },
    {
      "start" => space_index + 1,
      "end" => space_index + 2,
      "style" => {"baseFontSize" => 9},
      "label" => "minute_unit",
    },
  ]
end

required_paths = [
  BUNDLE / "base_templete.ai",
  DERIVED,
  PREDECESSOR_AI,
  RUNTIME_JSX,
]
required_paths.each do |path|
  abort("missing required file: #{path}") unless path.file?
end
abort("refusing to replace existing jobs: #{OUTPUT_ROOT}") if OUTPUT_ROOT.exist?

FileUtils.mkdir_p(OUTPUT_ROOT)
derived_template = read_json(DERIVED)
manifest_cases = []

CASES.each do |spec|
  prototype_root = PREDECESSOR_JOBS / spec.fetch("prototype")
  prototype_input = prototype_root / "input"
  prototype_property = read_json(prototype_input / "property_input.json")
  prototype_config = read_json(
    prototype_root / "inject-source-parity-final.config.json",
  )
  job_root = OUTPUT_ROOT / spec.fetch("id")
  input_root = job_root / "input"
  output_root = job_root / "output"
  FileUtils.mkdir_p(output_root)
  copy_prototype_input(prototype_input, input_root)

  FileUtils.cp(BUNDLE / "base_templete.ai", input_root / "base_templete.ai")
  FileUtils.cp(BUNDLE / "base_templete.ai", input_root / "final_templete.ai")
  FileUtils.cp(
    RUNTIME_JSX,
    job_root / "inject_content_to_final_output.jsx",
  )

  property_input = deep_copy(prototype_property)
  property_input.fetch("displayTextMap")["walking_time"] =
    spec.fetch("walkingTime")
  property_input.fetch("displayTextMap")["station_name"] =
    spec.fetch("stationName")
  property_input["displayRunsMap"] ||= {}
  property_input["displayRunsMap"]["walking_time"] =
    walking_time_runs(spec.fetch("walkingTime"))
  write_json(input_root / "property_input.json", property_input)

  adjusted = deep_copy(derived_template)
  station_entry = adjusted.fetch("textBounds").find do |entry|
    entry["name"] == "station_name"
  end
  abort("missing station_name") unless station_entry
  if STATION_VERTICAL_ALIGN
    station_entry.fetch("layoutPolicy")["verticalAlign"] =
      STATION_VERTICAL_ALIGN
  end
  if STATION_BOUND_TRANSLATE_Y.abs > 0.000_1
    station_entry["top"] += STATION_BOUND_TRANSLATE_Y
    station_entry.fetch("position")["y"] += STATION_BOUND_TRANSLATE_Y
    %w[bounds geometricBounds visibleBounds].each do |bounds_key|
      bounds = station_entry.fetch(bounds_key)
      bounds["top"] += STATION_BOUND_TRANSLATE_Y
      bounds["bottom"] += STATION_BOUND_TRANSLATE_Y
    end
  end
  %w[
    displayTextMap
    displayRunsMap
    layoutDirectives
    runtimeCapabilities
    equipmentSelection
    equipmentIconMeta
  ].each do |key|
    adjusted[key] = deep_copy(property_input[key]) if property_input.key?(key)
  end
  if adjusted["equipmentIconMeta"].is_a?(Hash)
    adjusted["equipmentIconMeta"]["layoutProfile"] =
      adjusted.fetch("equipmentIconLayoutProfile")
    property_input["equipmentIconMeta"] = adjusted["equipmentIconMeta"]
    write_json(input_root / "property_input.json", property_input)
  end
  adjusted["injectTextInput"] = true
  adjusted["outputPurpose"] =
    "normal-03-#{VERSION}-access-layout-#{spec.fetch('id')}"
  write_json(input_root / "adjusted_text_bounds.json", adjusted)

  prototype_config["quitAppAtEnd"] = false
  write_json(
    job_root / "inject_content_to_final_output.config.json",
    prototype_config,
  )
  write_json(
    job_root / "run-local-illustrator.config.json",
    {
      "jsx" => (job_root / "inject_content_to_final_output.jsx")
        .relative_path_from(ROOT).to_s,
      "reportJson" => (output_root / "guarded-run-report.json")
        .relative_path_from(ROOT).to_s,
      "requireInputUnchanged" => false,
      "jobs" => [
        {
          "id" => spec.fetch("id"),
          "sourceAi" => PREDECESSOR_AI.relative_path_from(ROOT).to_s,
          "inputAi" => (input_root / "final_templete.ai")
            .relative_path_from(ROOT).to_s,
          "outputAi" => (output_root / "final_output.ai")
            .relative_path_from(ROOT).to_s,
          "arguments" => [
            (job_root / "inject_content_to_final_output.config.json")
              .relative_path_from(ROOT).to_s,
          ],
        },
      ],
    },
  )

  manifest_cases << spec.merge(
    "jobRoot" => job_root.relative_path_from(ROOT).to_s,
    "sourceAiSha256" => sha256(BUNDLE / "base_templete.ai"),
    "predecessorAiSha256" => sha256(PREDECESSOR_AI),
    "runtimeJsxSha256" => sha256(
      job_root / "inject_content_to_final_output.jsx",
    ),
  )
end

write_json(
  OUTPUT_ROOT / "source-manifest.json",
  {
    "version" => VERSION,
    "candidateAi" => (BUNDLE / "base_templete.ai")
      .relative_path_from(ROOT).to_s,
    "candidateAiSha256" => sha256(BUNDLE / "base_templete.ai"),
    "predecessorAiSha256" => sha256(PREDECESSOR_AI),
    "runtimeJsx" => RUNTIME_JSX.to_s,
    "runtimeJsxSha256" => sha256(RUNTIME_JSX),
    "cases" => manifest_cases,
  },
)

puts "prepared #{CASES.length} Access layout jobs"
puts "candidate AI SHA-256: #{sha256(BUNDLE / 'base_templete.ai')}"
