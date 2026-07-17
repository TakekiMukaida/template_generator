#!/usr/bin/env ruby
# frozen_string_literal: true

# Builds a canonical 18-key fixture from the legacy normal-03 source job.
# It does not use a template-shaped legacy payload as worker input: legacy
# combined display values are split into the standard residential contract.

require "digest"
require "json"
require "optparse"
require "pathname"

ROOT = Pathname.new(__dir__).parent.expand_path.freeze
TEMPLATE_ID = "normal-03-v1"
VERSION = "2026.07.18.1"
CANONICAL_KEYS = %w[
  property_version property_type is_it_done completion_date price room_size room_type
  life_information_distance life_information_name walking_time station_name line railway
  detail point3 point2 point1 room_name
].freeze

def read_json(path)
  JSON.parse(path.read)
rescue JSON::ParserError => error
  abort "invalid JSON #{path}: #{error.message}"
end

def write_json(path, value)
  path.dirname.mkpath
  path.write(JSON.pretty_generate(value) + "\n")
end

def sha256(path)
  Digest::SHA256.file(path).hexdigest
end

def text_hash(value)
  Digest::SHA256.hexdigest(value.to_s.gsub("\r\n", "\n").gsub("\r", "\n"))
end

def expect!(condition, message)
  abort "visual-reference fixture generation failed: #{message}" unless condition
end

def split_completion(value)
  marker = "完了予定"
  expect!(value.end_with?(marker), "legacy completion value does not end in #{marker.inspect}: #{value.inspect}")
  [value.delete_suffix(marker), marker]
end

def remove_bullet(value, field)
  marker = "● "
  expect!(value.start_with?(marker), "legacy #{field} lacks #{marker.inspect}: #{value.inspect}")
  value.delete_prefix(marker)
end

options = {
  legacy_job: Pathname.new("/Users/takekimukaida/Documents/Internship/AITech/auto-flyer/templete_generator/output/pdf/normal-03-v1-source-reference/job"),
  output_dir: ROOT.join("test/fixtures/normal-03-v1/#{VERSION}"),
  proof_dir: ROOT.join("output/residential_validation/#{TEMPLATE_ID}-#{VERSION}-build-r6/qa/visual-reference-equivalent")
}
OptionParser.new do |parser|
  parser.on("--legacy-job PATH") { |value| options[:legacy_job] = Pathname.new(value).expand_path }
  parser.on("--output-dir PATH") { |value| options[:output_dir] = Pathname.new(value).expand_path }
  parser.on("--proof-dir PATH") { |value| options[:proof_dir] = Pathname.new(value).expand_path }
end.parse!

legacy_job = options.fetch(:legacy_job).expand_path
output_dir = options.fetch(:output_dir).expand_path
proof_dir = options.fetch(:proof_dir).expand_path
legacy_property_path = legacy_job.join("input/property_input.json")
legacy_adjusted_path = legacy_job.join("output/adjusted_text_bounds.json")
legacy_pdf_path = legacy_job.join("output/final_output.pdf")
legacy_textframes_path = proof_dir.join("legacy-textframes.json")
patch_config_path = ROOT.join("config", TEMPLATE_ID, VERSION, "illustrator_patch.config.json")
[legacy_property_path, legacy_adjusted_path, legacy_pdf_path, legacy_textframes_path, patch_config_path].each do |path|
  expect!(path.file?, "required source is missing: #{path}")
end

legacy_property = read_json(legacy_property_path)
legacy_input = legacy_property.fetch("displayTextMap")
legacy_runs = legacy_property.fetch("displayRunsMap", {})
legacy_adjusted = read_json(legacy_adjusted_path).fetch("items")
patch_config = read_json(patch_config_path)
legacy_frames = read_json(legacy_textframes_path).fetch("frames")

required_legacy_keys = %w[
  room_name completion_date_and_is_it_done price room_size room_type
  life_information_distance life_information_name walking_time station_name_with_brackets
  line_and_railway detail point3 point2 point1
]
expect!(required_legacy_keys.sort == legacy_input.keys.sort, "legacy property displayTextMap shape changed")
required_legacy_keys.each do |key|
  expect!(legacy_adjusted.key?(key), "legacy adjusted output lacks #{key}")
end

completion_date, is_it_done = split_completion(legacy_input.fetch("completion_date_and_is_it_done"))
route = legacy_input.fetch("line_and_railway")
railway = "札幌市営地下鉄"
expect!(route.start_with?(railway), "legacy route does not begin with #{railway.inspect}: #{route.inspect}")
line = route.delete_prefix(railway)
expect!(!line.empty?, "legacy route did not yield a line value")
property_type = patch_config.fetch("propertyType").fetch("contents")
expect!(property_type == "新規リノベーション物件", "unexpected legacy property-type literal: #{property_type.inspect}")
expect!(patch_config.fetch("propertyVersion").fetch("opacity").to_f.zero?, "property_version sentinel must remain invisible")

fixture_map = {
  "property_version" => "",
  "property_type" => property_type,
  "is_it_done" => is_it_done,
  "completion_date" => completion_date,
  "price" => legacy_input.fetch("price"),
  "room_size" => legacy_input.fetch("room_size"),
  "room_type" => legacy_input.fetch("room_type"),
  "life_information_distance" => legacy_input.fetch("life_information_distance"),
  "life_information_name" => legacy_input.fetch("life_information_name"),
  # The worker's standard pattern contributes 徒歩 and 分.  The final display,
  # not the transport payload, is the legacy literal 徒歩8分.
  "walking_time" => legacy_input.fetch("walking_time").scan(/[0-9０-９]+/).join,
  "station_name" => legacy_input.fetch("station_name_with_brackets"),
  "line" => line,
  "railway" => railway,
  "detail" => legacy_input.fetch("detail"),
  "point3" => remove_bullet(legacy_input.fetch("point3"), "point3"),
  "point2" => remove_bullet(legacy_input.fetch("point2"), "point2"),
  "point1" => legacy_input.fetch("point1"),
  "room_name" => legacy_input.fetch("room_name")
}
expect!(fixture_map.keys == CANONICAL_KEYS, "fixture does not preserve canonical key order")

legacy_final = required_legacy_keys.to_h do |key|
  [key, legacy_adjusted.fetch(key).fetch("finalText").to_s.gsub("\r\n", "\n").gsub("\r", "\n")]
end
expected_final = {
  "property_version" => "",
  "property_type" => property_type,
  "is_it_done" => is_it_done,
  "completion_date" => completion_date,
  "price" => legacy_final.fetch("price"),
  "room_size" => legacy_final.fetch("room_size"),
  "room_type" => legacy_final.fetch("room_type"),
  "life_information_distance" => legacy_final.fetch("life_information_distance"),
  "life_information_name" => legacy_final.fetch("life_information_name"),
  "walking_time" => legacy_final.fetch("walking_time"),
  "station_name" => legacy_final.fetch("station_name_with_brackets"),
  "line" => line,
  "railway" => railway,
  "detail" => legacy_final.fetch("detail"),
  "point3" => legacy_final.fetch("point3"),
  "point2" => legacy_final.fetch("point2"),
  "point1" => legacy_final.fetch("point1"),
  "room_name" => legacy_final.fetch("room_name")
}

mapping = {
  "property_version" => {"legacySource" => "invisible canonical sentinel", "finalMode" => "empty"},
  "property_type" => {"legacySource" => "fixed legacy outline label", "finalMode" => "exactStaticLiteral"},
  "is_it_done" => {"legacySource" => "completion_date_and_is_it_done suffix", "finalMode" => "splitExact"},
  "completion_date" => {"legacySource" => "completion_date_and_is_it_done prefix", "finalMode" => "splitExact"},
  "life_information_distance" => {"legacySource" => "legacy display input", "finalMode" => "legacy leader-filled final text"},
  "walking_time" => {"legacySource" => "徒歩8分", "finalMode" => "worker numeric pattern produces exact legacy literal"},
  "station_name" => {"legacySource" => "station_name_with_brackets", "finalMode" => "exact"},
  "line" => {"legacySource" => "line_and_railway suffix", "finalMode" => "joined with railway"},
  "railway" => {"legacySource" => "line_and_railway prefix", "finalMode" => "joined with line"},
  "point3" => {"legacySource" => "point3 without legacy bullet prefix", "finalMode" => "worker prefix produces exact legacy literal"},
  "point2" => {"legacySource" => "point2 without legacy bullet prefix", "finalMode" => "worker prefix produces exact legacy literal"}
}
CANONICAL_KEYS.each { |key| mapping[key] ||= {"legacySource" => key, "finalMode" => "exact"} }

fixture_path = output_dir.join("canonical-visual-reference-equivalent.json")
proof_path = proof_dir.join("visual-reference-equivalent-input-contract.json")
fixture = {
  "displayTextMap" => fixture_map,
  # Preserve the legacy property input's room-size run. It yields the legacy
  # 11.407pt rendered value through the ordinary worker run mechanism.
  "displayRunsMap" => legacy_runs
}
write_json(fixture_path, fixture)

proof = {
  "schemaVersion" => 1,
  "templateId" => TEMPLATE_ID,
  "version" => VERSION,
  "status" => "pass",
  "purpose" => "Legacy source-reference equivalent canonical payload for valid coordinate-only visual comparison.",
  "canonicalKeys" => CANONICAL_KEYS,
  "canonicalFixture" => {"path" => fixture_path.to_s, "sha256" => sha256(fixture_path)},
  "legacySources" => {
    "propertyInput" => {"path" => legacy_property_path.to_s, "sha256" => sha256(legacy_property_path)},
    "adjustedTextBounds" => {"path" => legacy_adjusted_path.to_s, "sha256" => sha256(legacy_adjusted_path)},
    "finalPdf" => {"path" => legacy_pdf_path.to_s, "sha256" => sha256(legacy_pdf_path)},
    "readOnlyTextFrameExtraction" => {"path" => legacy_textframes_path.to_s, "sha256" => sha256(legacy_textframes_path), "frameCount" => legacy_frames.length},
    "propertyTypeOutlineSpecification" => {"path" => patch_config_path.to_s, "sha256" => sha256(patch_config_path), "literal" => property_type}
  },
  "keyMapping" => CANONICAL_KEYS.to_h { |key| [key, mapping.fetch(key)] },
  "canonicalInputTextByKey" => fixture_map,
  "canonicalInputRunsByKey" => legacy_runs,
  "legacyFinalDisplayTextByCanonicalKey" => expected_final,
  "legacyFinalDisplayTextHashes" => expected_final.to_h { |key, value| [key, text_hash(value)] },
  "legacyJoinedDisplayGroups" => {
    "railway+line" => {"value" => route, "sha256" => text_hash(route), "legacyKey" => "line_and_railway"},
    "completion_date+is_it_done" => {"value" => legacy_final.fetch("completion_date_and_is_it_done"), "sha256" => text_hash(legacy_final.fetch("completion_date_and_is_it_done")), "legacyKey" => "completion_date_and_is_it_done"}
  },
  "literalPreservation" => {
    "detail" => "exact legacy final text including bullets, punctuation, dates, spaces and parenthesis",
    "lifeInformation" => "legacy full-width parenthesis preserved; generated dot leaders are hashed from legacy final output",
    "points" => "legacy bullets are generated by the standard worker pattern and exact final text is hashed",
    "walkingTime" => "legacy display 徒歩8分 is reconstructed by the worker's standard numeric pattern",
    "station" => "legacy Japanese brackets are retained verbatim"
  },
  "generatedJsonDirectEdit" => false
}
write_json(proof_path, proof)
puts JSON.pretty_generate({"fixture" => fixture_path.to_s, "proof" => proof_path.to_s, "status" => proof.fetch("status")})
