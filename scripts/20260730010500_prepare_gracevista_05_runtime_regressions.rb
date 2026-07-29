#!/usr/bin/env ruby
# frozen_string_literal: true

# gracevista-05向けのshared runtime変更後回帰jobを、既存資産を変更せず作る。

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
  "1afd50468e99c7c37ebd49a49753227c98bb3e5bb2b39aa034bec60a728004f5"
JOBS_DIR = ROOT.join(
  "work/gracevista-5-2026.07.29.2-candidate/evidence/runtime-regression/jobs",
)

GRACEVISTA_02_JOB = Pathname(
  "/Users/takekimukaida/.codex/worktrees/e9f7/templete_generator/" \
    "work/gracevista-2-2026.07.29.7-candidate/evidence/gate2/local-jobs/long",
)
GRACEVISTA_02_SOURCE = Pathname(
  "/Users/takekimukaida/.codex/worktrees/e9f7/templete_generator/" \
    "templates/gracevista-2/2026.07.29.7/base_templete.ai",
)
GRACEVISTA_03_JOB = Pathname(
  "/Users/takekimukaida/.codex/worktrees/059e/templete_generator/" \
    "work/gracevista-3-2026.07.29.13-candidate/evidence/gate3/" \
    "jobs/normal-renovation",
)
GRACEVISTA_03_SOURCE = Pathname(
  "/Users/takekimukaida/.codex/worktrees/059e/templete_generator/" \
    "templates/gracevista-3/2026.07.29.13/base_templete.ai",
)
GRACEVISTA_04_JOB = Pathname(
  "/Users/takekimukaida/.codex/worktrees/4d6c/templete_generator/" \
    "work/gracevista-4-2026.07.29.8-candidate/evidence/gate3/" \
    "jobs/normal-renovation",
)
GRACEVISTA_04_SOURCE = Pathname(
  "/Users/takekimukaida/.codex/worktrees/4d6c/templete_generator/" \
    "templates/gracevista-4/2026.07.29.8/base_templete.ai",
)
NORMAL_03_BUNDLE = Pathname(
  "/Users/takekimukaida/Documents/Internship/AITech/auto-flyer/" \
    "residential-flyer/storage/blob-assets/templates/normal-03-v1-2026.07.28.2",
)
NORMAL_03_CONFIG = Pathname(
  "/Users/takekimukaida/Documents/Internship/AITech/auto-flyer/" \
    "residential-flyer/output/pdf/template-identity-release/" \
    "normal-03-v1-2026.07.19.6/strict-regression-20260722-current/" \
    "job-package/inject_content_to_final_output.config.json",
)
NORMAL_03_PAYLOAD_JOB = Pathname(
  "/Users/takekimukaida/Documents/Internship/AITech/auto-flyer/" \
    "residential-flyer/output/pdf/normal-03-v282-vm-gate/" \
    "candidates/normal-03-run-1/job.json",
)
DEMO_BUNDLE = Pathname(
  "/Users/takekimukaida/Documents/Internship/AITech/auto-flyer/" \
    "residential-flyer/storage/blob-assets/templates/demo-standard/2026.07.20.6",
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

def prepare_gracevista(case_id, prior_job, source)
  target = JOBS_DIR.join(case_id)
  FileUtils.mkdir_p(target)
  FileUtils.cp_r(prior_job.join("input"), target.join("input"))
  FileUtils.cp(
    prior_job.join("inject_content_to_final_output.config.json"),
    target,
  )
  FileUtils.cp(source, target.join("input/final_templete.ai"))
end

abort("refusing to overwrite regression jobs: #{JOBS_DIR}") if JOBS_DIR.exist?
abort("runtime JSX SHA mismatch") unless sha256(RUNTIME_JSX) == RUNTIME_JSX_SHA

prepare_gracevista(
  "gracevista-02-v297-long",
  GRACEVISTA_02_JOB,
  GRACEVISTA_02_SOURCE,
)
prepare_gracevista(
  "gracevista-03-v2913-normal",
  GRACEVISTA_03_JOB,
  GRACEVISTA_03_SOURCE,
)
prepare_gracevista(
  "gracevista-04-v298-normal",
  GRACEVISTA_04_JOB,
  GRACEVISTA_04_SOURCE,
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
  "gracevista-05-shared-runtime-regression-normal-03-strict"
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
FileUtils.cp(DEMO_JOB.join("inject_content_to_final_output.config.json"), demo)

%w[
  gracevista-02-v297-long
  gracevista-03-v2913-normal
  gracevista-04-v298-normal
  normal-03-strict
  demo-standard-pre-profile
].each do |case_id|
  case_dir = JOBS_DIR.join(case_id)
  FileUtils.cp(RUNTIME_JSX, case_dir.join("inject_content_to_final_output.jsx"))
  FileUtils.mkdir_p(case_dir.join("output"))
end

puts "prepared gracevista-05 runtime regression jobs: #{JOBS_DIR}"
