#!/usr/bin/env ruby
# frozen_string_literal: true

# gracevista-01のprofile未明示baselineとstrict candidateを同一入力でローカル実行する。

require "digest"
require "fileutils"
require "json"

ROOT = File.expand_path("..", __dir__)
RESIDENTIAL_ROOT = File.expand_path("../residential-flyer", ROOT)
VERSION = "2026.07.22.3"
CANDIDATE_DIR = File.join(ROOT, "templates", "gracevista-01", VERSION)
CANDIDATE_DERIVED = File.join(
  ROOT,
  "work",
  "gracevista-01-#{VERSION}-candidate",
  "derived",
  "adjusted_text_bounds.json",
)
PREDECESSOR_DIR = File.join(
  RESIDENTIAL_ROOT,
  "storage",
  "blob-assets",
  "templates",
  "gracevista-01",
  "2026.07.22.2",
)
REQUEST_JOB = File.join(
  RESIDENTIAL_ROOT,
  "output",
  "pdf",
  "current-three-template-dev-regression-20260727-r2",
  "baselines",
  "gracevista-01",
  "job.json",
)
RUNTIME_JSX = File.join(
  RESIDENTIAL_ROOT,
  "packages",
  "backend",
  "illustrator",
  "dist",
  "inject_content_to_final_output.jsx",
)
EVIDENCE_DIR = File.join(
  ROOT,
  "work",
  "gracevista-01-#{VERSION}-candidate",
  "evidence",
  "local-strict",
)
EXPECTED_AI_SHA256 =
  "ca86db899cef08040f3b9b47f001434d758e940eee222d497e048ef05a225b6e"
INPUT_SECTIONS = %w[
  displayTextMap
  displayRunsMap
  layoutDirectives
  runtimeCapabilities
  equipmentSelection
  equipmentIconMeta
  injectTextInput
].freeze

def read_json(path)
  JSON.parse(File.read(path))
end

def write_json(path, payload)
  File.write(path, "#{JSON.pretty_generate(payload)}\n")
end

def sha256(path)
  Digest::SHA256.file(path).hexdigest
end

def relative_to_root(path)
  Pathname(path).relative_path_from(Pathname(ROOT)).to_s
end

require "pathname"

[
  File.join(CANDIDATE_DIR, "base_templete.ai"),
  CANDIDATE_DERIVED,
  File.join(PREDECESSOR_DIR, "base_templete.ai"),
  File.join(PREDECESSOR_DIR, "adjusted_text_bounds.json"),
  REQUEST_JOB,
  RUNTIME_JSX,
].each do |path|
  abort("missing required file: #{path}") unless File.file?(path)
end
abort("candidate AI SHA mismatch") unless
  sha256(File.join(CANDIDATE_DIR, "base_templete.ai")) ==
    EXPECTED_AI_SHA256
abort("predecessor AI SHA mismatch") unless
  sha256(File.join(PREDECESSOR_DIR, "base_templete.ai")) ==
    EXPECTED_AI_SHA256
abort("refusing to overwrite local evidence: #{EVIDENCE_DIR}") if
  File.exist?(EVIDENCE_DIR)

request_payload = read_json(REQUEST_JOB).fetch("job").fetch("request_payload")
FileUtils.mkdir_p(EVIDENCE_DIR)
[
  {
    "id" => "baseline",
    "sourceAi" => File.join(PREDECESSOR_DIR, "base_templete.ai"),
    "adjusted" => File.join(PREDECESSOR_DIR, "adjusted_text_bounds.json"),
  },
  {
    "id" => "candidate",
    "sourceAi" => File.join(CANDIDATE_DIR, "base_templete.ai"),
    "adjusted" => CANDIDATE_DERIVED,
  },
].each do |spec|
  case_dir = File.join(EVIDENCE_DIR, spec.fetch("id"))
  input_dir = File.join(case_dir, "input")
  output_dir = File.join(case_dir, "output")
  FileUtils.mkdir_p(input_dir)
  FileUtils.mkdir_p(output_dir)
  FileUtils.cp(
    spec.fetch("sourceAi"),
    File.join(input_dir, "final_templete.ai"),
    preserve: true,
  )
  FileUtils.cp(
    spec.fetch("sourceAi"),
    File.join(input_dir, "base_templete.ai"),
    preserve: true,
  )
  FileUtils.cp(
    RUNTIME_JSX,
    File.join(case_dir, "inject_content_to_final_output.jsx"),
    preserve: true,
  )

  adjusted = read_json(spec.fetch("adjusted"))
  INPUT_SECTIONS.each do |section|
    adjusted[section] = request_payload.fetch(section) if
      request_payload.key?(section)
  end
  if adjusted["equipmentIconMeta"].is_a?(Hash)
    adjusted["equipmentIconMeta"]["layoutProfile"] =
      adjusted.fetch("equipmentIconLayoutProfile")
  end
  adjusted["outputPurpose"] =
    "gracevista-01-#{VERSION}-local-strict-#{spec.fetch('id')}"
  write_json(File.join(input_dir, "adjusted_text_bounds.json"), adjusted)

  runtime_config = File.join(
    case_dir,
    "inject_content_to_final_output.config.json",
  )
  write_json(
    runtime_config,
    {
      "inputAi" => "./input/final_templete.ai",
      "targetTextBoundsJson" => "./input/adjusted_text_bounds.json",
      "adjustedTextBoundsJson" => "./output/adjusted_text_bounds.json",
      "outputAi" => "./output/final_output.ai",
      "outputPdf" => "./output/final_output.pdf",
      "logFile" => "./output/inject_content_to_final_output.log",
      "closeDocumentAfterExport" => true,
      "quitAppAtEnd" => false,
      "selfFitting" => true,
    },
  )
  write_json(
    File.join(case_dir, "run-local-illustrator.config.json"),
    {
      "jsx" => relative_to_root(
        File.join(case_dir, "inject_content_to_final_output.jsx"),
      ),
      "reportJson" => relative_to_root(
        File.join(output_dir, "guarded-run-report.json"),
      ),
      "requireInputUnchanged" => false,
      "jobs" => [
        {
          "id" => "gracevista-01-#{VERSION}-#{spec.fetch('id')}",
          "sourceAi" => relative_to_root(spec.fetch("sourceAi")),
          "inputAi" => relative_to_root(
            File.join(input_dir, "final_templete.ai"),
          ),
          "outputAi" => relative_to_root(
            File.join(output_dir, "final_output.ai"),
          ),
          "arguments" => [relative_to_root(runtime_config)],
        },
      ],
    },
  )
end

write_json(
  File.join(EVIDENCE_DIR, "source-manifest.json"),
  {
    "version" => VERSION,
    "predecessorAiSha256" => EXPECTED_AI_SHA256,
    "candidateAiSha256" => EXPECTED_AI_SHA256,
    "requestJob" => REQUEST_JOB,
    "runtimeJsx" => RUNTIME_JSX,
    "runtimeJsxSha256" => sha256(RUNTIME_JSX),
  },
)
puts "gracevista-01 #{VERSION} local strict jobs prepared"
puts "evidence directory: #{EVIDENCE_DIR}"
