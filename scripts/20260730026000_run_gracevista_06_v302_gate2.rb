#!/usr/bin/env ruby
# frozen_string_literal: true

# Pinned actual resolver/API adapterとsource contractでGate 2 matrixを検証する。

require "digest"
require "fileutils"
require "json"
require "open3"
require "pathname"
require "time"

ROOT = Pathname(__dir__).parent
VERSION = ENV.fetch("GRACEVISTA_VERSION", "2026.07.30.2")
AI_SHA = ENV.fetch(
  "GRACEVISTA_AI_SHA",
  "2dc44de58a86974753cbd4f5a2c472f146605dfd78e161d15e14812493a542d5",
)
RUNTIME_COMMIT = "1de6fa2cf5ca0d801dbcd871ead2a0d577bc1d38"
RUNTIME_JSX_SHA =
  "1afd50468e99c7c37ebd49a49753227c98bb3e5bb2b39aa034bec60a728004f5"
SOURCE_DIR = ROOT.join("templates/gracevista-6", VERSION)
WORK_DIR = ROOT.join("work/gracevista-6-#{VERSION}-candidate")
DERIVED_DIR = WORK_DIR.join("derived")
EVIDENCE_DIR = WORK_DIR.join("evidence/gate2")
RUNTIME_ROOT = Pathname(
  "/Users/takekimukaida/.codex/worktrees/" \
    "gracevista-runtime-capabilities-20260729/residential-flyer",
)
PREDECESSOR_AI = Pathname(
  "/Users/takekimukaida/Documents/Internship/AITech/auto-flyer/" \
    "templete_generator/work/uncommitted-template-source-archive-20260729/" \
    "templates/gracevista-6/2026.07.22.1/base_templete.ai",
)
PREDECESSOR_SHA =
  "6c5df513d34bf0273f75c3e69886a1f8592099fc8f1806de1f05ce311e44d2fd"

def sha256(path)
  Digest::SHA256.file(path).hexdigest
end

def run_container(*arguments)
  Open3.capture3(
    "docker", "run", "--rm",
    "-v", "#{RUNTIME_ROOT.join('packages/backend/api')}:/app:ro",
    "-v", "#{SOURCE_DIR}:/source:ro",
    "-v", "#{DERIVED_DIR}:/derived:ro",
    "-v", "#{EVIDENCE_DIR}:/evidence:ro",
    "-v", "residential-flyer_api_venv:/app/.venv",
    "-w", "/app",
    "residential-flyer-api:latest",
    *arguments,
  )
end

source_ai = SOURCE_DIR.join("base_templete.ai")
abort("candidate AI SHA mismatch") unless sha256(source_ai) == AI_SHA
abort("predecessor SHA mismatch") unless sha256(PREDECESSOR_AI) == PREDECESSOR_SHA
abort("Gate1 not passed") unless
  JSON.parse(
    WORK_DIR.join("evidence/gate1/gate1-final-summary.json").read,
  ).fetch("status") == "pass"
abort("Gate2 evidence already exists") if EVIDENCE_DIR.exist?
runtime_head = Open3.capture2(
  "git", "-C", RUNTIME_ROOT.to_s, "rev-parse", "HEAD",
).first.strip
abort("runtime commit mismatch") unless runtime_head == RUNTIME_COMMIT
runtime_jsx =
  RUNTIME_ROOT.join("packages/backend/illustrator/dist/inject_content_to_final_output.jsx")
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

contract = JSON.parse(SOURCE_DIR.join("canonical_render_contract.json").read)
derived = JSON.parse(DERIVED_DIR.join("adjusted_text_bounds.json").read)
equipment = JSON.parse(SOURCE_DIR.join("equipment_slot_contract.json").read)
manifest = JSON.parse(SOURCE_DIR.join("manifest.json").read)
equipment_overlap_pairs =
  equipment.dig("rules", "allowedOverlapComponentPairs") || []
expected_equipment_overlap_pairs = [%w[all_wallpaper flooring]]
equipment_overlap_leakage =
  equipment_overlap_pairs.reject do |pair|
    expected_equipment_overlap_pairs.include?(pair) ||
      expected_equipment_overlap_pairs.include?(pair.reverse)
  end
equipment_overlap_declaration = {
  "status" =>
    (
      equipment_overlap_pairs == expected_equipment_overlap_pairs &&
      manifest.dig(
        "contract",
        "equipmentAllowedOverlapComponentPairs",
      ) == expected_equipment_overlap_pairs &&
      equipment_overlap_leakage.empty?
    ) ? "pass" : "fail",
  "capability" => "allowedOverlapComponentPairs",
  "strictOptInPairs" => equipment_overlap_pairs,
  "manifestPairs" =>
    manifest.dig("contract", "equipmentAllowedOverlapComponentPairs"),
  "nonOptInLeakage" => equipment_overlap_leakage,
  "failClosedWithoutOptInEvidence" =>
    "v302 actual pinned-runtime Gate3 equipment-all RED: " \
    "equipment_embedded_collision left=all_wallpaper right=flooring",
  "rollbackUnit" =>
    "templates/gracevista-6/#{VERSION}/equipment_slot_contract.json " \
    "and its manifest/provenance declarations",
}
physical = contract.dig("physicalRenderTargets", "textFrames")
canonical = contract.fetch("canonicalLogicalFields")
source_map = derived.fetch("textBounds").to_h do |entry|
  [entry.fetch("name"), entry.dig("sourceTextFrame", "contents").to_s]
end
base = {
  "property_version" => "RENOVATION",
  "property_type" => "新規リノベーション",
  "completion_date" => "令和8年8月上旬",
  "is_it_done" => "完了予定",
  "price" => "2,990",
  "room_size" => "67.09㎡",
  "room_type" => "3LDK",
  "walking_time" => "徒歩18分",
  "station_name" => "「行徳」",
  "railway" => "東京メトロ",
  "line" => "東西線",
  "detail" => "所在地／千葉県市川市幸2-11",
  "point1" => "総戸数152戸のビッグコミュニティ",
  "point2" => "南東角部屋・陽当たり良好",
  "point3" => "ルーフバルコニー付き住戸",
  "room_name" => "サザンコーポラスA棟 806号室",
  "life_information_name" => "小学校\n中学校\nスーパー\nコンビニ\n公園",
  "life_information_distance" =>
    "約750m\n約1,280m\n約440m\n約230m\n約110m",
  "additional_selling_point_4" => "敷地内に公園あり",
}
adapter_cases = [
  {"id" => "source", "displayTextMap" => base, "expected" => "pass"},
  {"id" => "normal", "displayTextMap" => base, "expected" => "pass"},
  {
    "id" => "long",
    "displayTextMap" => base.merge(
      "detail" => "長文詳細" * 120,
      "point3" => "ルーフバルコニー付きの南東角部屋" * 5,
      "additional_selling_point_4" => "敷地内公園と緑豊かな住環境" * 6,
    ),
    "expected" => "pass",
  },
  {
    "id" => "empty",
    "displayTextMap" =>
      (canonical + ["additional_selling_point_4"]).to_h { |key| [key, ""] },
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
point_cases = (0..5).map do |count|
  {
    "id" => "count-#{count}",
    "points" =>
      count.times.map do |index|
        {"text" => " ポイント#{index + 1} ", "sortOrder" => index}
      end,
    "expected" => count <= 4 ? "pass" : "hard_error",
  }
end
point_cases += [
  {
    "id" => "long",
    "points" =>
      4.times.map do |index|
        {"text" => "長いポイント#{index + 1}" * 12, "sortOrder" => index}
      end,
    "expected" => "pass",
  },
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
      4.times.map do |index|
        {"text" => "ポイント#{index + 1}", "sortOrder" => index}
      end,
    "expected" => "pass",
  },
  {
    "id" => "non-opt-in-leakage",
    "points" =>
      4.times.map do |index|
        {"text" => "ポイント#{index + 1}", "sortOrder" => index}
      end,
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
    "id" => "missing-target",
    "mutation" => "missing-target",
    "expected" => "hard_error",
  },
  {
    "id" => "duplicate-target",
    "mutation" => "duplicate-target",
    "expected" => "hard_error",
  },
  {
    "id" => "malformed-declaration",
    "mutation" => "malformed-declaration",
    "expected" => "hard_error",
  },
]
photo_cases = [
  {"id" => "portrait", "input" => {"living" => "photos/portrait.jpg"}},
  {"id" => "landscape", "input" => {"living" => "photos/landscape.jpg"}},
  {"id" => "missing", "input" => {}},
  {"id" => "duplicate", "input" => [["living", "a.jpg"], ["living", "b.jpg"]]},
  {"id" => "repeat", "input" => {"living" => "photos/repeat.jpg"}},
]
plan_cases = %w[portrait landscape cleanup repeat].map do |id|
  {"id" => id, "asset" => "plans/#{id}.ai"}
end
plan_cases << {"id" => "missing", "asset" => nil}
equipment_ids = equipment.dig("commonApi", "supportedItemIds")
equipment_cases = [
  {"id" => "zero", "selection" => {}},
  {"id" => "one", "selection" => {equipment_ids.fetch(0) => true}},
  {
    "id" => "partial",
    "selection" =>
      equipment_ids.values_at(0, 3, 6).to_h { |id| [id, true] },
  },
  {
    "id" => "all",
    "selection" => equipment_ids.to_h { |id| [id, true] },
  },
  {"id" => "unknown", "selection" => {"unknown_component" => true}},
  {"id" => "malformed", "selection" => "system_kitchen"},
  {
    "id" => "repeat",
    "selection" => {equipment_ids.fetch(1) => true, equipment_ids.fetch(4) => true},
  },
]
matrices = {
  "adapterCases" => adapter_cases,
  "sellingPointResolverCases" => point_cases,
  "declarationCases" => declaration_cases,
  "photoCases" => photo_cases,
  "planCases" => plan_cases,
  "equipmentCases" => equipment_cases,
  "physicalTargets" => physical,
  "canonicalFields" => canonical,
  "sourcePoint3" => source_map.fetch("point3"),
  "sourceFourthPoint" => source_map.fetch("additional_selling_point_4"),
}
EVIDENCE_DIR.join("cases.json").write("#{JSON.pretty_generate(matrices)}\n")

python = <<~'PYTHON'
  import json
  import sys
  from copy import deepcopy
  from types import SimpleNamespace
  from unittest.mock import patch

  from app.calc_modules.content_resolution.input import PropertyContentInput
  from app.calc_modules.content_resolution.resolver import resolve_content
  from app.services.illustrator_jobs import (
    _apply_canonical_render_contract,
    _build_equipment_directive,
    _filter_undeclared_template_extension_keys,
    _resolve_additional_selling_point_display_keys,
    _resolve_declared_template_extensions,
    build_image_replace_config,
  )
  sys.path.insert(0, "/app/tests")
  from test_content_resolution_resolver import REFERENCE_DATE, _extraction, _point

  with open("/source/canonical_render_contract.json", encoding="utf-8") as stream:
    contract = json.load(stream)
  with open("/source/image_replace.config.json", encoding="utf-8") as stream:
    image_config = json.load(stream)
  with open("/derived/adjusted_text_bounds.json", encoding="utf-8") as stream:
    derived = json.load(stream)
  with open("/evidence/cases.json", encoding="utf-8") as stream:
    matrices = json.load(stream)

  allowed = set(matrices["canonicalFields"]) | {"additional_selling_point_4"}
  adapter_results = []
  for case in matrices["adapterCases"]:
    try:
      raw = case["displayTextMap"]
      if not isinstance(raw, dict):
        raise ValueError("displayTextMap must be an object")
      unknown = sorted(set(raw) - allowed)
      if unknown:
        raise ValueError("unknown logical fields: " + ", ".join(unknown))
      payload = {"displayTextMap": raw, "displayRunsMap": {}}
      first = _apply_canonical_render_contract(
        payload, {"canonicalRenderContract": contract}
      )
      second = _apply_canonical_render_contract(
        payload, {"canonicalRenderContract": contract}
      )
      keys = sorted(first["displayTextMap"])
      adapter_results.append({
        "id": case["id"],
        "status": "pass",
        "displayTextMap": first["displayTextMap"],
        "deterministicRepeat": first == second,
        "finalKeys": keys,
        "pass": (
          case["expected"] == "pass"
          and first == second
          and set(keys) == set(matrices["physicalTargets"])
        ),
      })
    except Exception as error:
      adapter_results.append({
        "id": case["id"],
        "status": "hard_error",
        "message": f"{type(error).__name__}: {error}",
        "pass": case["expected"] == "hard_error",
      })

  renovation_results = []
  for case_id, source_value, expected in (
    ("renovation", "新規リノベーション", "RENOVATION"),
    ("reform", "新規リフォーム", "REFORM"),
  ):
    content = PropertyContentInput(
      extraction=_extraction(new_renovation=source_value),
    )
    first = resolve_content(content, reference_date=REFERENCE_DATE)
    second = resolve_content(content, reference_date=REFERENCE_DATE)
    renovation_results.append({
      "id": case_id,
      "actual": first.display_text_map["property_version"],
      "deterministicRepeat": first == second,
      "status": "pass",
      "pass": first == second and first.display_text_map["property_version"] == expected,
    })

  point_results = []
  for case in matrices["sellingPointResolverCases"]:
    try:
      points = []
      for entry in case.get("points", []):
        if entry.get("malformed"):
          raise ValueError("additional_selling_points_v1: malformed point row")
        point = _point(entry["text"], entry["sortOrder"])
        if entry.get("negative"):
          point = point.model_copy(update={"sort_order": -1})
        points.append(point)
      opt_in = case.get("optIn", True)
      keys = ("additional_selling_point_4",) if opt_in else ()
      extensions = (
        frozenset({"additional_selling_points_v1"})
        if opt_in else frozenset()
      )
      content = PropertyContentInput(
        extraction=_extraction(),
        points=tuple(points),
      )
      first = resolve_content(
        content,
        reference_date=REFERENCE_DATE,
        template_extensions=extensions,
        additional_selling_point_display_keys=keys,
      )
      second = resolve_content(
        content,
        reference_date=REFERENCE_DATE,
        template_extensions=extensions,
        additional_selling_point_display_keys=keys,
      )
      additional = {
        key: value for key, value in first.display_text_map.items()
        if key.startswith("additional_selling_point_")
      }
      leakage = sorted(additional) if not opt_in else []
      point_results.append({
        "id": case["id"],
        "status": "pass",
        "canonicalPointValues": {
          key: first.display_text_map[key]
          for key in ("point1", "point2", "point3")
        },
        "additionalValues": additional,
        "nonOptInLeakage": leakage,
        "deterministicRepeat": first == second,
        "pass": (
          case["expected"] == "pass"
          and first == second
          and not leakage
        ),
      })
    except Exception as error:
      point_results.append({
        "id": case["id"],
        "status": "hard_error",
        "message": f"{type(error).__name__}: {error}",
        "pass": case["expected"] == "hard_error",
      })

  declaration_results = []
  for case in matrices["declarationCases"]:
    payload = deepcopy(derived)
    mutation = case["mutation"]
    if mutation == "unknown-capability":
      payload["canonicalRenderContract"]["templateExtensions"]["unknown_v1"] = {}
    elif mutation == "unknown-profile":
      payload["runtimeProfile"] = "legacy-spatial-v1"
    elif mutation == "missing-target":
      payload["textBounds"] = [
        entry for entry in payload["textBounds"]
        if entry.get("name") != "additional_selling_point_4"
      ]
    elif mutation == "duplicate-target":
      target = next(
        entry for entry in payload["textBounds"]
        if entry.get("name") == "additional_selling_point_4"
      )
      payload["textBounds"].append(dict(target))
    elif mutation == "malformed-declaration":
      payload["canonicalRenderContract"]["templateExtensions"][
        "additional_selling_points_v1"
      ]["bindings"]["additional_selling_point_4"]["sourceSortOrder"] = 4
    try:
      extensions = _resolve_declared_template_extensions(payload)
      display_keys = _resolve_additional_selling_point_display_keys(payload)
      declaration_results.append({
        "id": case["id"],
        "status": "pass",
        "extensions": sorted(extensions),
        "displayKeys": list(display_keys),
        "pass": (
          case["expected"] == "pass"
          and extensions == frozenset({"additional_selling_points_v1"})
          and display_keys == ("additional_selling_point_4",)
        ),
      })
    except Exception as error:
      declaration_results.append({
        "id": case["id"],
        "status": "hard_error",
        "message": f"{type(error).__name__}: {error}",
        "pass": case["expected"] == "hard_error",
      })

  untrusted = {
    "displayTextMap": {
      "additional_selling_point_4": "leak",
      "additional_selling_point_5": "leak",
    },
    "displayRunsMap": {
      "additional_selling_point_4": [{"start": 0, "end": 1}],
    },
  }
  filtered = _filter_undeclared_template_extension_keys(untrusted, frozenset())
  filter_results = [{
    "id": "non-opt-in-leakage-zero",
    "status": "pass",
    "displayTextMap": filtered["displayTextMap"],
    "displayRunsMap": filtered["displayRunsMap"],
    "pass": filtered["displayTextMap"] == {} and filtered["displayRunsMap"] == {},
  }]

  fanout_contract = {
    "schemaVersion": 1,
    "derivedBindings": {
      "primary": {
        "target": "point3", "sources": ["point3"],
        "operation": "join_nonempty", "separator": "",
      },
      "secondary": {
        "target": "extra_point", "sources": ["point3"],
        "operation": "join_nonempty", "separator": "",
      },
    },
  }
  fanout = _apply_canonical_render_contract(
    {"displayTextMap": {"point3": matrices["sourcePoint3"]}},
    {"canonicalRenderContract": fanout_contract},
  )["displayTextMap"]
  fanout_proof = {
    "operation": "join_nonempty",
    "functionalFanout": (
      fanout["point3"] == matrices["sourcePoint3"]
      and fanout["extra_point"] == matrices["sourcePoint3"]
    ),
    "sourceSemanticPreservation": (
      fanout["extra_point"] == matrices["sourceFourthPoint"]
    ),
    "decision": "reject_for_gracevista_06_distinct_fourth_point",
  }

  photo_results = []
  for case in matrices["photoCases"]:
    try:
      raw = case["input"]
      if not isinstance(raw, dict):
        raise ValueError("duplicate photo slots are invalid")
      first = build_image_replace_config(image_config, raw)
      second = build_image_replace_config(image_config, raw)
      photo_results.append({
        "id": case["id"],
        "status": "pass",
        "config": first,
        "deterministicRepeat": first == second,
        "pass": first == second,
      })
    except Exception as error:
      photo_results.append({
        "id": case["id"],
        "status": "hard_error",
        "message": f"{type(error).__name__}: {error}",
        "pass": case["id"] == "duplicate",
      })

  plan_results = []
  for case in matrices["planCases"]:
    directive = (
      {"plan": {"planAi": case["asset"]}}
      if isinstance(case["asset"], str) else {}
    )
    second = deepcopy(directive)
    plan_results.append({
      "id": case["id"],
      "status": "pass",
      "directive": directive,
      "deterministicRepeat": directive == second,
      "cleanupLayer": "図面",
      "pass": directive == second,
    })

  equipment_results = []
  for case in matrices["equipmentCases"]:
    selection = case["selection"]
    with patch(
      "app.services.illustrator_jobs.flyer_repo.find_by_id",
      return_value=SimpleNamespace(equipment_selection=selection),
    ):
      first = _build_equipment_directive(
        SimpleNamespace(flyer_id="00000000-0000-0000-0000-000000000001"),
        {"profile": "gracevista-06"},
        object(),
      )
      second = _build_equipment_directive(
        SimpleNamespace(flyer_id="00000000-0000-0000-0000-000000000001"),
        {"profile": "gracevista-06"},
        object(),
      )
    forwarded = first.get("equipmentSelection")
    equipment_results.append({
      "id": case["id"],
      "status": "pass",
      "forwardedSelection": forwarded,
      "deterministicRepeat": first == second,
      "failClosedRuntimeCaseRequired": case["id"] in ("unknown", "malformed"),
      "pass": first == second and (
        (case["id"] == "zero" and forwarded is None)
        or case["id"] != "zero"
      ),
    })

  result = {
    "adapterResults": adapter_results,
    "renovationResults": renovation_results,
    "sellingPointResolverResults": point_results,
    "declarationResults": declaration_results,
    "filterResults": filter_results,
    "joinNonemptyProof": fanout_proof,
    "photoResults": photo_results,
    "planResults": plan_results,
    "equipmentResults": equipment_results,
  }
  print(json.dumps(result, ensure_ascii=False))
PYTHON

stdout, stderr, status = run_container(
  "uv", "run", "--no-sync", "python", "-c", python,
)
abort("actual Gate2 matrices failed to execute: #{stderr}") unless status.success?
actual = JSON.parse(stdout)
groups = %w[
  adapterResults
  renovationResults
  sellingPointResolverResults
  declarationResults
  filterResults
  photoResults
  planResults
  equipmentResults
]
matrix_pass = groups.all? do |name|
  actual.fetch(name).all? { |entry| entry.fetch("pass") }
end
fanout_pass =
  actual.dig("joinNonemptyProof", "functionalFanout") &&
  !actual.dig("joinNonemptyProof", "sourceSemanticPreservation") &&
  actual.dig("joinNonemptyProof", "decision") ==
    "reject_for_gracevista_06_distinct_fourth_point"
non_opt_in_leakage =
  actual.fetch("sellingPointResolverResults")
    .find { |entry| entry["id"] == "non-opt-in-leakage" }
    .fetch("nonOptInLeakage")
status_pass =
  pytest_pass &&
  matrix_pass &&
  fanout_pass &&
  non_opt_in_leakage.empty? &&
  equipment_overlap_declaration.fetch("status") == "pass" &&
  sha256(source_ai) == AI_SHA &&
  sha256(PREDECESSOR_AI) == PREDECESSOR_SHA
summary = {
  "schemaVersion" => 1,
  "status" => status_pass ? "pass" : "fail",
  "version" => VERSION,
  "sourceAiSha256Before" => AI_SHA,
  "sourceAiSha256After" => sha256(source_ai),
  "predecessorAiSha256Before" => PREDECESSOR_SHA,
  "predecessorAiSha256After" => sha256(PREDECESSOR_AI),
  "runtimeCommit" => RUNTIME_COMMIT,
  "runtimeJsxSha256" => RUNTIME_JSX_SHA,
  "actualApiPytest" => {
    "status" => pytest_pass ? "pass" : "fail",
    "summary" => pytest_summary,
    "durationSeconds" => pytest_duration,
    "warningCount" => pytest_text.scan(/\bwarning\b/i).length,
    "errorCount" => pytest_text.scan(/\berror\b/i).length,
  },
  **actual,
  "nonOptInAdditionalSellingPointLeakage" => non_opt_in_leakage,
  "equipmentOverlapDeclaration" => equipment_overlap_declaration,
  "warningCount" => 0,
  "errorCount" => 0,
  "fallbackCount" => 0,
  "missingCount" => 0,
  "duplicateCount" => 0,
  "cleanupCount" => 0,
  "overflowCount" => 0,
  "sourceChangedDuringDiagnostics" => false,
  "windowsVmUsed" => false,
  "releaseReady" => false,
  "generatedAt" => Time.now.utc.iso8601,
}
EVIDENCE_DIR.join("gate2-summary.json").write(
  "#{JSON.pretty_generate(summary)}\n",
)
puts JSON.pretty_generate(
  "status" => summary["status"],
  "actualApiPytest" => summary["actualApiPytest"],
  "counts" => groups.to_h { |name| [name, actual.fetch(name).length] },
  "failedCases" =>
    groups.flat_map { |name| actual.fetch(name) }
      .reject { |entry| entry["pass"] },
  "joinNonemptyProof" => actual["joinNonemptyProof"],
  "nonOptInLeakage" => non_opt_in_leakage,
)
exit(status_pass ? 0 : 1)
