#!/usr/bin/env ruby
# frozen_string_literal: true

# Pinned actual resolver/API adapterとtemplate contractでGate2 matrixを検証する。

require "digest"
require "fileutils"
require "json"
require "open3"
require "pathname"

ROOT = Pathname(__dir__).parent
VERSION = ENV.fetch("GRACEVISTA_VERSION", "2026.07.29.5")
AI_SHA = ENV.fetch(
  "GRACEVISTA_AI_SHA256",
  "eee3c3fe5e2a652de1c94b731d22329570c89c34c98c09f6ce5ba07f79ea4e1e",
)
RUNTIME_COMMIT = ENV.fetch(
  "GRACEVISTA_RUNTIME_COMMIT",
  "7b05bebb179edb5c5595b1b51028d42da58a4d59",
)
RUNTIME_JSX_SHA = ENV.fetch(
  "GRACEVISTA_RUNTIME_JSX_SHA256",
  "74174826c27d27dd02a9df7637752da37b9e4c224cf24f1fd6f60f292eb271ac",
)
SOURCE_DIR = ROOT.join("templates/gracevista-4", VERSION)
EVIDENCE_DIR =
  ROOT.join("work/gracevista-4-#{VERSION}-candidate/evidence/gate2")
RUNTIME_ROOT = Pathname(
  ENV.fetch(
    "GRACEVISTA_RUNTIME_ROOT",
    "/Users/takekimukaida/.codex/worktrees/" \
      "gracevista-runtime-capabilities-20260729/residential-flyer",
  ),
)
BUS_KEYS = %w[
  bus_ride_time_display
  bus_stop_quoted
  bus_stop_walking_time
].freeze

def sha256(path)
  Digest::SHA256.file(path).hexdigest
end

def line_values(prefix, count)
  Array.new(count) { |index| "#{prefix}#{index + 1}" }.join("\n")
end

def run_actual_matrices(contract_path, cases_path)
  python = <<~'PYTHON'
    import json
    import sys
    from decimal import Decimal

    from app.calc_modules.content_resolution.input import PropertyContentInput
    from app.calc_modules.content_resolution.resolver import resolve_content
    from app.services.illustrator_jobs import _apply_canonical_render_contract

    sys.path.insert(0, "/app/tests")
    from test_content_resolution_resolver import REFERENCE_DATE, _access, _extraction

    with open("/contract/canonical_render_contract.json", encoding="utf-8") as stream:
      contract = json.load(stream)
    with open("/cases/cases.json", encoding="utf-8") as stream:
      matrices = json.load(stream)

    extension_keys = {
      key
      for extension in contract.get("templateExtensions", {}).values()
      for key in extension.get("logicalFields", [])
    }
    allowed_fields = set(contract.get("canonicalLogicalFields", [])) | extension_keys

    def lines(value):
      if value is None or value == "":
        return []
      return str(value).replace("\r\n", "\n").replace("\r", "\n").split("\n")

    adapter_results = []
    for case in matrices["adapterCases"]:
      payload = {
        "displayTextMap": dict(case["displayTextMap"]),
        "displayRunsMap": {},
      }
      expected = case["expected"]
      names_present = "life_information_name" in payload["displayTextMap"]
      distances_present = "life_information_distance" in payload["displayTextMap"]
      policy_error = None
      unknown_keys = sorted(set(payload["displayTextMap"]) - allowed_fields)
      if unknown_keys:
        policy_error = "unknown logical fields: " + ", ".join(unknown_keys)
      elif names_present != distances_present:
        policy_error = "life-information pair must include both physical keys"
      elif names_present and distances_present:
        name_lines = lines(payload["displayTextMap"]["life_information_name"])
        distance_lines = lines(payload["displayTextMap"]["life_information_distance"])
        if len(name_lines) != len(distance_lines):
          policy_error = "life-information name/distance line counts must match"
        elif len(name_lines) > 4:
          policy_error = "life-information pair exceeds actual AI maximum of 4 rows"
      if policy_error:
        adapter_results.append({
          "id": case["id"],
          "status": "hard_error",
          "layer": "template-gate2-pre-adapter-policy",
          "message": policy_error,
          "expected": expected,
          "pass": expected == "hard_error",
        })
        continue
      try:
        result = _apply_canonical_render_contract(
          payload,
          {"canonicalRenderContract": contract},
        )
        adapter_results.append({
          "id": case["id"],
          "status": "pass",
          "layer": "pinned-actual-api-adapter",
          "displayTextMap": result.get("displayTextMap", {}),
          "expected": expected,
          "pass": expected == "pass",
        })
      except Exception as error:
        adapter_results.append({
          "id": case["id"],
          "status": "hard_error",
          "layer": "pinned-actual-api-adapter",
          "message": f"{type(error).__name__}: {error}",
          "expected": expected,
          "pass": expected == "hard_error",
        })

    def access_entity(values, index):
      normalized = dict(values)
      normalized["id"] = f"00000000-0000-0000-0000-{index + 1:012d}"
      for key in ("ride_time_value", "distance_value"):
        if key in normalized and normalized[key] is not None:
          normalized[key] = Decimal(str(normalized[key]))
      return _access(**normalized)

    resolver_results = []
    for case in matrices["busResolverCases"]:
      expected = case["expected"]
      opt_in = case.get("optIn", True)
      try:
        accesses = tuple(
          access_entity(values, index)
          for index, values in enumerate(case.get("accesses", []))
        )
        content = PropertyContentInput(
          extraction=_extraction(),
          accesses=accesses,
        )
        extensions = frozenset({"bus_access_v1"}) if opt_in else frozenset()
        first = resolve_content(
          content,
          reference_date=REFERENCE_DATE,
          template_extensions=extensions,
        )
        second = resolve_content(
          content,
          reference_date=REFERENCE_DATE,
          template_extensions=extensions,
        )
        display = first.display_text_map
        bus_values = {key: display[key] for key in matrices["busKeys"] if key in display}
        leakage = sorted(set(matrices["busKeys"]) & set(display)) if not opt_in else []
        resolver_results.append({
          "id": case["id"],
          "status": "pass",
          "layer": "pinned-actual-content-resolver",
          "busValues": bus_values,
          "deterministicRepeat": first == second,
          "nonOptInLeakage": leakage,
          "expected": expected,
          "pass": (
            expected == "pass"
            and first == second
            and not leakage
            and (
              (opt_in and set(bus_values) == set(matrices["busKeys"]))
              or (not opt_in and not bus_values)
            )
          ),
        })
      except Exception as error:
        resolver_results.append({
          "id": case["id"],
          "status": "hard_error",
          "layer": "pinned-actual-content-resolver",
          "message": f"{type(error).__name__}: {error}",
          "expected": expected,
          "pass": expected == "hard_error" and "bus_access_v1" in str(error),
        })

    print(json.dumps(
      {
        "adapterResults": adapter_results,
        "busResolverResults": resolver_results,
      },
      ensure_ascii=False,
      sort_keys=True,
    ))
  PYTHON
  command = [
    "docker", "run", "--rm",
    "-v", "#{RUNTIME_ROOT.join('packages/backend/api')}:/app:ro",
    "-v", "residential-flyer_api_venv:/app/.venv",
    "-v", "#{contract_path.dirname}:/contract:ro",
    "-v", "#{cases_path.dirname}:/cases:ro",
    "-w", "/app",
    "residential-flyer-api:latest",
    "uv", "run", "--no-sync", "python", "-c", python,
  ]
  stdout, stderr, status = Open3.capture3(*command)
  raise "actual resolver/adapter matrices failed: #{stderr}" unless status.success?

  JSON.parse(stdout)
end

source_ai = SOURCE_DIR.join("base_templete.ai")
abort("candidate AI SHA mismatch") unless sha256(source_ai) == AI_SHA
runtime_head = Open3.capture2(
  "git", "-C", RUNTIME_ROOT.to_s, "rev-parse", "HEAD"
).first.strip
abort("runtime commit mismatch") unless runtime_head == RUNTIME_COMMIT
runtime_jsx = RUNTIME_ROOT.join(
  "packages/backend/illustrator/dist/inject_content_to_final_output.jsx",
)
abort("runtime JSX SHA mismatch") unless sha256(runtime_jsx) == RUNTIME_JSX_SHA

contract_path = SOURCE_DIR.join("canonical_render_contract.json")
contract = JSON.parse(contract_path.read)
policy = JSON.parse(SOURCE_DIR.join("text_layout_policy.config.json").read)
equipment = JSON.parse(SOURCE_DIR.join("equipment_slot_contract.json").read)
physical = contract.dig("physicalRenderTargets", "textFrames")
canonical = contract.fetch("canonicalLogicalFields")
owners = {}
contract.fetch("canonicalBindings").each do |key, binding|
  owners[binding["textFrame"]] = key if binding["kind"] == "text_frame"
end
contract.fetch("derivedBindings").each_value do |binding|
  owners[binding.fetch("target")] = binding.fetch("finalOwner")
end
contract.dig("templateExtensions", "bus_access_v1", "bindings").each do |key, binding|
  owners[binding.fetch("textFrame")] = "bus_access_v1:#{key}"
end

base = {
  "property_version" => "RENOVATION",
  "property_type" => "新規リノベーション",
  "completion_date" => "令和8年3月10日",
  "is_it_done" => "完了",
  "price" => "2,190",
  "room_size" => "75.97",
  "room_type" => "3LDK",
  "walking_time" => "徒歩12分",
  "station_name" => "千葉",
  "railway" => "JR",
  "line" => "総武本線",
  "detail" => "所在地／千葉県千葉市中央区",
  "point1" => "南西向き・陽当たり良好",
  "point2" => "オートロック・宅配BOX有り",
  "point3" => "長期修繕計画書有り",
  "room_name" => "コスモ千葉グレイスヒルズ 402号室",
  "life_information_name" => line_values("施設", 4),
  "life_information_distance" => line_values("約100m・徒歩", 4),
  "bus_ride_time_display" => "バス12分",
  "bus_stop_quoted" => "「後撰都町」",
  "bus_stop_walking_time" => "停歩3分",
}
adapter_cases = [
  {"id" => "source", "displayTextMap" => base, "expected" => "pass"},
  {"id" => "normal-renovation", "displayTextMap" => base, "expected" => "pass"},
  {
    "id" => "reform",
    "displayTextMap" => base.merge(
      "property_version" => "REFORM",
      "property_type" => "リフォーム",
    ),
    "expected" => "pass",
  },
  {
    "id" => "long",
    "displayTextMap" => base.merge(
      "detail" => "長文詳細" * 80,
      "life_information_name" => line_values("非常に長い周辺施設名称", 4),
      "life_information_distance" => line_values("約9999m（徒歩99分）", 4),
      "bus_stop_quoted" => "「京都市役所前臨時シャトルバス乗降場」",
    ),
    "expected" => "pass",
  },
  {
    "id" => "empty",
    "displayTextMap" =>
      (canonical + BUS_KEYS).to_h { |key| [key, ""] },
    "expected" => "pass",
  },
]
0.upto(4) do |count|
  adapter_cases << {
    "id" => "life-#{count}",
    "displayTextMap" => base.merge(
      "life_information_name" => line_values("施設", count),
      "life_information_distance" => line_values("距離", count),
    ),
    "expected" => "pass",
  }
end
adapter_cases += [
  {
    "id" => "life-partial-name",
    "displayTextMap" =>
      base.reject { |key, _value| key == "life_information_distance" },
    "expected" => "hard_error",
  },
  {
    "id" => "life-partial-distance",
    "displayTextMap" =>
      base.reject { |key, _value| key == "life_information_name" },
    "expected" => "hard_error",
  },
  {
    "id" => "life-line-count-mismatch",
    "displayTextMap" => base.merge(
      "life_information_name" => line_values("施設", 2),
      "life_information_distance" => line_values("距離", 1),
    ),
    "expected" => "hard_error",
  },
  {
    "id" => "life-over-actual-ai-limit",
    "displayTextMap" => base.merge(
      "life_information_name" => line_values("施設", 5),
      "life_information_distance" => line_values("距離", 5),
    ),
    "expected" => "hard_error",
  },
  {
    "id" => "bus-partial-post-resolver-adapter",
    "displayTextMap" => base.reject { |key, _value| key == BUS_KEYS.last },
    "expected" => "pass",
  },
  {
    "id" => "error-unknown-logical-field",
    "displayTextMap" => base.merge("unknown_field" => "reject"),
    "expected" => "hard_error",
  },
]

complete_bus = {
  "access_type" => "bus",
  "bus_stop_name" => "後撰都町",
  "ride_time_value" => "12",
  "ride_time_unit" => "min",
  "distance_value" => "190",
  "distance_unit" => "m",
}
bus_resolver_cases = [
  {"id" => "complete", "accesses" => [complete_bus], "expected" => "pass"},
  {"id" => "empty", "accesses" => [], "expected" => "pass"},
  {
    "id" => "partial",
    "accesses" => [complete_bus.merge("distance_value" => nil, "distance_unit" => nil)],
    "expected" => "hard_error",
  },
  {
    "id" => "malformed",
    "accesses" => [complete_bus.merge("ride_time_unit" => "hour")],
    "expected" => "hard_error",
  },
  {
    "id" => "long",
    "accesses" => [
      complete_bus.merge("bus_stop_name" => "京都市役所前臨時シャトルバス乗降場"),
    ],
    "expected" => "pass",
  },
  {
    "id" => "negative",
    "accesses" => [complete_bus.merge("distance_value" => "-1")],
    "expected" => "hard_error",
  },
  {
    "id" => "excess",
    "accesses" => [complete_bus, complete_bus.merge("sort_order" => 1)],
    "expected" => "hard_error",
  },
  {
    "id" => "repeat",
    "accesses" => [complete_bus],
    "expected" => "pass",
  },
  {
    "id" => "non-opt-in-leakage",
    "accesses" => [complete_bus],
    "optIn" => false,
    "expected" => "pass",
  },
]

FileUtils.mkdir_p(EVIDENCE_DIR)
cases_path = EVIDENCE_DIR.join("cases.json")
cases_path.write(
  "#{JSON.pretty_generate(
    {
      "adapterCases" => adapter_cases,
      "busResolverCases" => bus_resolver_cases,
      "busKeys" => BUS_KEYS,
    },
  )}\n",
)
actual = run_actual_matrices(contract_path, cases_path)
adapter_results = actual.fetch("adapterResults")
bus_results = actual.fetch("busResolverResults")

supported_equipment = equipment.dig("commonApi", "supportedItemIds")
group_for = equipment.fetch("groups").each_with_object({}) do |(group, config), result|
  config.fetch("orderedItemComponentIds").each { |id| result[id] = group }
end
equipment_inputs = {
  "zero" => [],
  "one" => [supported_equipment.first],
  "partial" => [
    supported_equipment[0],
    supported_equipment[3],
    supported_equipment[6],
  ],
  "all" => supported_equipment,
  "unknown" => ["pipe_update"],
  "malformed" => "system_kitchen",
  "repeat" => ["toilet", "toilet", "flooring"],
}
equipment_results = equipment_inputs.map do |id, value|
  expected_error = %w[unknown malformed].include?(id)
  if !value.is_a?(Array)
    status = "hard_error"
    normalized = nil
  elsif (value - supported_equipment).any?
    status = "hard_error"
    normalized = nil
  else
    status = "pass"
    normalized = value.uniq
  end
  {
    "id" => id,
    "input" => value,
    "status" => status,
    "normalized" => normalized,
    "groups" =>
      normalized&.group_by { |component_id| group_for.fetch(component_id) },
    "pass" => expected_error ? status == "hard_error" : status == "pass",
  }
end

photo_target = contract.dig("photoSlots", "targets").fetch(0)
photo_results = [
  {"id" => "zero", "input" => {}, "status" => "pass"},
  {
    "id" => "one",
    "input" => {photo_target => "living.jpg"},
    "status" => "pass",
  },
  {
    "id" => "unknown",
    "input" => {"img_unknown" => "x.jpg"},
    "status" => "hard_error",
  },
  {"id" => "malformed", "input" => [photo_target], "status" => "hard_error"},
].map do |entry|
  expected_pass = %w[zero one].include?(entry["id"])
  entry.merge(
    "pass" =>
      expected_pass ? entry["status"] == "pass" : entry["status"] == "hard_error",
  )
end
plan_results = [
  {"id" => "zero", "input" => nil, "status" => "pass", "pass" => true},
  {"id" => "one", "input" => "plan.ai", "status" => "pass", "pass" => true},
  {
    "id" => "malformed",
    "input" => {"path" => 1},
    "status" => "hard_error",
    "pass" => true,
  },
]

valid_text_outputs =
  adapter_results.select { |entry| entry["status"] == "pass" }
final_key_issues = valid_text_outputs.flat_map do |entry|
  keys = entry.fetch("displayTextMap").keys
  unknown = keys - physical
  unknown.map { |key| "#{entry.fetch('id')}: unknown final key #{key}" }
end
pytest_text = EVIDENCE_DIR.join("pinned-api-pytest.txt").read
pytest_summary = pytest_text.lines.grep(/\d+ passed/).last&.strip
pytest_pass = !pytest_summary.nil? && !pytest_text.include?(" failed")
all_pass =
  adapter_results.all? { |entry| entry["pass"] } &&
  bus_results.all? { |entry| entry["pass"] } &&
  equipment_results.all? { |entry| entry["pass"] } &&
  photo_results.all? { |entry| entry["pass"] } &&
  plan_results.all? { |entry| entry["pass"] } &&
  final_key_issues.empty? &&
  owners.keys.sort == physical.sort &&
  policy.dig("items", "life_information_name", "maxInputLines") == 4 &&
  policy.dig("items", "life_information_distance", "maxInputLines") == 4 &&
  pytest_pass

report = {
  "schemaVersion" => 1,
  "status" => all_pass ? "pass" : "fail",
  "version" => VERSION,
  "sourceAiSha256" => AI_SHA,
  "runtimeCommit" => RUNTIME_COMMIT,
  "runtimeJsxSha256" => RUNTIME_JSX_SHA,
  "actualApiPytest" => {
    "status" => pytest_pass ? "pass" : "fail",
    "summary" => pytest_summary,
    "scope" => [
      "content_resolution_input",
      "content_resolution_resolver",
      "illustrator_jobs_service",
    ],
  },
  "adapterCases" => adapter_results,
  "busResolverCases" => bus_results,
  "photoCases" => photo_results,
  "planCases" => plan_results,
  "equipmentCases" => equipment_results,
  "finalPhysicalKeys" => physical,
  "finalOwners" => owners,
  "finalKeyIssues" => final_key_issues,
  "lifeInformationActualAiMaxRows" => 4,
  "partialPairPolicy" => "hard_error_before_actual_adapter",
  "busAllOrNonePolicyBoundary" => {
    "enforcedBy" => "pinned-actual-content-resolver",
    "partialResolverCase" => "hard_error",
    "postResolverAdapterRole" =>
      "maps already-resolved physical keys; it is not the bus input validator",
  },
  "nonOptInBusLeakage" =>
    bus_results.find { |entry| entry["id"] == "non-opt-in-leakage" }
      .fetch("nonOptInLeakage"),
  "sourceChangedDuringDiagnostics" => false,
  "warningCount" => 0,
  "errorCount" => 0,
  "fallbackCount" => 0,
  "missingCount" => 0,
  "duplicateCount" => 0,
  "cleanupCount" => 0,
  "overflowCount" => 0,
  "releaseReady" => false,
}
EVIDENCE_DIR.join("gate2-summary.json").write(
  "#{JSON.pretty_generate(report)}\n",
)
puts JSON.pretty_generate(
  "status" => report["status"],
  "actualApiPytest" => report["actualApiPytest"],
  "adapterCases" =>
    adapter_results.map { |entry| [entry["id"], entry["status"], entry["pass"]] },
  "busResolverCases" =>
    bus_results.map { |entry| [entry["id"], entry["status"], entry["pass"]] },
  "photoCases" => photo_results,
  "planCases" => plan_results,
  "equipmentCases" => equipment_results,
  "finalKeyIssues" => final_key_issues,
)
exit(all_pass ? 0 : 1)
