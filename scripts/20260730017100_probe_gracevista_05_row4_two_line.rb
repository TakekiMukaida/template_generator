#!/usr/bin/env ruby
# frozen_string_literal: true

# Frozen v292のtemporary copyで、row4を2行許容した場合の実機self-fitだけを検証する。

require "digest"
require "fileutils"
require "json"
require "open3"
require "pathname"
require_relative "../lib/residential_flyer_local"

ROOT = Pathname(__dir__).parent
AI_SHA = "1693c3de53e075c90208c9f9da7ac62de53eccd01e625276d6d38b2980e39a30"
SOURCE_AI = ROOT.join("templates/gracevista-5/2026.07.29.2/base_templete.ai")
ATTEMPT_JOB = ROOT.join(
  "work/gracevista-5-2026.07.29.2-candidate/evidence/" \
    "gate3-attempt-2-product-long-overflow/jobs/long",
)
PROBE_DIR = ROOT.join("work/gracevista-5-v293-row4-two-line-probe")
RUNTIME_JSX = Pathname(
  "/Users/takekimukaida/.codex/worktrees/" \
    "gracevista-runtime-capabilities-20260729/residential-flyer/" \
    "packages/backend/illustrator/dist/inject_content_to_final_output.jsx",
)

def sha256(path)
  Digest::SHA256.file(path).hexdigest
end

def illustrator_snapshot
  javascript =
    '(function(){var v=["count="+app.documents.length];' \
    'for(var i=0;i<app.documents.length;i++){var d=app.documents[i],p="";' \
    'try{p=d.fullName.fsName;}catch(e){}v.push(p+"|saved="+d.saved);}' \
    'return v.join(String.fromCharCode(10));})()'
  escaped = javascript.gsub("\\", "\\\\\\\\").gsub('"', '\\"')
  stdout, stderr, status = Open3.capture3(
    "osascript",
    "-e",
    "tell application id \"com.adobe.illustrator\" to do javascript \"#{escaped}\"",
  )
  raise "Illustrator snapshot failed: #{stderr}" unless status.success?

  lines = stdout.lines.map(&:strip)
  {
    "count" => Integer(lines.shift.to_s.delete_prefix("count=")),
    "documents" => lines.reject(&:empty?),
  }
end

def run_jsx(jsx_path, config_path)
  jsx = ResidentialFlyerLocal.escape_apple_script_string(jsx_path.expand_path)
  config = ResidentialFlyerLocal.escape_apple_script_string(config_path.expand_path)
  script = <<~APPLESCRIPT
    with timeout of 900 seconds
      tell application id "com.adobe.illustrator" to do javascript \
        (POSIX file "#{jsx}") with arguments {"#{config}"}
    end timeout
  APPLESCRIPT
  stdout, stderr, status = Open3.capture3("osascript", "-e", script)
  [stdout, stderr, status]
end

abort("source AI SHA mismatch") unless sha256(SOURCE_AI) == AI_SHA
abort("probe already exists") if PROBE_DIR.exist?
before = illustrator_snapshot
abort("Illustrator has open documents: #{before}") unless before.fetch("count").zero?

input_dir = PROBE_DIR.join("input")
output_dir = PROBE_DIR.join("output")
FileUtils.mkdir_p(input_dir)
FileUtils.mkdir_p(output_dir)
FileUtils.cp(SOURCE_AI, input_dir.join("final_templete.ai"), preserve: true)
FileUtils.cp(RUNTIME_JSX, PROBE_DIR.join("inject_content_to_final_output.jsx"))

adjusted = JSON.parse(ATTEMPT_JOB.join("input/adjusted_text_bounds.json").read)
target = adjusted.fetch("textBounds").find do |entry|
  entry.fetch("name") == "additional_selling_point_4"
end
abort("row4 target missing") unless target
target.fetch("layoutPolicy")["maxLines"] = 2
target.fetch("layoutPolicy")["allowWrap"] = true
input_dir.join("adjusted_text_bounds.json").write(
  "#{JSON.pretty_generate(adjusted)}\n",
)

config = JSON.parse(
  ATTEMPT_JOB.join("inject_content_to_final_output.config.json").read,
)
PROBE_DIR.join("inject_content_to_final_output.config.json").write(
  "#{JSON.pretty_generate(config)}\n",
)
stdout, stderr, status = run_jsx(
  PROBE_DIR.join("inject_content_to_final_output.jsx"),
  PROBE_DIR.join("inject_content_to_final_output.config.json"),
)
after = illustrator_snapshot
abort("Illustrator document leak: #{after}") unless after.fetch("count").zero?
abort("source AI changed") unless sha256(SOURCE_AI) == AI_SHA

summary = {
  "status" => status.success? ? "pass" : "fail",
  "stdout" => stdout,
  "stderr" => stderr,
  "exitStatus" => status.exitstatus,
  "sourceAiSha256Before" => AI_SHA,
  "sourceAiSha256After" => sha256(SOURCE_AI),
  "illustratorBefore" => before,
  "illustratorAfter" => after,
  "maxLines" => 2,
  "allowWrap" => true,
  "releaseReady" => false,
}
PROBE_DIR.join("summary.json").write("#{JSON.pretty_generate(summary)}\n")
puts JSON.pretty_generate(summary)
exit(status.success? ? 0 : 1)
