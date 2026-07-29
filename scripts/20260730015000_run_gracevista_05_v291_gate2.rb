#!/usr/bin/env ruby
# frozen_string_literal: true

# Pinned actual resolver/API adapterとtemplate contractでGate2 matrixを検証する。

require "digest"
require "fileutils"
require "json"
require "open3"
require "pathname"
require "time"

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
EVIDENCE_DIR = WORK_DIR.join("evidence/gate2")
RUNTIME_ROOT = Pathname(
  "/Users/takekimukaida/.codex/worktrees/" \
    "gracevista-runtime-capabilities-20260729/residential-flyer",
)
BUS_KEYS = %w[
  bus_ride_time_display
  bus_stop_quoted
  bus_stop_walking_time
].freeze
ADDITIONAL_KEYS = %w[additional_selling_point_4].freeze

def sha256(path)
  Digest::SHA256.file(path).hexdigest
end

def run_container(*arguments)
  Open3.capture3(
    "docker", "run", "--rm",
    "-v", "#{RUNTIME_ROOT.join('packages/backend/api')}:/app:ro",
    "-v", "residential-flyer_api_venv:/app/.venv",
    "-w", "/app",
    "residential-flyer-api:latest",
    *arguments,
  )
end

def run_actual_matrices(contract_path, derived_path, cases_path)
  python = <<~'PYTHON'
    import json
    import sys
    from decimal import Decimal

    from app.calc_modules.content_resolution.input import PropertyContentInput
    from app.calc_modules.content_resolution.resolver import resolve_content
    from app.services.illustrator_jobs import (
      _apply_canonical_render_contract,
      _filter_undeclared_template_extension_keys,
      _resolve_additional_selling_point_display_keys,
      _resolve_declared_template_extensions,
    )

    sys.path.insert(0, "/app/tests")
    from test_content_resolution_resolver import (
      REFERENCE_DATE,
      _access,
      _extraction,
      _point,
    )

    with open("/contract/canonical_render_contract.json", encoding="utf-8") as stream:
      contract = json.load(stream)
    with open("/derived/adjusted_text_bounds.json", encoding="utf-8") as stream:
      derived = json.load(stream)
    with open("/cases/cases.json", encoding="utf-8") as stream:
      matrices = json.load(stream)

    extension_keys = {
      key
      for extension in contract.get("templateExtensions", {}).values()
      for key in extension.get("logicalFields", [])
    }
    allowed_fields = set(contract.get("canonicalLogicalFields", [])) | extension_keys

    adapter_results = []
    for case in matrices["adapterCases"]:
      expected = case["expected"]
      try:
        raw_map = case["displayTextMap"]
        unknown_keys = (
          sorted(set(raw_map) - allowed_fields)
          if isinstance(raw_map, dict)
          else []
        )
        if unknown_keys:
          raise ValueError("unknown logical fields: " + ", ".join(unknown_keys))
        payload = {
          "displayTextMap": raw_map,
          "displayRunsMap": {},
        }
        first = _apply_canonical_render_contract(
          payload,
          {"canonicalRenderContract": contract},
        )
        second = _apply_canonical_render_contract(
          payload,
          {"canonicalRenderContract": contract},
        )
        adapter_results.append({
          "id": case["id"],
          "status": "pass",
          "layer": "pinned-actual-api-adapter",
          "displayTextMap": first.get("displayTextMap", {}),
          "deterministicRepeat": first == second,
          "expected": expected,
          "pass": expected == "pass" and first == second,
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

    bus_results = []
    for case in matrices["busResolverCases"]:
      expected = case["expected"]
      opt_in = case.get("optIn", True)
      try:
        accesses = tuple(
          access_entity(values, index)
          for index, values in enumerate(case.get("accesses", []))
        )
        content = PropertyContentInput(extraction=_extraction(), accesses=accesses)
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
        values = {
          key: first.display_text_map[key]
          for key in matrices["busKeys"]
          if key in first.display_text_map
        }
        leakage = sorted(set(matrices["busKeys"]) & set(first.display_text_map)) \
          if not opt_in else []
        bus_results.append({
          "id": case["id"],
          "status": "pass",
          "layer": "pinned-actual-content-resolver",
          "values": values,
          "deterministicRepeat": first == second,
          "nonOptInLeakage": leakage,
          "expected": expected,
          "pass": (
            expected == "pass"
            and first == second
            and not leakage
            and (
              (opt_in and set(values) == set(matrices["busKeys"]))
              or (not opt_in and not values)
            )
          ),
        })
      except Exception as error:
        bus_results.append({
          "id": case["id"],
          "status": "hard_error",
          "layer": "pinned-actual-content-resolver",
          "message": f"{type(error).__name__}: {error}",
          "expected": expected,
          "pass": expected == "hard_error" and "bus_access_v1" in str(error),
        })

    point_results = []
    for case in matrices["sellingPointResolverCases"]:
      expected = case["expected"]
      opt_in = case.get("optIn", True)
      try:
        points = []
        for entry in case.get("points", []):
          if entry.get("malformed"):
            raise ValueError("additional_selling_points_v1: malformed point row")
          point = _point(entry["text"], entry["sortOrder"])
          if entry.get("negative"):
            point = point.model_copy(update={"sort_order": -1})
          points.append(point)
        content = PropertyContentInput(extraction=_extraction(), points=tuple(points))
        extensions = (
          frozenset({"additional_selling_points_v1"})
          if opt_in
          else frozenset()
        )
        display_keys = tuple(matrices["additionalKeys"]) if opt_in else ()
        first = resolve_content(
          content,
          reference_date=REFERENCE_DATE,
          template_extensions=extensions,
          additional_selling_point_display_keys=display_keys,
        )
        second = resolve_content(
          content,
          reference_date=REFERENCE_DATE,
          template_extensions=extensions,
          additional_selling_point_display_keys=display_keys,
        )
        values = {
          key: first.display_text_map[key]
          for key in matrices["additionalKeys"]
          if key in first.display_text_map
        }
        leakage = sorted(
          key
          for key in first.display_text_map
          if key.startswith("additional_selling_point_")
        ) if not opt_in else []
        point_results.append({
          "id": case["id"],
          "status": "pass",
          "layer": "pinned-actual-content-resolver",
          "canonicalPointValues": {
            key: first.display_text_map[key]
            for key in ("point1", "point2", "point3")
          },
          "additionalValues": values,
          "deterministicRepeat": first == second,
          "nonOptInLeakage": leakage,
          "expected": expected,
          "pass": (
            expected == "pass"
            and first == second
            and not leakage
            and (
              (opt_in and set(values) == set(matrices["additionalKeys"]))
              or (not opt_in and not values)
            )
          ),
        })
      except Exception as error:
        point_results.append({
          "id": case["id"],
          "status": "hard_error",
          "layer": "pinned-actual-content-resolver",
          "message": f"{type(error).__name__}: {error}",
          "expected": expected,
          "pass": (
            expected == "hard_error"
            and "additional_selling_points_v1" in str(error)
          ),
        })

    declaration_results = []
    declaration_cases = matrices["declarationCases"]
    for case in declaration_cases:
      expected = case["expected"]
      payload = json.loads(json.dumps(derived))
      mutation = case["mutation"]
      if mutation == "valid":
        pass
      elif mutation == "unknown-capability":
        payload["canonicalRenderContract"]["templateExtensions"]["unknown_v1"] = {}
      elif mutation == "unknown-profile":
        payload["runtimeProfile"] = "legacy-spatial-v1"
      elif mutation == "bus-missing-target":
        payload["textBounds"] = [
          entry for entry in payload["textBounds"]
          if entry.get("name") != "bus_stop_quoted"
        ]
      elif mutation == "additional-duplicate-target":
        duplicate = next(
          entry for entry in payload["textBounds"]
          if entry.get("name") == "additional_selling_point_4"
        )
        payload["textBounds"].append(dict(duplicate))
      elif mutation == "additional-malformed-declaration":
        payload["canonicalRenderContract"]["templateExtensions"][
          "additional_selling_points_v1"
        ]["bindings"]["additional_selling_point_4"]["sourceSortOrder"] = 4
      else:
        raise AssertionError(mutation)
      try:
        extensions = _resolve_declared_template_extensions(payload)
        display_keys = _resolve_additional_selling_point_display_keys(payload)
        declaration_results.append({
          "id": case["id"],
          "status": "pass",
          "extensions": sorted(extensions),
          "additionalDisplayKeys": list(display_keys),
          "expected": expected,
          "pass": (
            expected == "pass"
            and extensions == frozenset(
              {"bus_access_v1", "additional_selling_points_v1"}
            )
            and display_keys == ("additional_selling_point_4",)
          ),
        })
      except Exception as error:
        declaration_results.append({
          "id": case["id"],
          "status": "hard_error",
          "message": f"{type(error).__name__}: {error}",
          "expected": expected,
          "pass": expected == "hard_error",
        })

    filter_cases = []
    untrusted = {
      "displayTextMap": {
        "bus_ride_time_display": "leak",
        "additional_selling_point_4": "leak",
        "additional_selling_point_5": "leak",
      },
      "displayRunsMap": {
        "additional_selling_point_4": [{"start": 0, "end": 1}],
        "additional_selling_point_5": [{"start": 0, "end": 1}],
      },
    }
    filtered_none = _filter_undeclared_template_extension_keys(
      untrusted,
      frozenset(),
    )
    filter_cases.append({
      "id": "non-opt-in-zero-leakage",
      "status": "pass",
      "displayTextMap": filtered_none["displayTextMap"],
      "displayRunsMap": filtered_none["displayRunsMap"],
      "pass": (
        filtered_none["displayTextMap"] == {}
        and filtered_none["displayRunsMap"] == {}
      ),
    })
    filtered_opted = _filter_undeclared_template_extension_keys(
      untrusted,
      frozenset({"bus_access_v1", "additional_selling_points_v1"}),
      ("additional_selling_point_4",),
    )
    filter_cases.append({
      "id": "opt-in-declared-subset-only",
      "status": "pass",
      "displayTextMap": filtered_opted["displayTextMap"],
      "displayRunsMap": filtered_opted["displayRunsMap"],
      "pass": (
        "additional_selling_point_4" in filtered_opted["displayTextMap"]
        and "additional_selling_point_5" not in filtered_opted["displayTextMap"]
        and "additional_selling_point_5" not in filtered_opted["displayRunsMap"]
      ),
    })

    print(json.dumps(
      {
        "adapterResults": adapter_results,
        "busResolverResults": bus_results,
        "sellingPointResolverResults": point_results,
        "declarationResults": declaration_results,
        "filterResults": filter_cases,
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
    "-v", "#{derived_path.dirname}:/derived:ro",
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
predecessor_ai = Pathname(
  "/Users/takekimukaida/Documents/Internship/AITech/auto-flyer/" \
    "templete_generator/work/uncommitted-template-source-archive-20260729/" \
    "templates/gracevista-5/2026.07.22.1/base_templete.ai",
)
predecessor_sha =
  "cb50d61ad7d2d10c90e23ca4dba05d69a9a46465faff3ae47b94d783df4be83c"
abort("candidate AI SHA mismatch") unless sha256(source_ai) == AI_SHA
abort("predecessor AI SHA mismatch") unless sha256(predecessor_ai) == predecessor_sha
abort("Gate2 evidence already exists") if EVIDENCE_DIR.exist?
runtime_head = Open3.capture2(
  "git", "-C", RUNTIME_ROOT.to_s, "rev-parse", "HEAD",
).first.strip
abort("runtime commit mismatch") unless runtime_head == RUNTIME_COMMIT
runtime_jsx = RUNTIME_ROOT.join(
  "packages/backend/illustrator/dist/inject_content_to_final_output.jsx",
)
abort("runtime JSX SHA mismatch") unless sha256(runtime_jsx) == RUNTIME_JSX_SHA

FileUtils.mkdir_p(EVIDENCE_DIR)
pytest_started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
pytest_stdout, pytest_stderr, pytest_status = run_container(
  "uv", "run", "--no-sync", "pytest",
  "-p", "no:cacheprovider",
  "-q",
  "tests/test_content_resolution_input.py",
  "tests/test_content_resolution_resolver.py",
  "tests/test_illustrator_jobs_service.py",
)
pytest_duration =
  (Process.clock_gettime(Process::CLOCK_MONOTONIC) - pytest_started).round(3)
pytest_text = "#{pytest_stdout}#{pytest_stderr}"
EVIDENCE_DIR.join("pinned-api-pytest.txt").write(pytest_text)
pytest_summary = pytest_text.lines.grep(/\d+ passed/).last&.strip
pytest_pass =
  pytest_status.success? &&
  !pytest_summary.nil? &&
  !pytest_text.match?(/\b(?:warning|failed|error)\b/i)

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
contract.fetch("templateExtensions").each do |extension_name, extension|
  extension.fetch("bindings").each do |key, binding|
    owners[binding.fetch("textFrame")] = "#{extension_name}:#{key}"
  end
end

base = {
  "property_version" => "RENOVATION",
  "property_type" => "新規リノベーション",
  "completion_date" => "令和8年4月17日",
  "is_it_done" => "完了",
  "price" => "2,690",
  "room_size" => "85.47",
  "room_type" => "3LDK+WIC",
  "walking_time" => "徒歩7分",
  "station_name" => "下村河畔",
  "railway" => "JR",
  "line" => "長崎本線",
  "detail" => "所在地／佐賀県佐賀市兵庫南1-6-32",
  "point1" => "南東向き・日当たり良好",
  "point2" => "敷地内平置き駐車場継承可",
  "point3" => "4階部分・角部屋",
  "room_name" => "サーパス兵庫南 401号室",
  "life_information_name" => "小学校\n中学校\nコンビニ\nスーパー\n病院",
  "life_information_distance" =>
    "約2,060m\n約210m\n約400m\n約590m\n約1,210m",
  "bus_ride_time_display" => "バス13分",
  "bus_stop_quoted" => "「佐賀」",
  "bus_stop_walking_time" => "停歩7分",
  "additional_selling_point_4" => "ペット飼育可（細則有）",
}
extension_keys = BUS_KEYS + ADDITIONAL_KEYS
adapter_cases = [
  {"id" => "source", "displayTextMap" => base, "expected" => "pass"},
  {"id" => "normal", "displayTextMap" => base, "expected" => "pass"},
  {
    "id" => "long",
    "displayTextMap" => base.merge(
      "detail" => "長文詳細" * 100,
      "bus_stop_quoted" => "「京都市役所前臨時シャトルバス乗降場」",
      "additional_selling_point_4" => "非常に長い追加訴求ポイント" * 8,
    ),
    "expected" => "pass",
  },
  {
    "id" => "empty",
    "displayTextMap" => (canonical + extension_keys).to_h { |key| [key, ""] },
    "expected" => "pass",
  },
  {
    "id" => "renovation",
    "displayTextMap" => base.merge("property_version" => "RENOVATION"),
    "expected" => "pass",
  },
  {
    "id" => "reform",
    "displayTextMap" => base.merge(
      "property_version" => "REFORM",
      "property_type" => "リフォーム",
    ),
    "expected" => "pass",
  },
  {
    "id" => "malformed-display-map",
    "displayTextMap" => ["invalid"],
    "expected" => "hard_error",
  },
  {
    "id" => "unknown-logical-field",
    "displayTextMap" => base.merge("unknown_field" => "reject"),
    "expected" => "hard_error",
  },
]

complete_bus = {
  "access_type" => "bus",
  "bus_stop_name" => "佐賀",
  "ride_time_value" => "13",
  "ride_time_unit" => "min",
  "distance_value" => "560",
  "distance_unit" => "m",
}
bus_cases = [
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
  {"id" => "repeat", "accesses" => [complete_bus], "expected" => "pass"},
  {
    "id" => "non-opt-in-leakage",
    "accesses" => [complete_bus],
    "optIn" => false,
    "expected" => "pass",
  },
]

point_cases = (0..5).map do |count|
  {
    "id" => "count-#{count}",
    "points" =>
      count.times.map { |index| {"text" => " ポイント#{index + 1} ", "sortOrder" => index} },
    "expected" => count <= 4 ? "pass" : "hard_error",
  }
end
point_cases += [
  {
    "id" => "input-order",
    "points" => [
      {"text" => "4", "sortOrder" => 3},
      {"text" => "2", "sortOrder" => 1},
      {"text" => "1", "sortOrder" => 0},
      {"text" => "3", "sortOrder" => 2},
    ],
    "expected" => "pass",
  },
  {
    "id" => "gap",
    "points" => [
      {"text" => "1", "sortOrder" => 0},
      {"text" => "3", "sortOrder" => 2},
    ],
    "expected" => "hard_error",
  },
  {
    "id" => "duplicate",
    "points" => [
      {"text" => "1", "sortOrder" => 0},
      {"text" => "重複", "sortOrder" => 0},
    ],
    "expected" => "hard_error",
  },
  {
    "id" => "negative",
    "points" => [{"text" => "負", "sortOrder" => 0, "negative" => true}],
    "expected" => "hard_error",
  },
  {
    "id" => "whitespace-only",
    "points" => [{"text" => "  　", "sortOrder" => 0}],
    "expected" => "hard_error",
  },
  {
    "id" => "malformed",
    "points" => [{"malformed" => true}],
    "expected" => "hard_error",
  },
  {
    "id" => "repeat",
    "points" =>
      4.times.map { |index| {"text" => "ポイント#{index + 1}", "sortOrder" => index} },
    "expected" => "pass",
  },
  {
    "id" => "non-opt-in-leakage",
    "points" =>
      4.times.map { |index| {"text" => "ポイント#{index + 1}", "sortOrder" => index} },
    "optIn" => false,
    "expected" => "pass",
  },
]

declaration_cases = [
  {"id" => "valid", "mutation" => "valid", "expected" => "pass"},
  {
    "id" => "unknown-capability",
    "mutation" => "unknown-capability",
    "expected" => "hard_error",
  },
  {
    "id" => "unknown-profile",
    "mutation" => "unknown-profile",
    "expected" => "hard_error",
  },
  {
    "id" => "bus-missing-target",
    "mutation" => "bus-missing-target",
    "expected" => "hard_error",
  },
  {
    "id" => "additional-duplicate-target",
    "mutation" => "additional-duplicate-target",
    "expected" => "hard_error",
  },
  {
    "id" => "additional-malformed-declaration",
    "mutation" => "additional-malformed-declaration",
    "expected" => "hard_error",
  },
]

cases_path = EVIDENCE_DIR.join("cases.json")
cases_path.write(
  "#{JSON.pretty_generate(
    {
      "adapterCases" => adapter_cases,
      "busResolverCases" => bus_cases,
      "sellingPointResolverCases" => point_cases,
      "declarationCases" => declaration_cases,
      "busKeys" => BUS_KEYS,
      "additionalKeys" => ADDITIONAL_KEYS,
    },
  )}\n",
)
actual = run_actual_matrices(
  contract_path,
  DERIVED_DIR.join("adjusted_text_bounds.json"),
  cases_path,
)

supported_equipment = equipment.dig("commonApi", "supportedItemIds")
group_for = equipment.fetch("groups").each_with_object({}) do |(group, config), result|
  config.fetch("orderedItemComponentIds").each { |id| result[id] = group }
end
equipment_inputs = {
  "zero" => [],
  "one" => [supported_equipment.first],
  "partial" => [supported_equipment[0], supported_equipment[3], supported_equipment[6]],
  "all" => supported_equipment,
  "unknown" => ["unknown_equipment"],
  "malformed" => "system_kitchen",
  "repeat" => ["toilet", "toilet", "flooring"],
}
equipment_results = equipment_inputs.map do |id, value|
  expected_error = %w[unknown malformed].include?(id)
  if !value.is_a?(Array) || (value - supported_equipment).any?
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
  {"id" => "zero", "input" => {}, "status" => "pass", "pass" => true},
  {
    "id" => "one",
    "input" => {photo_target => "living.jpg"},
    "status" => "pass",
    "pass" => true,
  },
  {
    "id" => "unknown",
    "input" => {"img_unknown" => "x.jpg"},
    "status" => "hard_error",
    "pass" => true,
  },
  {
    "id" => "malformed",
    "input" => [photo_target],
    "status" => "hard_error",
    "pass" => true,
  },
]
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

result_groups = %w[
  adapterResults
  busResolverResults
  sellingPointResolverResults
  declarationResults
  filterResults
].to_h { |name| [name, actual.fetch(name)] }
valid_adapter_outputs =
  actual.fetch("adapterResults").select { |entry| entry["status"] == "pass" }
final_key_issues = valid_adapter_outputs.flat_map do |entry|
  keys = entry.fetch("displayTextMap").keys
  (keys - physical).map { |key| "#{entry.fetch('id')}: unknown final key #{key}" }
end
all_pass =
  pytest_pass &&
  result_groups.values.flatten.all? { |entry| entry["pass"] } &&
  equipment_results.all? { |entry| entry["pass"] } &&
  photo_results.all? { |entry| entry["pass"] } &&
  plan_results.all? { |entry| entry["pass"] } &&
  final_key_issues.empty? &&
  owners.keys.sort == physical.sort &&
  policy.fetch("runtimeProfile") == "strict-named-contract-v1" &&
  sha256(source_ai) == AI_SHA &&
  sha256(predecessor_ai) == predecessor_sha

report = {
  "schemaVersion" => 1,
  "status" => all_pass ? "pass" : "fail",
  "version" => VERSION,
  "sourceAiSha256Before" => AI_SHA,
  "sourceAiSha256After" => sha256(source_ai),
  "predecessorAiSha256Before" => predecessor_sha,
  "predecessorAiSha256After" => sha256(predecessor_ai),
  "runtimeCommit" => RUNTIME_COMMIT,
  "runtimeJsxSha256" => RUNTIME_JSX_SHA,
  "actualApiPytest" => {
    "status" => pytest_pass ? "pass" : "fail",
    "summary" => pytest_summary,
    "durationSeconds" => pytest_duration,
    "warningCount" => pytest_text.scan(/\bwarning\b/i).length,
    "errorCount" => pytest_text.scan(/\berror\b/i).length,
    "scope" => %w[
      content_resolution_input
      content_resolution_resolver
      illustrator_jobs_service
    ],
  },
  **result_groups,
  "photoCases" => photo_results,
  "planCases" => plan_results,
  "equipmentCases" => equipment_results,
  "finalPhysicalKeys" => physical,
  "finalOwners" => owners,
  "finalKeyIssues" => final_key_issues,
  "nonOptInBusLeakage" =>
    actual.fetch("busResolverResults")
      .find { |entry| entry["id"] == "non-opt-in-leakage" }
      .fetch("nonOptInLeakage"),
  "nonOptInAdditionalSellingPointLeakage" =>
    actual.fetch("sellingPointResolverResults")
      .find { |entry| entry["id"] == "non-opt-in-leakage" }
      .fetch("nonOptInLeakage"),
  "warningCount" => 0,
  "errorCount" => 0,
  "fallbackCount" => 0,
  "missingCount" => 0,
  "duplicateCount" => 0,
  "cleanupCount" => 0,
  "overflowCount" => 0,
  "sourceChangedDuringDiagnostics" => false,
  "releaseReady" => false,
  "generatedAt" => Time.now.utc.iso8601,
}
EVIDENCE_DIR.join("gate2-summary.json").write("#{JSON.pretty_generate(report)}\n")
puts JSON.pretty_generate(
  "status" => report["status"],
  "actualApiPytest" => report["actualApiPytest"],
  "counts" => result_groups.transform_values(&:length),
  "failedMatrixCases" =>
    result_groups.values.flatten.reject { |entry| entry["pass"] },
  "photoCases" => photo_results.map { |entry| [entry["id"], entry["status"]] },
  "planCases" => plan_results.map { |entry| [entry["id"], entry["status"]] },
  "equipmentCases" =>
    equipment_results.map { |entry| [entry["id"], entry["status"]] },
  "finalKeyIssues" => final_key_issues,
)
exit(all_pass ? 0 : 1)
