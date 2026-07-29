#!/usr/bin/env ruby
# frozen_string_literal: true

# 正式version保存前のprobe AIでactual embedded equipment-all衝突を固定する。

require "digest"
require "fileutils"
require "json"
require "open3"
require "pathname"
require "time"
require_relative "../lib/residential_flyer_local"

ROOT = Pathname(__dir__).parent
AI_SHA =
  "64b8cd60217b5d275f4d95d8380bf421e6caa64db0db988676c1086fc0bee9c8"
RUNTIME_COMMIT = "1de6fa2cf5ca0d801dbcd871ead2a0d577bc1d38"
RUNTIME_JSX_SHA =
  "1afd50468e99c7c37ebd49a49753227c98bb3e5bb2b39aa034bec60a728004f5"
SOURCE_DIR = ROOT.join(
  "work/gracevista-7-2026.07.30.1-candidate/probe-bundle-3",
)
DERIVED_DIR = ROOT.join(
  "work/gracevista-7-2026.07.30.1-candidate/probe-gate-3/derived",
)
RUNTIME_JSX = Pathname(
  "/Users/takekimukaida/.codex/worktrees/" \
    "gracevista-runtime-capabilities-20260729/residential-flyer/" \
    "packages/backend/illustrator/dist/inject_content_to_final_output.jsx",
)
ALLOWED_PAIRS = JSON.parse(ENV.fetch("GRACEVISTA_ALLOWED_PAIRS_JSON", "[]"))
PROBE_ID =
  ALLOWED_PAIRS.empty? ?
    "equipment-all-attempt-2-no-opt-in" :
    "equipment-all-attempt-2-allowed-pairs"
PROBE_DIR = ROOT.join(
  "work/gracevista-7-2026.07.30.1-candidate/evidence/" \
    "runtime-probes/#{PROBE_ID}",
)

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
    "osascript", "-e",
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
    "osascript", "-e",
    'tell application id "com.adobe.illustrator" to quit',
  )
  Process.kill("TERM", pid) unless status.success?
  raise "Illustrator did not quit" unless wait_for(-> { illustrator_pid.nil? }, 30)
end

def launch_fresh_illustrator
  quit_illustrator
  _stdout, stderr, status = Open3.capture3(
    "open", "/Applications/Adobe Illustrator 2026/Adobe Illustrator.app",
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

def equipment_meta(contract)
  components = {}
  groups = {}
  contract.fetch("groups").each do |group_id, group|
    groups[group_id] = group.merge("labelId" => group.fetch("labelComponentId"))
    components[group.fetch("labelComponentId")] = {
      "kind" => "label", "group" => group_id, "order" => 0,
    }
    group.fetch("orderedItemComponentIds").each_with_index do |component_id, index|
      components[component_id] = {
        "kind" => "item", "group" => group_id, "order" => (index + 1) * 10,
      }
    end
  end
  {
    "version" => 3,
    "sourceMode" => contract.fetch("sourceMode"),
    "layoutProfile" => contract,
    "groups" => groups,
    "components" => components,
  }
end

source_ai = SOURCE_DIR.join("base_templete.ai")
abort("probe already exists") if PROBE_DIR.exist?
abort("candidate AI mismatch") unless sha256(source_ai) == AI_SHA
abort("runtime JSX mismatch") unless sha256(RUNTIME_JSX) == RUNTIME_JSX_SHA
abort("Illustrator has open documents") if illustrator_pid && !illustrator_documents.zero?

FileUtils.mkdir_p(PROBE_DIR.join("input"))
FileUtils.mkdir_p(PROBE_DIR.join("output"))
FileUtils.mkdir_p(PROBE_DIR.join("visual"))
FileUtils.cp(source_ai, PROBE_DIR.join("input/final_templete.ai"), preserve: true)
FileUtils.cp(RUNTIME_JSX, PROBE_DIR.join("inject_content_to_final_output.jsx"))
adjusted = JSON.parse(DERIVED_DIR.join("adjusted_text_bounds.json").read)
source_map = adjusted.fetch("textBounds").to_h do |entry|
  [entry.fetch("name"), entry.dig("sourceTextFrame", "contents").to_s]
end
canonical_room_name = [
  source_map.fetch("room_name"),
  source_map.fetch("room_number").gsub(/\r\n?|\n/, ""),
].join("\n")
source_map["room_name"] = canonical_room_name
source_map["room_number"] = canonical_room_name
contract = JSON.parse(SOURCE_DIR.join("equipment_slot_contract.json").read)
contract.fetch("rules")["allowedOverlapComponentPairs"] = ALLOWED_PAIRS unless
  ALLOWED_PAIRS.empty?
meta = equipment_meta(contract)
item_ids = contract.dig("commonApi", "supportedItemIds")
adjusted["displayTextMap"] = source_map
adjusted["displayRunsMap"] = {}
adjusted["layoutDirectives"] = {}
adjusted["equipmentSelection"] = item_ids.to_h { |id| [id, true] }
adjusted["equipmentIconLayoutProfile"] = contract
adjusted["equipmentIconMeta"] = meta
adjusted["runtimeCapabilities"] = {
  "supportsBandOverride" => false,
  "supportsQr" => false,
}
adjusted["outputPurpose"] = "gracevista-07-#{PROBE_ID}"
write_json(PROBE_DIR.join("input/adjusted_text_bounds.json"), adjusted)
config = {
  "inputAi" => "./input/final_templete.ai",
  "targetTextBoundsJson" => "./input/adjusted_text_bounds.json",
  "adjustedTextBoundsJson" => "./output/adjusted_text_bounds.json",
  "outputAi" => "./output/final_output.ai",
  "outputPdf" => "./output/final_output.pdf",
  "logFile" => "./output/inject_content_to_final_output.log",
  "imageReplaceConfigJson" => "",
  "bandReplace" => {"enabled" => false},
  "qrReplace" => {"enabled" => false},
  "planReplace" => {"enabled" => false},
  "closeDocumentAfterExport" => true,
  "quitAppAtEnd" => false,
  "selfFitting" => true,
}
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
summary = {
  "schemaVersion" => 1,
  "status" => run["success"] ? "pass" : "expected_diagnostic_failure",
  "purpose" => "save-before actual embedded equipment-all collision probe",
  "allowedOverlapComponentPairs" => ALLOWED_PAIRS,
  "run" => run,
  "logTail" => log.lines.last(40).join,
  "illustratorOpenDocumentsBefore" => before_docs,
  "illustratorOpenDocumentsAfter" => after_docs,
  "illustratorProcessStoppedAfter" => illustrator_pid.nil?,
  "sourceAiSha256Before" => AI_SHA,
  "sourceAiSha256After" => sha256(source_ai),
  "runtimeCommit" => RUNTIME_COMMIT,
  "runtimeJsxSha256" => sha256(RUNTIME_JSX),
  "outputAiSha256" =>
    PROBE_DIR.join("output/final_output.ai").file? ?
      sha256(PROBE_DIR.join("output/final_output.ai")) :
      nil,
  "outputPdfSha256" => output_pdf.file? ? sha256(output_pdf) : nil,
  "visual300dpi" => output_png.file? ? output_png.to_s : nil,
  "sourceChangedDuringDiagnostics" => false,
  "runtimeChanged" => false,
  "releaseReady" => false,
  "generatedAt" => Time.now.utc.iso8601,
}
write_json(PROBE_DIR.join("probe-summary.json"), summary)
puts JSON.pretty_generate(
  "status" => summary.fetch("status"),
  "allowedOverlapComponentPairs" => ALLOWED_PAIRS,
  "runSuccess" => run.fetch("success"),
  "logTail" => summary.fetch("logTail"),
  "sourceChangedDuringDiagnostics" =>
    summary.fetch("sourceChangedDuringDiagnostics"),
)
