#!/usr/bin/env ruby
# frozen_string_literal: true

# Frozen v292のtemporary copyで、row4二行化とnew_replace slot分離を同時実機検証する。

require "digest"
require "fileutils"
require "json"
require "open3"
require "pathname"
require_relative "../lib/residential_flyer_local"

ROOT = Pathname(__dir__).parent
SOURCE_AI = ROOT.join("templates/gracevista-5/2026.07.29.2/base_templete.ai")
SOURCE_SHA = "1693c3de53e075c90208c9f9da7ac62de53eccd01e625276d6d38b2980e39a30"
ATTEMPT_JOB = ROOT.join(
  "work/gracevista-5-2026.07.29.2-candidate/evidence/" \
    "gate3-attempt-2-product-long-overflow/jobs/long",
)
PROBE_DIR = ROOT.join("work/gracevista-5-v293-combined-repair-probe")
AUTHORING_JSX =
  ROOT.join("scripts/20260729235000_repair_gracevista_04_v297_slots.jsx")
RUNTIME_JSX = Pathname(
  "/Users/takekimukaida/.codex/worktrees/" \
    "gracevista-runtime-capabilities-20260729/residential-flyer/" \
    "packages/backend/illustrator/dist/inject_content_to_final_output.jsx",
)

def sha256(path)
  Digest::SHA256.file(path).hexdigest
end

def illustrator_snapshot
  script =
    '(function(){var v=["count="+app.documents.length];' \
    'for(var i=0;i<app.documents.length;i++){var d=app.documents[i],p="";' \
    'try{p=d.fullName.fsName;}catch(e){}v.push(p+"|saved="+d.saved);}' \
    'return v.join(String.fromCharCode(10));})()'
  escaped = script.gsub("\\", "\\\\\\\\").gsub('"', '\\"')
  stdout, stderr, status = Open3.capture3(
    "osascript", "-e",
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
  apple_script = <<~APPLESCRIPT
    with timeout of 900 seconds
      tell application id "com.adobe.illustrator" to do javascript \
        (POSIX file "#{jsx}") with arguments {"#{config}"}
    end timeout
  APPLESCRIPT
  Open3.capture3("osascript", "-e", apple_script)
end

def write_json(path, value)
  FileUtils.mkdir_p(path.dirname)
  path.write("#{JSON.pretty_generate(value)}\n")
end

abort("source SHA mismatch") unless sha256(SOURCE_AI) == SOURCE_SHA
abort("probe already exists") if PROBE_DIR.exist?
before = illustrator_snapshot
abort("Illustrator has open documents: #{before}") unless before.fetch("count").zero?

authoring_dir = PROBE_DIR.join("authoring")
repaired_ai = authoring_dir.join("slot-repaired.ai")
authoring_config = authoring_dir.join("config.json")
write_json(
  authoring_config,
  {
    "inputAi" => SOURCE_AI.to_s,
    "outputAi" => repaired_ai.to_s,
    "reportJson" => authoring_dir.join("report.json").to_s,
    "moves" => [
      {
        "name" => "new_replace.layout.2.item.01",
        "expectedCenterX" => 691.906,
        "targetCenterX" => 689.906,
      },
      {
        "name" => "new_replace.layout.2.item.02",
        "expectedCenterX" => 724.258,
        "targetCenterX" => 726.258,
      },
    ],
  },
)
authoring_stdout, authoring_stderr, authoring_status =
  run_jsx(AUTHORING_JSX, authoring_config)
abort("slot repair failed: #{authoring_stderr}") unless authoring_status.success?
abort("slot-repaired AI missing") unless repaired_ai.file?
abort("source changed after slot repair") unless sha256(SOURCE_AI) == SOURCE_SHA
abort("document leak after slot repair") unless
  illustrator_snapshot.fetch("count").zero?

job_dir = PROBE_DIR.join("job")
input_dir = job_dir.join("input")
output_dir = job_dir.join("output")
FileUtils.mkdir_p(input_dir)
FileUtils.mkdir_p(output_dir)
FileUtils.cp(repaired_ai, input_dir.join("final_templete.ai"), preserve: true)
FileUtils.cp(RUNTIME_JSX, job_dir.join("inject_content_to_final_output.jsx"))
adjusted = JSON.parse(ATTEMPT_JOB.join("input/adjusted_text_bounds.json").read)
target = adjusted.fetch("textBounds").find do |entry|
  entry.fetch("name") == "additional_selling_point_4"
end
abort("row4 target missing") unless target
target.fetch("layoutPolicy")["maxLines"] = 2
target.fetch("layoutPolicy")["allowWrap"] = true
write_json(input_dir.join("adjusted_text_bounds.json"), adjusted)
runtime_config =
  JSON.parse(ATTEMPT_JOB.join("inject_content_to_final_output.config.json").read)
write_json(job_dir.join("inject_content_to_final_output.config.json"), runtime_config)
runtime_stdout, runtime_stderr, runtime_status = run_jsx(
  job_dir.join("inject_content_to_final_output.jsx"),
  job_dir.join("inject_content_to_final_output.config.json"),
)
after = illustrator_snapshot
abort("Illustrator document leak: #{after}") unless after.fetch("count").zero?
abort("source changed after runtime probe") unless sha256(SOURCE_AI) == SOURCE_SHA

log_path = output_dir.join("inject_content_to_final_output.log")
log_text = log_path.file? ? log_path.read : ""
summary = {
  "status" => runtime_status.success? ? "pass" : "fail",
  "authoringStdout" => authoring_stdout,
  "authoringStderr" => authoring_stderr,
  "runtimeStdout" => runtime_stdout,
  "runtimeStderr" => runtime_stderr,
  "runtimeExitStatus" => runtime_status.exitstatus,
  "sourceAiSha256Before" => SOURCE_SHA,
  "sourceAiSha256After" => sha256(SOURCE_AI),
  "repairedAiSha256" => sha256(repaired_ai),
  "row4Pass" =>
    log_text.include?("[OK] injected additional_selling_point_4") &&
    log_text.include?("lines=2"),
  "equipmentPass" =>
    log_text.include?("[EQUIP] done engine=embedded imported=13") &&
    !log_text.include?("equipment_embedded_collision"),
  "illustratorBefore" => before,
  "illustratorAfter" => after,
  "releaseReady" => false,
}
write_json(PROBE_DIR.join("summary.json"), summary)
puts JSON.pretty_generate(summary)
exit(runtime_status.success? ? 0 : 1)
