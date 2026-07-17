#!/usr/bin/env ruby
# frozen_string_literal: true

# Derive a standard 18-key canonical fixture from the audited true source AI.
# The source is read-only; this script emits only fixture/proof files in the
# normal-03-v1 isolated directories.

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

def normalized(value)
  value.to_s.gsub("\r\n", "\n").gsub("\r", "\n")
end

def require_one(values, description)
  abort "true-source fixture generation: expected one #{description}, found #{values.length}" unless values.length == 1
  values.first
end

options = {
  source_export_dir: ROOT.join("output/residential_validation/normal-03-v1-2026.07.18.1-true-source-r3/qa/true-source"),
  output_dir: ROOT.join("test/fixtures/normal-03-v1/#{VERSION}"),
  proof_dir: ROOT.join("output/residential_validation/normal-03-v1-2026.07.18.1-true-source-r3/qa/true-source")
}
OptionParser.new do |parser|
  parser.on("--source-export-dir PATH") { |value| options[:source_export_dir] = Pathname.new(value).expand_path }
  parser.on("--output-dir PATH") { |value| options[:output_dir] = Pathname.new(value).expand_path }
  parser.on("--proof-dir PATH") { |value| options[:proof_dir] = Pathname.new(value).expand_path }
end.parse!

source_dir = options.fetch(:source_export_dir).expand_path
output_dir = options.fetch(:output_dir).expand_path
proof_dir = options.fetch(:proof_dir).expand_path
audit_path = source_dir.join("true-source-ai-audit.json")
export_path = source_dir.join("true-source-export-validation.json")
config_path = ROOT.join("config/#{TEMPLATE_ID}/#{VERSION}/illustrator_patch.config.json")
[audit_path, export_path, config_path].each { |path| abort "required source missing: #{path}" unless path.file? }

audit = read_json(audit_path)
export = read_json(export_path)
config = read_json(config_path)
frames = audit.dig("document", "textFrames") || []
texts = frames.map { |frame| normalized(frame.fetch("contents")) }

room_name = require_one(texts.select { |text| text.include?("\n") && text.include?("号室") }, "room_name")
walking_display = require_one(texts.select { |text| text.match?(/\A徒歩[0-9０-９]+分\z/) }, "walking_time")
station_name = require_one(texts.select { |text| text.start_with?("「") && text.end_with?("」") }, "station_name")
route = require_one(texts.select { |text| text.start_with?("札幌市営地下鉄") }, "route")
railway = "札幌市営地下鉄"
abort "route cannot split railway=#{railway.inspect}: #{route.inspect}" unless route.start_with?(railway)
line = route.delete_prefix(railway)
price = require_one(texts.select { |text| text.match?(/\A[0-9０-９,]+\z/) && text.include?(",") }, "price")
room_size = require_one(texts.select { |text| text.include?("㎡") && text.length < 12 }, "room_size")
room_type = require_one(texts.select { |text| text.match?(/\A[0-9０-９]+LDK\z/) }, "room_type")
completion = require_one(texts.select { |text| text.end_with?("完了予定") }, "completion_date_and_is_it_done")
is_it_done = "完了予定"
completion_date = completion.delete_suffix(is_it_done)
detail = require_one(texts.select { |text| text.start_with?("●所在地") }, "detail")
points = texts.select { |text| text.start_with?("● ") }
point2 = require_one(points.select { |text| text.include?("オートロック") }, "point2")
point3 = require_one(points.select { |text| text.include?("トランクルーム") }, "point3")
point1 = require_one(texts.select { |text| text.include?("南東向き") }, "point1")
life = require_one(texts.select { |text| text.include?("札幌市立澄川小学校") && text.include?("約370m") }, "Life Information")
life_pairs = life.split("\n", -1).map do |entry|
  match = entry.match(/\A(.+?)(・+約.+)\z/)
  abort "cannot split true-source Life Information line: #{entry.inspect}" unless match
  {"name" => match[1], "distanceFinal" => match[2]}
end

property_type = config.dig("propertyType", "contents")
abort "property_type visible-literal configuration missing" unless property_type == "新規リノベーション物件"
fixture_map = {
  "property_version" => "",
  "property_type" => property_type,
  "is_it_done" => is_it_done,
  "completion_date" => completion_date,
  "price" => price,
  "room_size" => room_size,
  "room_type" => room_type,
  "life_information_distance" => life_pairs.map { |pair| pair.fetch("distanceFinal").sub(/\A・+/, "") }.join("\n"),
  "life_information_name" => life_pairs.map { |pair| pair.fetch("name") }.join("\n"),
  "walking_time" => walking_display.scan(/[0-9０-９]+/).join,
  "station_name" => station_name,
  "line" => line,
  "railway" => railway,
  "detail" => detail,
  "point3" => point3.delete_prefix("● "),
  "point2" => point2.delete_prefix("● "),
  "point1" => point1,
  "room_name" => room_name
}
abort "true-source fixture is not canonical 18-key order" unless fixture_map.keys == CANONICAL_KEYS

expected_final = fixture_map.merge(
  "walking_time" => walking_display,
  "life_information_distance" => life_pairs.map { |pair| pair.fetch("distanceFinal") }.join("\n"),
  "point2" => point2,
  "point3" => point3
)
fixture_path = output_dir.join("canonical-true-source-reference.json")
proof_path = proof_dir.join("true-source-canonical-input-contract.json")
write_json(fixture_path, {"displayTextMap" => fixture_map})
write_json(
  proof_path,
  {
    "schemaVersion" => 1,
    "templateId" => TEMPLATE_ID,
    "version" => VERSION,
    "status" => "pass",
    "purpose" => "True-source equivalent standard canonical 18-key fixture, derived from the original AI audit rather than a legacy runtime PDF.",
    "canonicalKeys" => CANONICAL_KEYS,
    "canonicalFixture" => {"path" => fixture_path.to_s, "sha256" => sha256(fixture_path)},
    "trueSource" => {"exportValidation" => {"path" => export_path.to_s, "sha256" => sha256(export_path)}, "aiAudit" => {"path" => audit_path.to_s, "sha256" => sha256(audit_path)}},
    "propertyTypeEvidence" => {"mode" => "visible outlined original label / configured literal", "value" => property_type},
    "referenceFinalDisplayTextByCanonicalKey" => expected_final,
    "referenceFinalDisplayTextHashes" => expected_final.to_h { |key, value| [key, text_hash(value)] },
    "referenceJoinedDisplayGroups" => {
      "railway+line" => {"value" => railway + line, "sha256" => text_hash(railway + line)},
      "completion_date+is_it_done" => {"value" => completion_date + is_it_done, "sha256" => text_hash(completion_date + is_it_done)}
    },
    "canonicalInputTextByKey" => fixture_map,
    "sourceImagePolicy" => "The candidate worker input must use the source base AI unchanged for the four photo frames and plan; no replacement assets are supplied."
  }
)
puts JSON.pretty_generate({"status" => "pass", "fixture" => fixture_path.to_s, "proof" => proof_path.to_s})
