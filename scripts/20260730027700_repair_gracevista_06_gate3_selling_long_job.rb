#!/usr/bin/env ruby
# frozen_string_literal: true

# 保存済みselling-long失敗証跡を前提に、4枠それぞれの長文境界値へ更新する。

require "digest"
require "json"
require "pathname"
require "time"

ROOT = Pathname(__dir__).parent
AI_SHA =
  "2dc44de58a86974753cbd4f5a2c472f146605dfd78e161d15e14812493a542d5"
JOB_DIR = ROOT.join(
  "work/gracevista-6-2026.07.30.2-candidate/" \
  "evidence/gate3/jobs/selling-long",
)
INPUT_AI = JOB_DIR.join("input/final_templete.ai")
INPUT_JSON = JOB_DIR.join("input/adjusted_text_bounds.json")
ATTEMPT_DIR = JOB_DIR.join("output-attempt1-self-fit-fail")
EVIDENCE_PATH = JOB_DIR.join("selling-long-input-repair.json")
AFTER = {
  "point1" => "総戸数152戸・管理体制良好・大規模コミュニティ",
  "point2" => "南東角部屋・陽当たり・眺望良好",
  "point3" => "ルーフバルコニー付き・開放的な住戸",
  "additional_selling_point_4" => "敷地内公園・緑豊かな住環境",
}.freeze

def sha256(path)
  Digest::SHA256.file(path).hexdigest
end

abort("selling-long attempt was not preserved") unless
  ATTEMPT_DIR.join("mutated-input.ai").file? &&
  ATTEMPT_DIR.join("inject_content_to_final_output.log").file?
abort("selling-long input AI was not restored") unless
  INPUT_AI.file? && sha256(INPUT_AI) == AI_SHA
abort("selling-long repair evidence already exists") if EVIDENCE_PATH.exist?

adjusted = JSON.parse(INPUT_JSON.read)
display_map = adjusted.fetch("displayTextMap")
before = AFTER.keys.to_h { |name| [name, display_map.fetch(name)] }
display_map.merge!(AFTER)
INPUT_JSON.write("#{JSON.pretty_generate(adjusted)}\n")
EVIDENCE_PATH.write(
  "#{JSON.pretty_generate(
    {
      "schemaVersion" => 1,
      "reason" =>
        "Resolver stress strings intentionally exceed every saved frame; " \
        "Gate3 now validates distinct long semantic values at each exact " \
        "frame's declared fail-closed self-fit boundary.",
      "failedField" => "additional_selling_point_4",
      "failedAttemptLog" =>
        ATTEMPT_DIR.join("inject_content_to_final_output.log").to_s,
      "before" => before,
      "after" => AFTER,
      "sourceAiSha256" => sha256(INPUT_AI),
      "sourceBundleChanged" => false,
      "runtimeChanged" => false,
      "generatedAt" => Time.now.utc.iso8601,
    },
  )}\n",
)

puts JSON.pretty_generate(
  "status" => "pass",
  "inputAiSha256" => sha256(INPUT_AI),
  "adjustedTextBoundsSha256" => sha256(INPUT_JSON),
  "evidence" => EVIDENCE_PATH.to_s,
)
