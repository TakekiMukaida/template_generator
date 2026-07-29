#!/usr/bin/env ruby
# frozen_string_literal: true

# gracevista-04 の契約をpinned actual adapterとexact ownership規則で検査する。

require "digest"
require "fileutils"
require "json"
require "open3"
require "pathname"

RUNTIME_ROOT = Pathname(
  ENV.fetch(
    "GRACEVISTA_RUNTIME_ROOT",
    "/Users/takekimukaida/.codex/worktrees/" \
      "gracevista-runtime-capabilities-20260729/residential-flyer",
  ),
)
RUNTIME_COMMIT = ENV.fetch(
  "GRACEVISTA_RUNTIME_COMMIT",
  "7b05bebb179edb5c5595b1b51028d42da58a4d59",
)
API_IMAGE = ENV.fetch("GRACEVISTA_API_IMAGE", "residential-flyer-api:latest")
API_VENV_VOLUME = ENV.fetch(
  "GRACEVISTA_API_VENV_VOLUME",
  "residential-flyer_api_venv",
)
BUS_EXTENSION = "bus_access_v1"
BUS_KEYS = %w[
  bus_ride_time_display
  bus_stop_quoted
  bus_stop_walking_time
].freeze

def deep_copy(value)
  Marshal.load(Marshal.dump(value))
end

def validate_contract(contract)
  errors = []
  canonical_fields = contract.fetch("canonicalLogicalFields", [])
  physical_targets = contract.dig("physicalRenderTargets", "textFrames")
  physical_targets = [] unless physical_targets.is_a?(Array)
  duplicates = physical_targets.tally.select { |_name, count| count > 1 }.keys
  errors << "duplicate physical targets: #{duplicates.join(', ')}" unless duplicates.empty?

  bindings = contract.fetch("canonicalBindings", {})
  derived = contract.fetch("derivedBindings", {})
  extensions = contract.fetch("templateExtensions", {})
  unless bindings.is_a?(Hash) && derived.is_a?(Hash) && extensions.is_a?(Hash)
    return ["bindings, derivedBindings, and templateExtensions must be objects"]
  end

  writers = Hash.new { |hash, key| hash[key] = [] }
  bindings.each do |field, binding|
    unless canonical_fields.include?(field)
      errors << "unknown canonical binding: #{field}"
      next
    end
    unless binding.is_a?(Hash)
      errors << "invalid canonical binding: #{field}"
      next
    end
    case binding["kind"]
    when "text_frame"
      target = binding["textFrame"]
      errors << "direct binding must use identical textFrame/bounds: #{field}" unless
        target == binding["bounds"]
      errors << "missing physical target for direct binding: #{field}->#{target}" unless
        physical_targets.include?(target)
      writers[target] << "canonical:#{field}"
    when "derived_input"
      targets = binding["derivedTargets"] || [binding["derivedTarget"]]
      Array(targets).each do |target|
        errors << "missing derived binding: #{field}->#{target}" unless derived.key?(target)
      end
    when "non_rendered_control"
      errors << "non-rendered control must omit: #{field}" unless
        binding["renderBehavior"] == "omit"
    else
      errors << "unsupported canonical binding kind: #{field}=#{binding['kind']}"
    end
  end

  final_owners = Hash.new { |hash, key| hash[key] = [] }
  derived.each do |key, binding|
    unless binding.is_a?(Hash)
      errors << "invalid derived binding: #{key}"
      next
    end
    target = binding["target"]
    owner = binding["finalOwner"]
    errors << "derived key/target mismatch: #{key}->#{target}" unless key == target
    errors << "missing physical target for derived binding: #{key}->#{target}" unless
      physical_targets.include?(target)
    errors << "unsupported derived operation: #{key}=#{binding['operation']}" unless
      binding["operation"] == "join_nonempty"
    errors << "final owner must equal target: #{key}=#{owner}" unless owner == target
    errors << "derived sources must be canonical: #{key}" unless
      Array(binding["sources"]).all? { |source| canonical_fields.include?(source) }
    writers[target] << "derived:#{key}"
    final_owners[owner] << key
  end

  unknown_extensions = extensions.keys - [BUS_EXTENSION]
  errors << "unsupported template extensions: #{unknown_extensions.join(', ')}" unless
    unknown_extensions.empty?
  bus = extensions[BUS_EXTENSION]
  if bus
    errors << "bus_access_v1 status must be enabled" unless bus["status"] == "enabled"
    errors << "bus_access_v1 inputPolicy must be all_or_none" unless
      bus["inputPolicy"] == "all_or_none"
    errors << "bus_access_v1 logicalFields mismatch" unless bus["logicalFields"] == BUS_KEYS
    bus_bindings = bus["bindings"]
    if !bus_bindings.is_a?(Hash) || bus_bindings.keys != BUS_KEYS
      errors << "bus_access_v1 binding keys mismatch"
    else
      BUS_KEYS.each do |key|
        binding = bus_bindings[key]
        unless binding == {"kind" => "text_frame", "textFrame" => key, "bounds" => key}
          errors << "bus_access_v1 binding must be exact direct: #{key}"
          next
        end
        errors << "missing physical target for extension: #{key}" unless
          physical_targets.include?(key)
        writers[key] << "extension:#{BUS_EXTENSION}:#{key}"
      end
    end
  end

  writers.each do |target, owners|
    errors << "multi-write target: #{target}=#{owners.join(',')}" if owners.length > 1
  end
  final_owners.each do |owner, keys|
    errors << "duplicate final owner: #{owner}=#{keys.join(',')}" if keys.length > 1
  end
  physical_targets.uniq.each do |target|
    errors << "unowned physical target: #{target}" if writers[target].empty?
  end
  errors
end

def actual_adapter_result(contract_path)
  runtime_commit = Open3.capture2(
    "git",
    "-C",
    RUNTIME_ROOT.to_s,
    "rev-parse",
    "HEAD",
  ).first.strip
  raise "runtime commit mismatch: #{runtime_commit}" unless runtime_commit == RUNTIME_COMMIT

  python = <<~'PYTHON'
    import json
    from app.services.illustrator_jobs import _apply_canonical_render_contract

    with open("/contract/canonical_render_contract.json", encoding="utf-8") as stream:
      contract = json.load(stream)
    payload = {
      "displayTextMap": {
        "property_type": "新規リノベーション",
        "completion_date": "令和8年3月10日",
        "is_it_done": "完了",
        "railway": "JR",
        "line": "総武本線",
        "walking_time": "徒歩12分",
        "life_information_name": "千葉市立都小学校\n千葉市立加曽利中学校",
        "life_information_distance": "約880m(徒歩11分)\n約800m(徒歩10分)",
        "bus_ride_time_display": "バス12分",
        "bus_stop_quoted": "「後撰都町」",
        "bus_stop_walking_time": "停歩3分",
      },
      "displayRunsMap": {},
    }
    result = _apply_canonical_render_contract(
      payload,
      {"canonicalRenderContract": contract},
    )
    print(json.dumps(result, ensure_ascii=False, sort_keys=True))
  PYTHON
  command = [
    "docker",
    "run",
    "--rm",
    "-v",
    "#{RUNTIME_ROOT.join('packages/backend/api')}:/app:ro",
    "-v",
    "#{API_VENV_VOLUME}:/app/.venv",
    "-v",
    "#{contract_path.dirname}:/contract:ro",
    "-w",
    "/app",
    API_IMAGE,
    "uv",
    "run",
    "--no-sync",
    "python",
    "-c",
    python,
  ]
  stdout, stderr, status = Open3.capture3(*command)
  {
    "status" => status.success? ? "pass" : "fail",
    "exitStatus" => status.exitstatus,
    "stdout" => stdout,
    "stderr" => stderr,
  }
end

contract_path = Pathname(ARGV.fetch(0)).expand_path
output_path = Pathname(ARGV.fetch(1)).expand_path
contract = JSON.parse(contract_path.read)

mutations = {}

missing = deep_copy(contract)
missing.dig("physicalRenderTargets", "textFrames").delete("price")
mutations["missing"] = validate_contract(missing)

duplicate = deep_copy(contract)
duplicate.dig("physicalRenderTargets", "textFrames") << "price"
mutations["duplicate"] = validate_contract(duplicate)

multi_write = deep_copy(contract)
multi_write["derivedBindings"]["price_alias"] = {
  "kind" => "text_frame",
  "sources" => ["price"],
  "target" => "price",
  "bounds" => "price",
  "operation" => "join_nonempty",
  "separator" => "",
  "finalOwner" => "price",
}
mutations["multiWrite"] = validate_contract(multi_write)

ownership = deep_copy(contract)
ownership["derivedBindings"]["route_display"]["finalOwner"] =
  "renovation_summary_inline"
mutations["ownership"] = validate_contract(ownership)

adapter = actual_adapter_result(contract_path)
report = {
  "schemaVersion" => 1,
  "contractPath" => contract_path.to_s,
  "contractSha256" => Digest::SHA256.file(contract_path).hexdigest,
  "runtimeRoot" => RUNTIME_ROOT.to_s,
  "runtimeCommit" => RUNTIME_COMMIT,
  "actualAdapter" => adapter,
  "contractErrors" => validate_contract(contract),
  "negativeMutationErrors" => mutations,
  "negativeMutationDetection" => mutations.transform_values { |errors| !errors.empty? },
}
report["status"] =
  if adapter["status"] == "pass" && report["contractErrors"].empty?
    "pass"
  else
    "fail"
  end

FileUtils.mkdir_p(output_path.dirname)
output_path.write("#{JSON.pretty_generate(report)}\n")
puts JSON.pretty_generate(report)
exit(report["status"] == "pass" ? 0 : 1)
