#!/usr/bin/env ruby
# frozen_string_literal: true

require "digest"
require "fileutils"
require "json"
require "open3"
require "optparse"
require "pathname"
require "time"

ROOT = Pathname.new(__dir__).parent.expand_path
VERSION = "2026.07.18.1"
WORK_DIR = ROOT.join("work/normal-01", VERSION)
CANONICAL_KEYS = %w[
  property_version
  property_type
  is_it_done
  completion_date
  price
  room_size
  room_type
  life_information_distance
  life_information_name
  walking_time
  station_name
  line
  railway
  detail
  point3
  point2
  point1
  room_name
].freeze
PYTHON_RESOLVER_DRIVER = <<~'PYTHON'
  import json
  import sys
  import uuid
  from datetime import date

  from app.calc_modules.content_resolution.input import PropertyContentInput
  from app.calc_modules.content_resolution.resolver import resolve_content

  wrapped = json.load(sys.stdin)
  content = PropertyContentInput.from_extracted_data(
    wrapped["extractedData"],
    flyer_id=uuid.UUID("00000000-0000-0000-0000-0000000000f1"),
  )
  payload = resolve_content(
    content,
    reference_date=date.fromisoformat(wrapped["referenceDate"]),
  ).to_payload()
  json.dump(payload, sys.stdout, ensure_ascii=False, indent=2)
  sys.stdout.write("\n")
PYTHON

options = {
  residential_repo: ENV["RESIDENTIAL_FLYER_REPO"],
  input_dir: WORK_DIR.join("input/resolver"),
  output_dir: WORK_DIR.join("output/canonical"),
  provenance: WORK_DIR.join("output/resolver-provenance.json"),
}

OptionParser.new do |parser|
  parser.banner = "Usage: ruby scripts/20260718_export_normal_01_canonical_fixtures.rb --residential-repo DIR"
  parser.on("--residential-repo DIR", "residential-flyer repository") do |value|
    options[:residential_repo] = value
  end
  parser.on("--input-dir DIR", "wrapped extracted-data fixtures") do |value|
    options[:input_dir] = Pathname.new(value).expand_path
  end
  parser.on("--output-dir DIR", "canonical resolver payload output") do |value|
    options[:output_dir] = Pathname.new(value).expand_path
  end
end.parse!

abort("--residential-repo または RESIDENTIAL_FLYER_REPO が必要です") unless options[:residential_repo]

residential_repo = Pathname.new(options[:residential_repo]).expand_path
resolver_path = residential_repo.join(
  "packages/backend/api/app/calc_modules/content_resolution/resolver.py",
)
abort("resolverが見つかりません: #{resolver_path}") unless resolver_path.file?

input_paths = Dir.glob(options[:input_dir].join("*.json")).sort.map { |path| Pathname.new(path) }
abort("resolver入力fixtureがありません: #{options[:input_dir]}") if input_paths.empty?

options[:output_dir].mkpath
fixture_provenance = []
input_paths.each do |input_path|
  wrapped = JSON.parse(input_path.read)
  case_id = wrapped.fetch("caseId")
  stdout, stderr, status = Open3.capture3(
    "docker",
    "compose",
    "exec",
    "-T",
    "api",
    "uv",
    "run",
    "python",
    "-c",
    PYTHON_RESOLVER_DRIVER,
    stdin_data: input_path.read,
    chdir: residential_repo.to_s,
  )
  abort("actual resolver failed for #{case_id}:\n#{stderr}\n#{stdout}") unless status.success?

  payload = JSON.parse(stdout)
  actual_keys = payload.fetch("displayTextMap").keys
  unless actual_keys.sort == CANONICAL_KEYS.sort
    abort("canonical key mismatch for #{case_id}: #{actual_keys.sort.inspect}")
  end

  expected_empty_keys = wrapped.fetch("expectedEmptyKeys").sort
  actual_empty_keys = payload.fetch("displayTextMap").filter_map do |key, value|
    key if value.to_s.empty?
  end.sort
  unless actual_empty_keys == expected_empty_keys
    abort(
      "unexpected empty keys for #{case_id}: " \
      "expected=#{expected_empty_keys.inspect} actual=#{actual_empty_keys.inspect}",
    )
  end

  output_path = options[:output_dir].join("#{case_id}.json")
  output_path.write(JSON.pretty_generate(payload) + "\n")
  fixture_provenance << {
    "caseId" => case_id,
    "classification" => wrapped.fetch("classification"),
    "referenceDate" => wrapped.fetch("referenceDate"),
    "expectedEmptyKeys" => expected_empty_keys,
    "input" => input_path.relative_path_from(ROOT).to_s,
    "inputSha256" => Digest::SHA256.file(input_path).hexdigest,
    "output" => output_path.relative_path_from(ROOT).to_s,
    "outputSha256" => Digest::SHA256.file(output_path).hexdigest,
  }
end

commit, commit_error, commit_status = Open3.capture3(
  "git", "rev-parse", "HEAD", chdir: residential_repo.to_s,
)
abort("residential-flyer commit取得失敗: #{commit_error}") unless commit_status.success?

provenance = {
  "generatedAt" => Time.now.iso8601,
  "generator" => File.basename(__FILE__),
  "method" => "running docker compose api service and importing the actual content_resolution resolver",
  "residentialFlyerRepository" => residential_repo.to_s,
  "residentialFlyerCommit" => commit.strip,
  "resolverPath" => resolver_path.to_s,
  "resolverSha256" => Digest::SHA256.file(resolver_path).hexdigest,
  "canonicalKeys" => CANONICAL_KEYS,
  "fixtures" => fixture_provenance,
}
options[:provenance].dirname.mkpath
options[:provenance].write(JSON.pretty_generate(provenance) + "\n")

puts "actual resolver fixtures generated: #{fixture_provenance.length}"
fixture_provenance.each { |fixture| puts "- #{fixture.fetch('caseId')}: #{fixture.fetch('outputSha256')}" }
