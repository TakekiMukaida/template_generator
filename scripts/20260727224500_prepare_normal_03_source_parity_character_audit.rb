#!/usr/bin/env ruby
# frozen_string_literal: true

# normal-03実物件2件と正本AIの文字run比較を準備する。

require "json"

ROOT = File.expand_path("..", __dir__)
VERSION = ENV.fetch("NORMAL03_VERSION", "2026.07.27.2")
ACTIVE_VERSION = ENV.fetch("NORMAL03_ACTIVE_VERSION", "2026.07.26.6")
WORK = File.join(ROOT, "work", "normal-03-#{VERSION}-candidate")
EVIDENCE = File.join(WORK, "evidence", "source-parity-recovery")
CONFIG = File.join(EVIDENCE, "character-styles.config.json")
OUTPUT = File.join(EVIDENCE, "character-styles.json")
RUN_CONFIG = File.join(EVIDENCE, "run-character-styles.config.json")
CANDIDATE_AI = File.join(
  ROOT,
  "templates",
  "normal-03",
  VERSION,
  "base_templete.ai",
)
ACTIVE_AI = File.join(
  ROOT,
  "templates",
  "normal-03",
  ACTIVE_VERSION,
  "base_templete.ai",
)

def write_json(path, payload)
  File.write(path, "#{JSON.pretty_generate(payload)}\n")
end

abort("candidate AI is missing") unless File.file?(CANDIDATE_AI)
abort("active AI is missing") unless File.file?(ACTIVE_AI)
abort("evidence directory is missing") unless File.directory?(EVIDENCE)
abort("refusing to overwrite config: #{CONFIG}") if File.exist?(CONFIG)
abort("refusing to overwrite output: #{OUTPUT}") if File.exist?(OUTPUT)

write_json(
  CONFIG,
  {
    "documents" => [
      {
        "label" => "source-base",
        "inputAi" => CANDIDATE_AI,
      },
      {
        "label" => "eclair-output",
        "inputAi" => File.join(
          WORK,
          "local-layout-jobs",
          "eclair-komatsushima-301",
          "output",
          "final_output.ai",
        ),
      },
      {
        "label" => "chisan-output",
        "inputAi" => File.join(
          WORK,
          "local-layout-jobs",
          "chisan-ichijoji-307",
          "output",
          "final_output.ai",
        ),
      },
    ],
    "names" => %w[
      completion_date_and_is_it_done
      room_type
      room_size
      price
    ],
    "outputJson" => OUTPUT,
  },
)
write_json(
  RUN_CONFIG,
  {
    "jsx" => "scripts/audit_text_character_styles.jsx",
    "reportJson" =>
      "work/normal-03-#{VERSION}-candidate/evidence/" \
      "source-parity-recovery/character-styles-guarded-run.json",
    "requireInputUnchanged" => true,
    "jobs" => [
      {
        "id" => "normal-03-#{VERSION}-character-styles",
        "sourceAi" => ACTIVE_AI,
        "inputAi" => CANDIDATE_AI,
        "outputAi" => OUTPUT,
        "arguments" => [CONFIG],
      },
    ],
  },
)

puts "normal-03 #{VERSION} character style audit prepared"
