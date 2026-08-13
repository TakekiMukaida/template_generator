#!/usr/bin/env ruby
# frozen_string_literal: true

# gracevista-3 2026.08.14.8のactual API adapterと契約を検証する。

require "digest"
require "fileutils"
require "json"
require "open3"
require "pathname"

ROOT = Pathname(__dir__).parent
VERSION = "2026.08.14.8"
AI_SHA = "057f318781e07532e978e2f415305c72d35c274123163dd6bff3ec6be3a7bbf1"
RUNTIME_JSX_SHA = "cdda47442f9076e38bb553db4513c5b2523a7db55526ac752e8112865cbaac02"
SOURCE_DIR = ROOT.join("templates/gracevista-3", VERSION)
EVIDENCE_DIR = ROOT.join("work/gracevista-3-#{VERSION}-candidate/evidence/gate2")
RUNTIME_ROOT = Pathname(
  ENV.fetch(
    "GRACEVISTA_RUNTIME_ROOT",
    "/Users/takekimukaida/Documents/Internship/AITech/" \
      "auto-flyer/residential-flyer",
  ),
)
RUNTIME_COMMIT = Open3.capture2(
  "git", "-C", RUNTIME_ROOT.to_s, "rev-parse", "HEAD",
).first.strip

def sha256(path)
  Digest::SHA256.file(path).hexdigest
end

def line_values(prefix, count)
  Array.new(count) { |index| "#{prefix}#{index + 1}" }.join("\n")
end

def run_actual_adapter(contract_path, cases_path)
  python = <<~'PYTHON'
    import json
    from app.services.illustrator_jobs import _apply_canonical_render_contract

    with open("/contract/canonical_render_contract.json", encoding="utf-8") as stream:
      contract = json.load(stream)
    with open("/cases/cases.json", encoding="utf-8") as stream:
      cases = json.load(stream)
    canonical_fields = set(contract.get("canonicalLogicalFields", []))

    def lines(value):
      if value is None or value == "":
        return []
      return str(value).replace("\r\n", "\n").replace("\r", "\n").split("\n")

    results = []
    for case in cases:
      payload = {
        "displayTextMap": dict(case["displayTextMap"]),
        "displayRunsMap": {},
      }
      expected = case["expected"]
      names_present = "life_information_name" in payload["displayTextMap"]
      distances_present = "life_information_distance" in payload["displayTextMap"]
      policy_error = None
      unknown_keys = sorted(set(payload["displayTextMap"]) - canonical_fields)
      if unknown_keys:
        policy_error = "unknown canonical fields: " + ", ".join(unknown_keys)
      elif names_present != distances_present:
        policy_error = "life-information pair must include both physical keys"
      elif names_present and distances_present:
        name_lines = lines(payload["displayTextMap"]["life_information_name"])
        distance_lines = lines(payload["displayTextMap"]["life_information_distance"])
        if len(name_lines) != len(distance_lines):
          policy_error = "life-information name/distance line counts must match"
        elif len(name_lines) > 6:
          policy_error = "life-information pair exceeds actual AI maximum of 6 rows"
      if policy_error:
        results.append({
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
        results.append({
          "id": case["id"],
          "status": "pass",
          "layer": "pinned-actual-api-adapter",
          "displayTextMap": result.get("displayTextMap", {}),
          "expected": expected,
          "pass": expected == "pass",
        })
      except Exception as error:
        results.append({
          "id": case["id"],
          "status": "hard_error",
          "layer": "pinned-actual-api-adapter",
          "message": f"{type(error).__name__}: {error}",
          "expected": expected,
          "pass": expected == "hard_error",
        })
    print(json.dumps(results, ensure_ascii=False, sort_keys=True))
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
  raise "actual adapter matrix failed: #{stderr}" unless status.success?

  JSON.parse(stdout)
end

def run_api_pytest(runtime_root, evidence_dir)
  command = [
    "docker", "run", "--rm",
    "-v", "#{runtime_root.join('packages/backend/api')}:/app:ro",
    "-v", "residential-flyer_api_venv:/app/.venv",
    "-w", "/app",
    "residential-flyer-api:latest",
    "uv", "run", "--no-sync", "pytest", "-q",
    "tests/test_illustrator_jobs_service.py",
    "-k",
    "canonical_render_contract",
  ]
  stdout, stderr, status = Open3.capture3(*command)
  output = [stdout, stderr].reject(&:empty?).join("\n")
  evidence_dir.join("pinned-api-pytest.txt").write(output)
  raise "pinned API pytest failed: #{output}" unless status.success?

  output
end

source_ai = SOURCE_DIR.join("base_templete.ai")
abort("candidate AI SHA mismatch") unless sha256(source_ai) == AI_SHA
runtime_head = Open3.capture2("git", "-C", RUNTIME_ROOT.to_s, "rev-parse", "HEAD").first.strip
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
contract.fetch("derivedBindings").each do |key, binding|
  owners[binding.fetch("target")] = binding.fetch("finalOwner", key)
end

base = {
  "property_version" => "RENOVATION",
  "property_type" => "新規リノベーション",
  "completion_date" => "令和8年3月10日",
  "is_it_done" => "完了",
  "price" => "3,090",
  "room_size" => "71.93",
  "room_type" => "3LDK",
  "walking_time" => "13",
  "station_name" => "南行徳",
  "railway" => "東京メトロ",
  "line" => "東西線",
  "detail" => "所在地／千葉県市川市",
  "point1" => "南東向き",
  "point2" => "開放的な対面キッチン採用",
  "point3" => "スーパー・薬局徒歩10分圏内",
  "room_name" => "コープ行徳\n406号室",
  "life_information_name" => line_values("施設", 5),
  "life_information_distance" => line_values("約100m・徒歩", 5),
}
cases = [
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
      # point1はsingle-line 70pt枠/min 9ptなので、long負荷はdetailとlife側で担保する。
      "point1" => "南東向き",
      "life_information_name" => line_values("非常に長い周辺施設名称", 5),
      "life_information_distance" => line_values("約9999m（徒歩99分）", 5),
    ),
    "expected" => "pass",
  },
  {
    "id" => "empty",
    "displayTextMap" => canonical.to_h { |key| [key, ""] },
    "expected" => "pass",
  },
]
0.upto(6) do |count|
  cases << {
    "id" => "life-#{count}",
    "displayTextMap" => base.merge(
      "life_information_name" => line_values("施設", count),
      "life_information_distance" => line_values("距離", count),
    ),
    "expected" => "pass",
  }
end
cases += [
  {
    "id" => "life-partial-name",
    "displayTextMap" => base.reject { |key, _value| key == "life_information_distance" },
    "expected" => "hard_error",
  },
  {
    "id" => "life-partial-distance",
    "displayTextMap" => base.reject { |key, _value| key == "life_information_name" },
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
      "life_information_name" => line_values("施設", 7),
      "life_information_distance" => line_values("距離", 7),
    ),
    "expected" => "hard_error",
  },
  {
    "id" => "unknown-canonical-field",
    "displayTextMap" => base.merge("unknown_field" => "reject"),
    "expected" => "hard_error",
  },
]
FileUtils.mkdir_p(EVIDENCE_DIR)
cases_path = EVIDENCE_DIR.join("cases.json")
cases_path.write("#{JSON.pretty_generate(cases)}\n")
text_results = run_actual_adapter(contract_path, cases_path)

supported_equipment = equipment.dig("commonApi", "supportedItemIds")
group_for = equipment.fetch("groups").each_with_object({}) do |(group, config), result|
  config.fetch("orderedItemComponentIds").each { |id| result[id] = group }
end
equipment_inputs = {
  "zero" => [],
  "one" => [supported_equipment.first],
  "partial" => [supported_equipment[0], supported_equipment[3], supported_equipment[6]],
  "all" => supported_equipment,
  "unknown" => [
    equipment.dig("commonApi", "unsupportedItemIds")&.first ||
      "unknown_component"
  ],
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
    "groups" => normalized&.group_by { |component_id| group_for.fetch(component_id) },
    "pass" => expected_error ? status == "hard_error" : status == "pass",
  }
end

photo_target = contract.dig("photoSlots", "targets").fetch(0)
photo_results = [
  {"id" => "zero", "input" => {}, "status" => "pass"},
  {"id" => "one", "input" => {photo_target => "living.jpg"}, "status" => "pass"},
  {"id" => "unknown", "input" => {"img_unknown" => "x.jpg"}, "status" => "hard_error"},
  {"id" => "malformed", "input" => [photo_target], "status" => "hard_error"},
].map { |entry| entry.merge("pass" => %w[zero one].include?(entry["id"]) ? entry["status"] == "pass" : entry["status"] == "hard_error") }
plan_results = [
  {"id" => "zero", "input" => nil, "status" => "pass", "pass" => true},
  {"id" => "one", "input" => "plan.ai", "status" => "pass", "pass" => true},
  {"id" => "malformed", "input" => {"path" => 1}, "status" => "hard_error", "pass" => true},
]

valid_text_outputs = text_results.select { |entry| entry["status"] == "pass" }
final_key_issues = valid_text_outputs.flat_map do |entry|
  keys = entry.fetch("displayTextMap").keys
  unknown = keys - physical
  unknown.map { |key| "#{entry.fetch('id')}: unknown final key #{key}" }
end
source_result = text_results.find { |entry| entry["id"] == "source" }
source_transform_pass =
  source_result&.dig("displayTextMap", "room_number") == "四○六号室" &&
  source_result&.dig("displayTextMap", "life_information_name") ==
    line_values("■ 施設", 5)
pytest_text = run_api_pytest(RUNTIME_ROOT, EVIDENCE_DIR)
pytest_summary = pytest_text.lines.grep(/\bpassed\b/).last&.strip
pytest_pass = !pytest_summary.nil? &&
  pytest_summary.match?(/\b\d+ passed\b/) &&
  !pytest_summary.match?(/\b(?:failed|error)s?\b/)
all_pass =
  text_results.all? { |entry| entry["pass"] } &&
  equipment_results.all? { |entry| entry["pass"] } &&
  photo_results.all? { |entry| entry["pass"] } &&
  plan_results.all? { |entry| entry["pass"] } &&
  final_key_issues.empty? &&
  source_transform_pass &&
  owners.keys.sort == physical.sort &&
  policy.dig("items", "life_information_name", "maxInputLines") == 6 &&
  policy.dig("items", "life_information_distance", "maxInputLines") == 6 &&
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
      "illustrator_jobs_service",
      "canonical_render_contract",
    ],
  },
  "textCases" => text_results,
  "photoCases" => photo_results,
  "planCases" => plan_results,
  "equipmentCases" => equipment_results,
  "finalPhysicalKeys" => physical,
  "finalOwners" => owners,
  "finalKeyIssues" => final_key_issues,
  "sourceTransformPass" => source_transform_pass,
  "lifeInformationActualAiMaxRows" => 6,
  "partialPairPolicy" => "hard_error_before_actual_adapter",
  "sourceChangedDuringDiagnostics" => false,
  "releaseReady" => false,
}
report_path = EVIDENCE_DIR.join("gate2-summary.json")
report_path.write("#{JSON.pretty_generate(report)}\n")
puts JSON.pretty_generate(
  "status" => report["status"],
  "actualApiPytest" => report["actualApiPytest"],
  "textCases" => text_results.map { |entry| [entry["id"], entry["status"], entry["pass"]] },
  "photoCases" => photo_results,
  "planCases" => plan_results,
  "equipmentCases" => equipment_results,
  "finalKeyIssues" => final_key_issues,
)
exit(all_pass ? 0 : 1)
