#!/usr/bin/env ruby
# frozen_string_literal: true

# おすすめポイントと物件名中心を直した14.15の不変後継版を作る。

require "digest"
require "fileutils"
require "json"
require "open3"
require "pathname"
require_relative "../lib/residential_flyer_local"

ROOT = Pathname(__dir__).parent
SOURCE_VERSION = "2026.08.14.15"
VERSION = "2026.08.14.16"
SOURCE_AI_SHA256 =
  "65f0445c550cf9f827ce162b700ff1d176aa65cbbf95361dfda72c53888636d0"
RUNTIME_COMMIT = "1bf6d5e5995be5797aaa95220c85e74c255beed2"
SOURCE_DIR = ROOT.join("templates", "gracevista-3", SOURCE_VERSION)
TARGET_DIR = ROOT.join("templates", "gracevista-3", VERSION)
INPUT_AI = SOURCE_DIR.join("base_templete.ai")
OUTPUT_AI = TARGET_DIR.join("base_templete.ai")
WORK_DIR = ROOT.join("work", "gracevista-3-#{VERSION}-candidate")
CONFIG_PATH = WORK_DIR.join("authoring", "repair-alignment.config.json")
REPORT_PATH = WORK_DIR.join("evidence", "authoring", "repair-alignment-report.json")
SUMMARY_PATH = WORK_DIR.join("evidence", "authoring", "summary.json")
JSX_PATH = ROOT.join(
  "scripts/20260814185500_repair_gracevista_03_v2026081416_alignment.jsx",
)
ROOM_NAME_BOUNDS = {
  "left" => 67.22,
  "top" => -120.0,
  "right" => 119.22,
  "bottom" => -356.0,
  "width" => 52.0,
  "height" => 236.0,
}.freeze
SELLING_POINTS_BOUNDS = {
  "left" => 110.0,
  "top" => -426.0,
  "right" => 540.0,
  "bottom" => -448.0,
  "width" => 430.0,
  "height" => 22.0,
}.freeze

def sha256(path)
  Digest::SHA256.file(path).hexdigest
end

def read_json(path)
  JSON.parse(path.read)
end

def write_json(path, payload)
  path.write("#{JSON.pretty_generate(payload)}\n")
end

def illustrator_count
  stdout, stderr, status = Open3.capture3(
    "osascript",
    "-e",
    'tell application id "com.adobe.illustrator" to return count documents',
  )
  raise "Illustrator snapshot failed: #{stderr}" unless status.success?

  Integer(stdout.strip)
end

def run_jsx(jsx_path, config_path, expected_output:, timeout: 900)
  expected_path = Pathname(expected_output)
  raise "stale expected output: #{expected_path}" if expected_path.exist?
  escaped_jsx = ResidentialFlyerLocal.escape_apple_script_string(jsx_path.expand_path)
  escaped_config = ResidentialFlyerLocal.escape_apple_script_string(config_path.expand_path)
  apple_script = <<~APPLESCRIPT
    with timeout of 900 seconds
      tell application id "com.adobe.illustrator" to do javascript \
        (POSIX file "#{escaped_jsx}") with arguments {"#{escaped_config}"}
    end timeout
  APPLESCRIPT
  stdin, stdout, stderr, wait_thread = Open3.popen3("osascript", "-e", apple_script)
  stdin.close
  deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + timeout
  output_written_at = nil
  loop do
    break if wait_thread.join(0.25)
    output_written_at ||= Process.clock_gettime(Process::CLOCK_MONOTONIC) if
      expected_path.file? && expected_path.size.positive?
    break if output_written_at &&
      Process.clock_gettime(Process::CLOCK_MONOTONIC) - output_written_at >= 5
    raise "Illustrator authoring timeout: #{jsx_path}" if
      Process.clock_gettime(Process::CLOCK_MONOTONIC) >= deadline
  end
  process_finished = !wait_thread.alive?
  if wait_thread.alive?
    Process.kill("TERM", wait_thread.pid)
    wait_thread.join(2)
    Process.kill("KILL", wait_thread.pid) if wait_thread.alive?
  end
  stdout_text = stdout.read
  stderr_text = stderr.read
  if process_finished && !wait_thread.value.success?
    raise "Illustrator authoring failed: #{[stdout_text, stderr_text].join("\n")}"
  end
  unless expected_path.file? && expected_path.size.positive?
    raise "Illustrator authoring output missing: #{expected_path}"
  end
  process_finished ? stdout_text.strip : "artifact-written-process-stopped"
ensure
  stdout.close unless stdout.nil? || stdout.closed?
  stderr.close unless stderr.nil? || stderr.closed?
end

def copy_declared_source_files(source_manifest)
  declared_paths = source_manifest.fetch("files").keys +
    source_manifest.fetch("sidecarFiles").keys
  declared_paths.reject { |relative_path| relative_path == "base_templete.ai" }.each do |relative_path|
    source_path = SOURCE_DIR.join(relative_path)
    target_path = TARGET_DIR.join(relative_path)
    raise "source file is missing: #{relative_path}" unless source_path.file?

    FileUtils.mkdir_p(target_path.dirname)
    FileUtils.cp(source_path, target_path, preserve: true)
  end
end

def update_version(path)
  payload = read_json(path)
  payload["version"] = VERSION if payload.key?("version")
  write_json(path, payload)
end

def bounds_match_with_stroke?(actual, expected, stroke_offset: 0.375)
  %w[left right].all? do |key|
    (actual.fetch(key) - expected.fetch(key) - stroke_offset).abs <= 0.001
  end && %w[top bottom].all? do |key|
    (actual.fetch(key) - expected.fetch(key) + stroke_offset).abs <= 0.001
  end && %w[width height].all? do |key|
    (actual.fetch(key) - expected.fetch(key)).abs <= 0.001
  end
end

abort("source bundle is missing") unless SOURCE_DIR.directory?
abort("source AI SHA mismatch") unless INPUT_AI.file? && sha256(INPUT_AI) == SOURCE_AI_SHA256
source_manifest = read_json(SOURCE_DIR.join("manifest.json"))
target_files = TARGET_DIR.exist? ? TARGET_DIR.children : []
declared_target_paths = (
  source_manifest.fetch("files").keys +
  source_manifest.fetch("sidecarFiles").keys +
  ["manifest.json"]
).map { |relative_path| TARGET_DIR.join(relative_path) }
unexpected_target_files = target_files.reject do |path|
  path == OUTPUT_AI || declared_target_paths.any? do |declared_path|
    path == declared_path || declared_path.to_s.start_with?("#{path}/")
  end
end
abort("target contains unexpected files: #{unexpected_target_files.join(', ')}") if
  unexpected_target_files.any?
if OUTPUT_AI.exist?
  abort("authoring report is missing for the saved candidate") unless REPORT_PATH.file?
  abort("saved candidate authoring report failed") unless
    read_json(REPORT_PATH).fetch("status") == "pass"
elsif REPORT_PATH.exist?
  abort("authoring report exists without a saved candidate")
end
abort("Illustrator has open user documents") unless illustrator_count.zero?

FileUtils.mkdir_p(CONFIG_PATH.dirname)
FileUtils.mkdir_p(OUTPUT_AI.dirname)
unless OUTPUT_AI.exist?
  write_json(
    CONFIG_PATH,
    {
      "inputAi" => INPUT_AI.to_s,
      "outputAi" => OUTPUT_AI.to_s,
      "reportJson" => REPORT_PATH.to_s,
      "roomNameBounds" => ROOM_NAME_BOUNDS,
      "sellingPointsBounds" => SELLING_POINTS_BOUNDS,
    },
  )
  run_jsx(JSX_PATH, CONFIG_PATH, expected_output: REPORT_PATH)
end

abort("Illustrator document leak") unless illustrator_count.zero?
abort("source AI changed") unless sha256(INPUT_AI) == SOURCE_AI_SHA256
authoring_report = read_json(REPORT_PATH)
abort("authoring report failed") unless authoring_report.fetch("status") == "pass"
abort("room name bounds mismatch") unless bounds_match_with_stroke?(
  authoring_report.fetch("roomNameBounds"),
  ROOM_NAME_BOUNDS,
)
abort("selling points bounds mismatch") unless bounds_match_with_stroke?(
  authoring_report.fetch("sellingPointsBounds"),
  SELLING_POINTS_BOUNDS,
)
abort("room name font changed") unless authoring_report.dig("roomName", "size") == 20.305
abort("room number font changed") unless authoring_report.dig("roomNumber", "size") == 20.305
abort("selling point font changed") unless authoring_report.dig("sellingPoints", "size") == 11.265
abort("selling point tracking changed") unless authoring_report.dig("sellingPoints", "tracking") == 100

copy_declared_source_files(source_manifest)
FileUtils.cp(
  SOURCE_DIR.join("manifest.json"),
  TARGET_DIR.join("manifest.json"),
  preserve: true,
)
%w[
  equipment_slot_contract.json
  fixed_equipment_layer_contract.json
  gate1.config.json
  image_layer_contract.json
  image_replace.config.json
].each { |name| update_version(TARGET_DIR.join(name)) }

equipment_path = TARGET_DIR.join("equipment_slot_contract.json")
equipment = read_json(equipment_path)
equipment["componentAssets"] = equipment.fetch("componentAssets").transform_values do |blob_key|
  blob_key.sub("/#{SOURCE_VERSION}/", "/#{VERSION}/")
end
write_json(equipment_path, equipment)

candidate_sha256 = sha256(OUTPUT_AI)
repair_path = TARGET_DIR.join("source_repair_contract.json")
repair = read_json(repair_path)
repair["version"] = VERSION
repair["status"] = "template_only_alignment_successor"
repair["immediatePredecessor"] = {
  "version" => SOURCE_VERSION,
  "sha256" => SOURCE_AI_SHA256,
  "releaseState" => "SUPERSEDED_BY_ALIGNMENT_SUCCESSOR",
}
repair["repair"]["script"] = "../../../scripts/#{JSX_PATH.basename}"
repair["repair"]["changeScope"] = [
  "move the room-name logical center 2.78pt left to match the room-number runtime center",
  "keep the single 11.265pt selling-points frame and equal full-width separators",
  "constrain and center the selling-points line inside the photo-safe x=110..540pt range",
]
repair["repair"]["logicalBounds"]["room_name"] = ROOM_NAME_BOUNDS
repair["repair"]["logicalBounds"]["point1"] = SELLING_POINTS_BOUNDS
repair["repair"]["roomNameAndNumberAlignment"] = {
  "roomNameRuntimeCenterX" => 93.595,
  "roomNumberRuntimeCenterX" => 93.595,
  "runtimeCenterDifferencePt" => 0.0,
}
repair["repair"]["sellingPointsAcceptance"] = {
  "singleTextFrame" => true,
  "uniformCharacterStyle" => true,
  "equalFullWidthSeparators" => true,
  "centeredInsidePhotoSafeArea" => true,
}
repair["sourceCandidate"] = {
  "path" => "base_templete.ai",
  "sha256" => candidate_sha256,
  "status" => "saved_closed_and_reopened",
}
repair["runtime"] = {
  "inheritedCommit" => RUNTIME_COMMIT,
  "changed" => false,
  "commonApiChanged" => false,
  "workerChanged" => false,
  "illustratorRuntimeChanged" => false,
}
repair["releaseReady"] = false
repair.delete("sourceCommit")
repair["localValidation"] = {
  "gate1" => "pending",
  "gate2" => "pending",
  "gate3" => "pending",
  "fivePropertyVisual" => "pending",
  "normal03StrictRegression" => "not_required_template_only",
  "demoStandardLegacyRegression" => "not_required_template_only",
}
write_json(repair_path, repair)

provenance_path = TARGET_DIR.join("provenance.json")
provenance = read_json(provenance_path)
provenance["version"] = VERSION
provenance["sourceCandidate"] = {
  "relativePath" => "templates/gracevista-3/#{VERSION}/base_templete.ai",
  "sha256" => candidate_sha256,
  "sizeBytes" => OUTPUT_AI.size,
  "status" => "saved_closed_and_reopened",
}
provenance["conversion"] = {
  "mode" => "illustrator-template-only-alignment-successor",
  "sourceSaved" => false,
  "candidateSaveCountForThisVersion" => 1,
  "reopened" => true,
  "canonicalMeaningChanged" => false,
  "sharedRuntimeChanged" => false,
  "commonApiChanged" => false,
  "workerChanged" => false,
  "illustratorRuntimeChanged" => false,
  "databaseChanged" => false,
  "demoStandardChanged" => false,
  "existingAiChanged" => false,
}
provenance["immediatePredecessor"] = {
  "version" => SOURCE_VERSION,
  "sha256" => SOURCE_AI_SHA256,
  "releaseState" => "SUPERSEDED_BY_ALIGNMENT_SUCCESSOR",
}
provenance["scope"]["templateOnly"] = true
provenance["scope"]["windowsVmUsed"] = false
provenance["scope"]["uploadPerformed"] = false
provenance["scope"]["activationPerformed"] = false
provenance["runtime"]["commit"] = RUNTIME_COMMIT
provenance["runtime"]["changed"] = false
provenance["runtime"]["commonApiChanged"] = false
provenance["localValidation"] = {
  "status" => "pending",
  "gate1" => "pending",
  "gate2" => "pending",
  "gate3" => "pending",
  "visualEvaluation" => "pending",
  "normal03StrictRegression" => "not_required_template_only",
  "demoStandardLegacyRegression" => "not_required_template_only",
}
provenance["releaseState"] = "LOCAL_GATE_PENDING"
provenance["releaseReady"] = false
provenance.delete("sourceCommit")
write_json(provenance_path, provenance)

TARGET_DIR.join("release-notes.md").write(<<~MARKDOWN)
  # gracevista-3 #{VERSION}

  状態: LOCAL GATE PENDING / RELEASE BLOCKED

  - 物件名の横中心を2.78pt左へ移し、部屋番号の中心へ揃えます。
  - おすすめポイントは単一TextFrame・同一文字スタイル・等幅の全角区切りを維持します。
  - おすすめポイントの論理枠を写真内側のx=110〜540ptへ収め、左右を中央配置します。
  - 共通API、Worker、Illustrator runtime、DB schema、demo-standard資産は変更していません。
  - Local Gate、Windows VM Gate、アップロード、DB参照変更、activate、pushは未実施です。
MARKDOWN

manifest_path = TARGET_DIR.join("manifest.json")
manifest = read_json(manifest_path)
manifest["version"] = VERSION
manifest["sourceVersion"] = "gracevista-3/#{SOURCE_VERSION}@#{SOURCE_AI_SHA256}"
manifest["sourceCommit"] = nil
manifest["runtimeCommit"] = RUNTIME_COMMIT
manifest["sourceAssetProvenance"] = {
  "sourceAi" => "templates/gracevista-3/#{SOURCE_VERSION}/base_templete.ai",
  "sourceAiSha256" => SOURCE_AI_SHA256,
  "copyMode" => "immutable-template-only-alignment-successor",
}
manifest["releaseEligibility"] = false
manifest["releaseReady"] = false
manifest["releaseApproved"] = false
manifest["userVisualReviewApproved"] = false
manifest["activationPerformed"] = false
manifest["vmValidationStatus"] = "pending"
manifest["releaseState"] = "LOCAL_GATE_PENDING"
manifest["knownGateFailures"] = [
  "Gate1, Gate2, Gate3, and five-property visual review have not run",
  "DEV Windows VM and user visual approval have not run",
]
manifest["allowedNextStep"] =
  "run local Gate1 through Gate3 and five-property visual comparison; do not upload, activate, push, or update golden"
manifest["validation"] = {
  "gate1LocalIllustrator" => "pending",
  "gate2ActualAdapter" => "pending",
  "gate3ProcessFreshCases" => 0,
  "roomNameAndNumberVisual" => "pending",
  "sellingPointsVisual" => "pending",
  "windowsVmIllustrator" => "pending",
  "normal03StrictRegression" => "not_required_template_only",
  "demoStandardLegacyRegression" => "not_required_template_only",
}
manifest.delete("remainingReleaseGates")
manifest["files"] = manifest.fetch("files").keys.to_h do |relative_path|
  [relative_path, sha256(TARGET_DIR.join(relative_path))]
end
manifest["sidecarFiles"] = manifest.fetch("sidecarFiles").keys.to_h do |relative_path|
  [relative_path, sha256(TARGET_DIR.join(relative_path))]
end
write_json(manifest_path, manifest)

write_json(
  SUMMARY_PATH,
  {
    "schemaVersion" => 1,
    "status" => "pass",
    "version" => VERSION,
    "inputAi" => INPUT_AI.to_s,
    "inputAiSha256Before" => SOURCE_AI_SHA256,
    "inputAiSha256After" => sha256(INPUT_AI),
    "candidateAi" => OUTPUT_AI.to_s,
    "candidateAiSha256" => candidate_sha256,
    "candidateAiSizeBytes" => OUTPUT_AI.size,
    "illustratorOpenDocumentsBefore" => 0,
    "illustratorOpenDocumentsAfter" => 0,
    "saveCount" => 1,
    "reopened" => true,
    "sourceChangedDuringDiagnostics" => false,
    "releaseReady" => false,
  },
)

puts JSON.pretty_generate(
  "status" => manifest.fetch("releaseState"),
  "version" => VERSION,
  "sourceAiSha256" => candidate_sha256,
  "commonApiChanged" => false,
  "workerChanged" => false,
  "illustratorRuntimeChanged" => false,
  "databaseChanged" => false,
  "demoStandardChanged" => false,
)
