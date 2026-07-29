#!/usr/bin/env ruby
# frozen_string_literal: true

# shared runtime回帰用の一時job copyを、既存資産を変更せず作成する。

require "digest"
require "fileutils"
require "json"
require "pathname"

ROOT = Pathname(__dir__).parent
RUNTIME_JSX = Pathname(
  "/Users/takekimukaida/.codex/worktrees/" \
    "gracevista-runtime-capabilities-20260729/residential-flyer/" \
    "packages/backend/illustrator/dist/inject_content_to_final_output.jsx",
)
RUNTIME_JSX_SHA =
  "74174826c27d27dd02a9df7637752da37b9e4c224cf24f1fd6f60f292eb271ac"
EVIDENCE_DIR = ROOT.join(
  "work/gracevista-3-2026.07.29.12-candidate/evidence/runtime-regression",
)
JOB_SET = ENV.fetch("RUNTIME_REGRESSION_JOB_SET", "jobs")
abort("invalid job set") unless /\Ajobs(?:-[a-z0-9-]+)?\z/.match?(JOB_SET)
JOBS_DIR = EVIDENCE_DIR.join(JOB_SET)

GRACEVISTA_02_JOB = Pathname(
  "/Users/takekimukaida/.codex/worktrees/e9f7/templete_generator/" \
    "work/gracevista-2-2026.07.29.7-candidate/evidence/gate2/" \
    "local-jobs/long",
)
GRACEVISTA_02_SOURCE = Pathname(
  "/Users/takekimukaida/.codex/worktrees/e9f7/templete_generator/" \
    "templates/gracevista-2/2026.07.29.7/base_templete.ai",
)
NORMAL_03_BUNDLE = Pathname(
  "/Users/takekimukaida/Documents/Internship/AITech/auto-flyer/" \
    "residential-flyer/storage/blob-assets/templates/" \
    "normal-03-v1-2026.07.28.2",
)
NORMAL_03_CONFIG = Pathname(
  "/Users/takekimukaida/Documents/Internship/AITech/auto-flyer/" \
    "residential-flyer/output/pdf/template-identity-release/" \
    "normal-03-v1-2026.07.19.6/" \
    "strict-regression-20260722-current/job-package/" \
    "inject_content_to_final_output.config.json",
)
NORMAL_03_PAYLOAD_JOB = Pathname(
  "/Users/takekimukaida/Documents/Internship/AITech/auto-flyer/" \
    "residential-flyer/output/pdf/normal-03-v282-vm-gate/" \
    "candidates/normal-03-run-1/job.json",
)
DEMO_BUNDLE = Pathname(
  "/Users/takekimukaida/Documents/Internship/AITech/auto-flyer/" \
    "residential-flyer/storage/blob-assets/templates/" \
    "demo-standard/2026.07.20.6",
)
DEMO_JOB = Pathname(
  "/Users/takekimukaida/Documents/Internship/AITech/auto-flyer/" \
    "residential-flyer/output/pdf/" \
    "normal03-v1-2026.07.19.6-release-blockers-20260720/" \
    "demo-standard-full-source-head-baseline-same-input-v6-final/" \
    "job-packages/runtime/normal/before",
)

def sha256(path)
  Digest::SHA256.file(path).hexdigest
end

def write_json(path, payload)
  FileUtils.mkdir_p(path.dirname)
  path.write("#{JSON.pretty_generate(payload)}\n")
end

abort("refusing to overwrite regression jobs: #{JOBS_DIR}") if JOBS_DIR.exist?
abort("runtime JSX SHA mismatch") unless sha256(RUNTIME_JSX) == RUNTIME_JSX_SHA

gracevista = JOBS_DIR.join("gracevista-02-v297-long")
FileUtils.mkdir_p(gracevista)
FileUtils.cp_r(GRACEVISTA_02_JOB.join("input"), gracevista.join("input"))
FileUtils.cp(
  GRACEVISTA_02_JOB.join("inject_content_to_final_output.config.json"),
  gracevista,
)
FileUtils.cp(
  GRACEVISTA_02_SOURCE,
  gracevista.join("input/final_templete.ai"),
)

normal = JOBS_DIR.join("normal-03-strict")
FileUtils.mkdir_p(normal.join("input"))
FileUtils.cp(
  NORMAL_03_BUNDLE.join("base_templete.ai"),
  normal.join("input/final_templete.ai"),
)
normal_adjusted = JSON.parse(
  NORMAL_03_BUNDLE.join("adjusted_text_bounds.json").read,
)
normal_payload = JSON.parse(NORMAL_03_PAYLOAD_JOB.read)
  .dig("job", "request_payload")
abort("normal-03 prior VM payload missing") unless normal_payload
%w[
  displayTextMap
  displayRunsMap
  layoutDirectives
  runtimeCapabilities
  propertyVersionOutlineContract
  equipmentSelection
  equipmentIconMeta
].each do |key|
  normal_adjusted[key] = normal_payload.fetch(key)
end
normal_adjusted["outputPurpose"] =
  "gracevista-03-shared-runtime-regression-normal-03-strict"
write_json(normal.join("input/adjusted_text_bounds.json"), normal_adjusted)
FileUtils.cp(NORMAL_03_CONFIG, normal)

demo = JOBS_DIR.join("demo-standard-pre-profile")
FileUtils.mkdir_p(demo.join("input"))
FileUtils.cp(
  DEMO_BUNDLE.join("base_templete.ai"),
  demo.join("input/final_templete.ai"),
)
FileUtils.cp(
  DEMO_BUNDLE.join("adjusted_text_bounds.json"),
  demo.join("input/adjusted_text_bounds.json"),
)
FileUtils.cp(
  DEMO_BUNDLE.join("image_replace.config.json"),
  demo.join("input/image_replace.config.json"),
)
FileUtils.cp_r(DEMO_JOB.join("input/img"), demo.join("input/img"))
FileUtils.cp(
  DEMO_JOB.join("inject_content_to_final_output.config.json"),
  demo,
)

%w[
  gracevista-02-v297-long
  normal-03-strict
  demo-standard-pre-profile
].each do |case_id|
  case_dir = JOBS_DIR.join(case_id)
  FileUtils.cp(RUNTIME_JSX, case_dir.join("inject_content_to_final_output.jsx"))
  FileUtils.mkdir_p(case_dir.join("output"))
end

puts "prepared runtime regression jobs: #{JOBS_DIR}"
