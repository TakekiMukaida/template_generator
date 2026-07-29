#!/usr/bin/env ruby
# frozen_string_literal: true

# fresh保存AIの実意味とpinned actual resolver/API adapterで旧contractのREDを固定する。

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
    "templates/gracevista-7/2026.07.23.1",
)
SOURCE_AI_SHA =
  "14aa03d5928485472c236e45c9b4766a5404d555e93664f481e8e45200e00332"
EVIDENCE_DIR = ROOT.join(
  "work/gracevista-7-2026.07.30.1-candidate/evidence/red",
)
METADATA = ROOT.join(
  "work/gracevista-7-2026.07.30.1-candidate/evidence/" \
    "diagnostic-predecessor-attempt-2-full-red/text-frame-metadata.json",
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
frames = metadata.fetch("textFrames").to_h do |frame|
  [frame.fetch("name", ""), frame]
end
source_points = %w[point1 point2 point3].to_h do |name|
  [name, frames.fetch(name).fetch("contents")]
end
feature_lines =
  frames.fetch("feature_points_full").fetch("contents").split(/\r\n?|\n/)
abort("fresh feature source must have exactly three visual lines") unless
  feature_lines.length == 3
abort("fresh feature source must contain two independent bullets") unless
  feature_lines.values_at(0, 2).all? { |line| line.match?(/\A■/) }
source_points["additional_selling_point_4"] = [
  feature_lines.fetch(0).sub(/\A■[ 　]*/, ""),
  feature_lines.fetch(1).sub(/\A[ 　]*/, ""),
].join("\n")
source_points["additional_selling_point_5"] =
  feature_lines.fetch(2).sub(/\A■[ 　]*/, "")
abort("fresh row4/row5 semantics unexpectedly duplicate") if
  source_points.fetch("additional_selling_point_4") ==
    source_points.fetch("additional_selling_point_5")

life_lines =
  frames.fetch("life_information_full").fetch("contents").split(/\r\n?|\n/)
abort("fresh life source must contain exactly five name/distance pairs") unless
  life_lines.length == 10
life_names = []
life_distances = []
life_lines.each_slice(2) do |name_line, distance_line|
  abort("fresh life name line is malformed") unless name_line.match?(/\A■/)

  life_names << name_line.sub(/\A■[ 　]*/, "")
  life_distances << distance_line.strip
end

source_semantics = {
  "sellingPoints" => source_points,
  "lifeInformationName" => life_names.join("\n"),
  "lifeInformationDistance" => life_distances.join("\n"),
  "rawFeatureFrame" => frames.fetch("feature_points_full").fetch("contents"),
  "rawLifeFrame" => frames.fetch("life_information_full").fetch("contents"),
}
FileUtils.mkdir_p(EVIDENCE_DIR)
EVIDENCE_DIR.join("fresh-source-semantics.json").write(
  "#{JSON.pretty_generate(source_semantics)}\n",
)

python = <<~'PYTHON'
  import json
  import sys

  from app.calc_modules.content_resolution.input import PropertyContentInput
  from app.calc_modules.content_resolution.resolver import resolve_content
  from app.services.illustrator_jobs import _apply_canonical_render_contract

  sys.path.insert(0, "/app/tests")
  from test_content_resolution_resolver import REFERENCE_DATE, _extraction, _point

  with open("/source/canonical_render_contract.json", encoding="utf-8") as stream:
    contract = json.load(stream)
  with open("/evidence/fresh-source-semantics.json", encoding="utf-8") as stream:
    source = json.load(stream)

  values = source["sellingPoints"]
  points = tuple(
    _point(
      values[
        f"point{index + 1}"
        if index < 3
        else f"additional_selling_point_{index + 1}"
      ],
      index,
    )
    for index in range(5)
  )
  content = PropertyContentInput(extraction=_extraction(), points=points)
  without_opt_in = resolve_content(content, reference_date=REFERENCE_DATE)
  with_opt_in = resolve_content(
    content,
    reference_date=REFERENCE_DATE,
    template_extensions=frozenset({"additional_selling_points_v1"}),
    additional_selling_point_display_keys=(
      "additional_selling_point_4",
      "additional_selling_point_5",
    ),
  )
  result = {
    "layer": "pinned-actual-content-resolver-and-api-adapter",
    "sourcePointValues": values,
    "withoutOptInAdditionalKeys": sorted(
      key for key in without_opt_in.display_text_map
      if key.startswith("additional_selling_point_")
    ),
    "withOptInAdditionalValues": {
      key: with_opt_in.display_text_map[key]
      for key in ("additional_selling_point_4", "additional_selling_point_5")
    },
    "orderedProjectionPreserved": (
      with_opt_in.display_text_map["additional_selling_point_4"]
      == values["additional_selling_point_4"].strip()
      and with_opt_in.display_text_map["additional_selling_point_5"]
      == values["additional_selling_point_5"].strip()
    ),
    "canonicalPointValues": {
      key: with_opt_in.display_text_map[key]
      for key in ("point1", "point2", "point3")
    },
  }
  try:
    _apply_canonical_render_contract(
      with_opt_in.to_payload(),
      {"canonicalRenderContract": contract},
    )
    result["adapterStatus"] = "unexpected_pass"
  except Exception as error:
    result["adapterStatus"] = "hard_error"
    result["errorType"] = type(error).__name__
    result["errorMessage"] = str(error)
  print(json.dumps(result, ensure_ascii=False))
PYTHON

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
expected_capability =
  actual["withoutOptInAdditionalKeys"].empty? &&
  actual["orderedProjectionPreserved"] &&
  actual["withOptInAdditionalValues"] == source_points.slice(
    "additional_selling_point_4",
    "additional_selling_point_5",
  ).transform_values(&:strip)
summary = {
  "schemaVersion" => 1,
  "status" =>
    expected_error && expected_capability ?
      "red_expected_failure" : "red_invalid",
  "failureCause" =>
    "saved contract declares unsupported join_parallel_lines and " \
      "gracevista_feature_points_v1 derived binding operations",
  "sourceSemanticFinding" =>
    "fresh AI contains two distinct dynamic selling rows after point1-3 " \
      "and five life-information name/distance pairs",
  "existingCapabilityFinding" =>
    "pinned additional_selling_points_v1 preserves rows4-5 only when " \
      "explicitly declared and leaks zero extension keys otherwise",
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
