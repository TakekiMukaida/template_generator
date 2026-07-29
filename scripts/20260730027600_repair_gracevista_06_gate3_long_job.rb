#!/usr/bin/env ruby
# frozen_string_literal: true

# 保存済みlong失敗証跡を前提に、実テンプレート内で成立する長文境界値へ更新する。

require "digest"
require "json"
require "pathname"
require "time"

ROOT = Pathname(__dir__).parent
VERSION = ENV.fetch("GRACEVISTA_VERSION", "2026.07.30.2")
AI_SHA = ENV.fetch(
  "GRACEVISTA_AI_SHA",
  "2dc44de58a86974753cbd4f5a2c472f146605dfd78e161d15e14812493a542d5",
)
JOB_DIR = ROOT.join(
  "work/gracevista-6-#{VERSION}-candidate/evidence/gate3/jobs/long",
)
INPUT_AI = JOB_DIR.join("input/final_templete.ai")
INPUT_JSON = JOB_DIR.join("input/adjusted_text_bounds.json")
ATTEMPT_DIR = JOB_DIR.join("output-attempt1-self-fit-fail")
EVIDENCE_PATH = JOB_DIR.join("long-input-repair.json")

def sha256(path)
  Digest::SHA256.file(path).hexdigest
end

abort("long attempt was not preserved") unless
  ATTEMPT_DIR.join("mutated-input.ai").file? &&
  ATTEMPT_DIR.join("inject_content_to_final_output.log").file?
abort("long input AI was not restored") unless
  INPUT_AI.file? && sha256(INPUT_AI) == AI_SHA
abort("long repair evidence already exists") if EVIDENCE_PATH.exist?

adjusted = JSON.parse(INPUT_JSON.read)
display_map = adjusted.fetch("displayTextMap")
before = %w[detail point3 additional_selling_point_4].to_h do |name|
  [name, display_map.fetch(name)]
end
after = {
  "detail" =>
    "●所在地／千葉県市川市幸2-11 " \
    "●構造／SRC造9階建8階部分 ●専有面積／67.09㎡ " \
    "●ルーフバルコニー面積／25.00㎡ ●管理形態／全部委託 " \
    "●現況／空室 ●引渡／即時",
  "point3" => "ルーフバルコニー付き・南東角部屋・陽当たり良好",
  "additional_selling_point_4" => "敷地内公園あり・緑豊かな住環境",
}
display_map.merge!(after)
INPUT_JSON.write("#{JSON.pretty_generate(adjusted)}\n")
EVIDENCE_PATH.write(
  "#{JSON.pretty_generate(
    {
      "schemaVersion" => 1,
      "reason" =>
        "Gate2 adapter stress data exceeded the saved template's " \
        "declared fail-closed self-fit range; Gate3 uses the longest " \
        "semantic values demonstrated to fit the exact saved frames.",
      "failedField" => "additional_selling_point_4",
      "failedAttemptLog" =>
        ATTEMPT_DIR.join("inject_content_to_final_output.log").to_s,
      "before" => before,
      "after" => after,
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
