#!/usr/bin/env ruby
# frozen_string_literal: true

# v302 equipment-all collisionが既存declarative opt-inで安全に解消できるか検証する。

require "digest"
require "fileutils"
require "json"
require "open3"
require "pathname"
require "time"
require_relative "../lib/residential_flyer_local"

ROOT = Pathname(__dir__).parent
AI_SHA =
  "2dc44de58a86974753cbd4f5a2c472f146605dfd78e161d15e14812493a542d5"
RUNTIME_JSX_SHA =
  "1afd50468e99c7c37ebd49a49753227c98bb3e5bb2b39aa034bec60a728004f5"
SOURCE_AI = ROOT.join(
  "templates/gracevista-6/2026.07.30.2/base_templete.ai",
)
SOURCE_JOB = ROOT.join(
  "work/gracevista-6-2026.07.30.2-candidate/" \
  "evidence/gate3/jobs/equipment-all",
)
PROBE_DIR = ROOT.join(
  "work/gracevista-6-2026.07.30.2-candidate/" \
  "evidence/gate3/probes/equipment-all-allowed-pair",
)
RUNTIME_JSX = Pathname(
  "/Users/takekimukaida/.codex/worktrees/" \
  "gracevista-runtime-capabilities-20260729/residential-flyer/" \
  "packages/backend/illustrator/dist/inject_content_to_final_output.jsx",
)
ALLOWED_PAIR = %w[all_wallpaper flooring].freeze

def sha256(path)
  Digest::SHA256.file(path).hexdigest
end

def write_json(path, payload)
  FileUtils.mkdir_p(path.dirname)
  path.write("#{JSON.pretty_generate(payload)}\n")
end

def illustrator_pid
  stdout, = Open3.capture2("pgrep", "-x", "Adobe Illustrator")
  stdout.lines.map(&:strip).reject(&:empty?).map(&:to_i).max
end

def wait_for(condition, timeout_seconds)
  deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + timeout_seconds
  loop do
    return true if condition.call
    return false if Process.clock_gettime(Process::CLOCK_MONOTONIC) >= deadline

    sleep 0.25
  end
end

def illustrator_documents
  stdout, stderr, status = Open3.capture3(
    "osascript",
    "-e",
    'tell application id "com.adobe.illustrator" to return count of documents',
  )
  raise "Illustrator docs snapshot failed: #{stderr}" unless status.success?

  Integer(stdout.strip)
end

def quit_illustrator
  pid = illustrator_pid
  return unless pid

  raise "refusing to quit Illustrator with open documents" unless
    illustrator_documents.zero?
  _stdout, _stderr, status = Open3.capture3(
    "osascript",
    "-e",
    'tell application id "com.adobe.illustrator" to quit',
  )
  Process.kill("TERM", pid) unless status.success?
  raise "Illustrator did not quit" unless wait_for(-> { illustrator_pid.nil? }, 30)
end

def launch_fresh_illustrator
  quit_illustrator
  _stdout, stderr, status = Open3.capture3(
    "open",
    "/Applications/Adobe Illustrator 2026/Adobe Illustrator.app",
  )
  raise "Illustrator launch failed: #{stderr}" unless status.success?
  raise "Illustrator did not launch" unless
    wait_for(-> { !illustrator_pid.nil? }, 30)
  raise "Illustrator did not reach docs0" unless
    wait_for(
      lambda {
        begin
          illustrator_documents.zero?
        rescue StandardError
          false
        end
      },
      60,
    )
end

def run_jsx(jsx_path, config_path)
  escaped_jsx =
    ResidentialFlyerLocal.escape_apple_script_string(jsx_path.expand_path)
  escaped_config =
    ResidentialFlyerLocal.escape_apple_script_string(config_path.expand_path)
  apple_script = <<~APPLESCRIPT
    with timeout of 900 seconds
      tell application id "com.adobe.illustrator" to do javascript \
        (POSIX file "#{escaped_jsx}") with arguments {"#{escaped_config}"}
    end timeout
  APPLESCRIPT
  stdout, stderr, status = Open3.capture3("osascript", "-e", apple_script)
  {
    "success" => status.success?,
    "exitStatus" => status.exitstatus,
    "stdout" => stdout,
    "stderr" => stderr,
  }
end

abort("probe already exists") if PROBE_DIR.exist?
abort("candidate AI mismatch") unless sha256(SOURCE_AI) == AI_SHA
abort("runtime JSX mismatch") unless sha256(RUNTIME_JSX) == RUNTIME_JSX_SHA
abort("Illustrator has open documents") if illustrator_pid && !illustrator_documents.zero?

FileUtils.mkdir_p(PROBE_DIR.join("input"))
FileUtils.mkdir_p(PROBE_DIR.join("output"))
FileUtils.mkdir_p(PROBE_DIR.join("visual"))
FileUtils.cp(SOURCE_AI, PROBE_DIR.join("input/final_templete.ai"), preserve: true)
FileUtils.cp(RUNTIME_JSX, PROBE_DIR.join("inject_content_to_final_output.jsx"))
adjusted = JSON.parse(
  SOURCE_JOB.join("input/adjusted_text_bounds.json").read,
)
adjusted.fetch("equipmentIconMeta").fetch("layoutProfile").
  fetch("rules")["allowedOverlapComponentPairs"] = [ALLOWED_PAIR]
adjusted.fetch("equipmentIconLayoutProfile").
  fetch("rules")["allowedOverlapComponentPairs"] = [ALLOWED_PAIR]
adjusted["outputPurpose"] =
  "gracevista-6-2026.07.30.2-equipment-all-allowed-pair-probe"
write_json(PROBE_DIR.join("input/adjusted_text_bounds.json"), adjusted)
config = JSON.parse(
  SOURCE_JOB.join("inject_content_to_final_output.config.json").read,
)
write_json(PROBE_DIR.join("inject_content_to_final_output.config.json"), config)

launch_fresh_illustrator
before_docs = illustrator_documents
run = run_jsx(
  PROBE_DIR.join("inject_content_to_final_output.jsx"),
  PROBE_DIR.join("inject_content_to_final_output.config.json"),
)
after_docs = illustrator_documents
quit_illustrator
output_pdf = PROBE_DIR.join("output/final_output.pdf")
output_png = PROBE_DIR.join("visual/final-output-300dpi.png")
if run["success"] && output_pdf.file?
  _stdout, stderr, status = Open3.capture3(
    "pdftoppm", "-png", "-r", "300", "-singlefile",
    output_pdf.to_s, output_png.to_s.delete_suffix(".png"),
  )
  raise "probe PDF render failed: #{stderr}" unless status.success?
end
log_path = PROBE_DIR.join("output/inject_content_to_final_output.log")
log = log_path.file? ? log_path.read : ""
pass =
  run["success"] &&
  before_docs.zero? &&
  after_docs.zero? &&
  illustrator_pid.nil? &&
  PROBE_DIR.join("output/final_output.ai").file? &&
  output_pdf.file? &&
  output_png.file? &&
  log.include?("[EQUIP] done engine=embedded imported=12") &&
  !log.match?(/\[(?:WARN|WARNING|ERROR)\]/i) &&
  sha256(SOURCE_AI) == AI_SHA
summary = {
  "schemaVersion" => 1,
  "status" => pass ? "pass" : "fail",
  "purpose" => "template-only declarative allowed-overlap opt-in probe",
  "allowedOverlapComponentPairs" => [ALLOWED_PAIR],
  "run" => run,
  "illustratorOpenDocumentsBefore" => before_docs,
  "illustratorOpenDocumentsAfter" => after_docs,
  "illustratorProcessStoppedAfter" => illustrator_pid.nil?,
  "sourceAiSha256Before" => AI_SHA,
  "sourceAiSha256After" => sha256(SOURCE_AI),
  "runtimeJsxSha256" => sha256(RUNTIME_JSX),
  "outputAiSha256" =>
    PROBE_DIR.join("output/final_output.ai").file? ?
      sha256(PROBE_DIR.join("output/final_output.ai")) :
      nil,
  "outputPdfSha256" => output_pdf.file? ? sha256(output_pdf) : nil,
  "visual300dpi" => output_png.to_s,
  "sourceBundleChanged" => false,
  "runtimeChanged" => false,
  "releaseReady" => false,
  "generatedAt" => Time.now.utc.iso8601,
}
write_json(PROBE_DIR.join("probe-summary.json"), summary)
puts JSON.pretty_generate(summary)
exit(pass ? 0 : 1)
