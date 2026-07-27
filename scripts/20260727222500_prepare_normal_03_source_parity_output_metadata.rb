#!/usr/bin/env ruby
# frozen_string_literal: true

# normal-03 2026.07.27.1の実物件出力2件を非保存で構造監査する準備。

require "json"

ROOT = File.expand_path("..", __dir__)
VERSION = ENV.fetch("NORMAL03_VERSION", "2026.07.27.1")
WORK = File.join(ROOT, "work", "normal-03-#{VERSION}-candidate")
EVIDENCE = File.join(WORK, "evidence", "source-parity-recovery")
CANDIDATE_AI = File.join(
  ROOT,
  "templates",
  "normal-03",
  VERSION,
  "base_templete.ai",
)
CASES = {
  "eclair-output" => File.join(
    WORK,
    "local-layout-jobs",
    "eclair-komatsushima-301",
    "output",
    "final_output.ai",
  ),
  "chisan-output" => File.join(
    WORK,
    "local-layout-jobs",
    "chisan-ichijoji-307",
    "output",
    "final_output.ai",
  ),
}.freeze

def write_json(path, payload)
  File.write(path, "#{JSON.pretty_generate(payload)}\n")
end

abort("candidate AI is missing") unless File.file?(CANDIDATE_AI)
CASES.each do |label, input_ai|
  abort("output AI is missing: #{input_ai}") unless File.file?(input_ai)

  output_json = File.join(EVIDENCE, "#{label}-metadata.json")
  abort("refusing to overwrite output: #{output_json}") if
    File.exist?(output_json)
  export_config = File.join(EVIDENCE, "#{label}-metadata.config.json")
  write_json(
    export_config,
    {
      "inputAi" => input_ai,
      "outputJson" => output_json,
      "includeContents" => true,
      "includeCharacterSizeList" => true,
      "includeCharacterColorList" => false,
      "closeDocumentAfterExport" => true,
      "quitAppAtEnd" => false,
      "logFile" => File.join(EVIDENCE, "#{label}-metadata.log"),
    },
  )
  write_json(
    File.join(EVIDENCE, "run-#{label}-metadata.config.json"),
    {
      "jsx" => "scripts/export_text_frame_metadata.jsx",
      "reportJson" =>
        "work/normal-03-#{VERSION}-candidate/evidence/" \
        "source-parity-recovery/#{label}-metadata-guarded-run.json",
      "requireInputUnchanged" => true,
      "jobs" => [
        {
          "id" => "normal-03-#{VERSION}-#{label}-metadata",
          "sourceAi" => CANDIDATE_AI,
          "inputAi" => input_ai,
          "outputAi" => output_json,
          "arguments" => [export_config],
        },
      ],
    },
  )
end

puts "normal-03 #{VERSION} output metadata audits prepared"
puts "cases=#{CASES.length}"
