#!/usr/bin/env ruby
# frozen_string_literal: true

# 失敗候補2026.07.26.5を上書きせず、レイヤー状態だけを復元するjobを準備する。

require "digest"
require "fileutils"
require "json"

ROOT = File.expand_path("..", __dir__)
PREDECESSOR_VERSION = "2026.07.26.5"
VERSION = "2026.07.26.6"
PREDECESSOR_DIR = File.join(ROOT, "templates", "normal-03", PREDECESSOR_VERSION)
CANDIDATE_DIR = File.join(ROOT, "templates", "normal-03", VERSION)
WORK_DIR = File.join(ROOT, "work", "normal-03-#{VERSION}-candidate")
AUTHORING_DIR = File.join(WORK_DIR, "authoring")
PREDECESSOR_AI = File.join(PREDECESSOR_DIR, "base_templete.ai")
OUTPUT_AI = File.join(AUTHORING_DIR, "base_templete-final.ai")
EXPECTED_PREDECESSOR_SHA256 =
  "3ec37b797d34badb23a2e0bc5bdc84f3afa2520431318561a56def1547620354"

def write_json(path, payload)
  File.write(path, "#{JSON.pretty_generate(payload)}\n")
end

abort("predecessor AI is missing: #{PREDECESSOR_AI}") unless
  File.file?(PREDECESSOR_AI)
abort("unexpected predecessor AI SHA-256") unless
  Digest::SHA256.file(PREDECESSOR_AI).hexdigest == EXPECTED_PREDECESSOR_SHA256
abort("refusing to overwrite candidate: #{CANDIDATE_DIR}") if
  File.exist?(CANDIDATE_DIR)
abort("refusing to overwrite work directory: #{WORK_DIR}") if
  File.exist?(WORK_DIR)

FileUtils.mkdir_p(AUTHORING_DIR)
restore_config = File.join(
  AUTHORING_DIR,
  "restore-layer-state.config.json",
)
restore_report = File.join(
  AUTHORING_DIR,
  "restore-layer-state-report.json",
)
write_json(
  restore_config,
  {
    "inputAi" => PREDECESSOR_AI,
    "outputAi" => OUTPUT_AI,
    "reportJson" => restore_report,
  },
)
write_json(
  File.join(AUTHORING_DIR, "run-restore-layer-state.config.json"),
  {
    "jsx" =>
      "scripts/20260726160500_copy_normal_03_with_restored_layer_state.jsx",
    "reportJson" =>
      "work/normal-03-#{VERSION}-candidate/authoring/" \
      "run-restore-layer-state.report.json",
    "requireInputUnchanged" => true,
    "jobs" => [
      {
        "id" => "normal-03-#{VERSION}-restore-layer-state",
        "sourceAi" => PREDECESSOR_AI,
        "inputAi" => PREDECESSOR_AI,
        "outputAi" => OUTPUT_AI,
        "arguments" => [restore_config],
      },
    ],
  },
)

puts "normal-03 #{VERSION} layer-state successor job prepared"
puts "predecessor SHA-256: #{EXPECTED_PREDECESSOR_SHA256}"
puts "work directory: #{WORK_DIR}"
