#!/usr/bin/env ruby
# frozen_string_literal: true

# 保存AIの実意味とpinned actual resolver/API adapterで旧contractのREDを固定する。

require "digest"
require "fileutils"
require "json"
require "open3"
require "pathname"

ROOT = Pathname(__dir__).parent
RUNTIME_ROOT = Pathname(
  "/Users/takekimukaida/.codex/worktrees/" \
    "gracevista-runtime-capabilities-20260729/residential-flyer",
)
RUNTIME_COMMIT = "1de6fa2cf5ca0d801dbcd871ead2a0d577bc1d38"
RUNTIME_JSX_SHA =
  "1afd50468e99c7c37ebd49a49753227c98bb3e5bb2b39aa034bec60a728004f5"
SOURCE_DIR = Pathname(
  "/Users/takekimukaida/Documents/Internship/AITech/auto-flyer/" \
    "templete_generator/work/uncommitted-template-source-archive-20260729/" \
    "templates/gracevista-6/2026.07.22.1",
)
SOURCE_AI_SHA =
  "6c5df513d34bf0273f75c3e69886a1f8592099fc8f1806de1f05ce311e44d2fd"
EVIDENCE_DIR = ROOT.join(
  "work/gracevista-6-2026.07.30.1-candidate/evidence/red",
)
METADATA = ROOT.join(
  "work/gracevista-6-2026.07.30.1-candidate/evidence/" \
    "diagnostic-predecessor/text-frame-metadata.json",
)

def sha256(path)
  Digest::SHA256.file(path).hexdigest
end

abort("RED evidence already exists") if EVIDENCE_DIR.exist?
abort("runtime pin mismatch") unless
  Open3.capture2("git", "-C", RUNTIME_ROOT.to_s, "rev-parse", "HEAD").first.strip ==
    RUNTIME_COMMIT
runtime_jsx =
  RUNTIME_ROOT.join("packages/backend/illustrator/dist/inject_content_to_final_output.jsx")
abort("runtime JSX pin mismatch") unless sha256(runtime_jsx) == RUNTIME_JSX_SHA
abort("source AI pin mismatch") unless
  sha256(SOURCE_DIR.join("base_templete.ai")) == SOURCE_AI_SHA

metadata = JSON.parse(METADATA.read)
source_points = metadata.fetch("textFrames").filter_map do |frame|
  next unless %w[point1 point2 point3 extra_point].include?(frame["name"])

  [frame.fetch("name"), frame.fetch("contents")]
end.to_h
abort("source selling point frames missing") unless source_points.length == 4
abort("source point3/extra_point unexpectedly equal") if
  source_points.fetch("point3") == source_points.fetch("extra_point")

FileUtils.mkdir_p(EVIDENCE_DIR)
python = <<~'PYTHON'
  import json
  from app.calc_modules.content_resolution.input import PropertyContentInput
  from app.calc_modules.content_resolution.resolver import resolve_content
  from app.services.illustrator_jobs import _apply_canonical_render_contract

  import sys
  sys.path.insert(0, "/app/tests")
  from test_content_resolution_resolver import REFERENCE_DATE, _extraction, _point

  with open("/source/canonical_render_contract.json", encoding="utf-8") as stream:
    contract = json.load(stream)
  with open("/evidence/source-points.json", encoding="utf-8") as stream:
    source_points = json.load(stream)

  content = PropertyContentInput(
    extraction=_extraction(),
    points=(
      _point(source_points["point1"], 0),
      _point(source_points["point2"], 1),
      _point(source_points["point3"], 2),
      _point(source_points["extra_point"], 3),
    ),
  )
  resolved = resolve_content(content, reference_date=REFERENCE_DATE)
  result = {
    "layer": "pinned-actual-content-resolver-and-api-adapter",
    "resolverPointValues": {
      key: resolved.display_text_map[key]
      for key in ("point1", "point2", "point3")
    },
    "sourcePointValues": source_points,
    "resolverExposesIndependentFourthPointWithoutOptIn": (
      "additional_selling_point_4" in resolved.display_text_map
    ),
  }
  try:
    _apply_canonical_render_contract(
      resolved.to_payload(),
      {"canonicalRenderContract": contract},
    )
    result["adapterStatus"] = "unexpected_pass"
  except Exception as error:
    result["adapterStatus"] = "hard_error"
    result["errorType"] = type(error).__name__
    result["errorMessage"] = str(error)
  print(json.dumps(result, ensure_ascii=False))
PYTHON
EVIDENCE_DIR.join("source-points.json").write(
  "#{JSON.pretty_generate(source_points)}\n",
)
stdout, stderr, status = Open3.capture3(
  "docker", "run", "--rm",
  "-v", "#{RUNTIME_ROOT.join('packages/backend/api')}:/app:ro",
  "-v", "#{SOURCE_DIR}:/source:ro",
  "-v", "#{EVIDENCE_DIR}:/evidence:ro",
  "-v", "residential-flyer_api_venv:/app/.venv",
  "-w", "/app",
  "residential-flyer-api:latest",
  "uv", "run", "--no-sync", "python", "-c", python,
)
abort("RED container failed: #{stderr}") unless status.success?
actual = JSON.parse(stdout)
expected_error =
  actual["adapterStatus"] == "hard_error" &&
  actual["errorMessage"] ==
    "canonicalRenderContract.derivedBindings entry is invalid"
summary = {
  "schemaVersion" => 1,
  "status" => expected_error ? "red_expected_failure" : "red_invalid",
  "failureCause" =>
    "saved contract declares unsupported gracevista_point3_secondary_v1",
  "sourceSemanticFinding" =>
    "extra_point is a distinct fourth selling point, not a point3 duplicate",
  "sourceAiSha256Before" => SOURCE_AI_SHA,
  "sourceAiSha256After" => sha256(SOURCE_DIR.join("base_templete.ai")),
  "runtimeCommit" => RUNTIME_COMMIT,
  "runtimeJsxSha256" => RUNTIME_JSX_SHA,
  "actualProductionResult" => actual,
  "sourceChangedDuringDiagnostics" => false,
  "releaseReady" => false,
}
EVIDENCE_DIR.join("red-summary.json").write(
  "#{JSON.pretty_generate(summary)}\n",
)
puts JSON.pretty_generate(summary)
exit 1
