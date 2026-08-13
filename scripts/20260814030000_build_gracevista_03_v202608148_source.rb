#!/usr/bin/env ruby
# frozen_string_literal: true

# 駅、完了予定日、物件名領域を直したimmutable successorを作る。

require "digest"
require "fileutils"
require "json"
require "open3"
require "pathname"
require_relative "../lib/residential_flyer_local"

ROOT = Pathname(__dir__).parent
SOURCE_VERSION = "2026.08.14.3"
VERSION = "2026.08.14.8"
SOURCE_AI_SHA =
  "1d11c8b0ae545279ac79a6c44ac8766b4684a3dda754ddaf2eae8036671cce0a"
RUNTIME_COMMIT = "d357e06486fa82e973380d58587d013cc5fefd66"
SOURCE_DIR = ROOT.join("templates", "gracevista-3", SOURCE_VERSION)
TARGET_DIR = ROOT.join("templates", "gracevista-3", VERSION)
INPUT_AI = SOURCE_DIR.join("base_templete.ai")
OUTPUT_AI = TARGET_DIR.join("base_templete.ai")
WORK_DIR = ROOT.join("work", "gracevista-3-#{VERSION}-candidate")
CONFIG_PATH = WORK_DIR.join("authoring", "repair-layout.config.json")
REPORT_PATH = WORK_DIR.join("evidence", "authoring", "repair-layout-report.json")
SUMMARY_PATH = WORK_DIR.join("evidence", "authoring", "summary.json")
JSX_PATH = ROOT.join(
  "scripts/20260814025500_repair_gracevista_03_v202608148_layout.jsx",
)
SOURCE_FILES = %w[
  canonical_render_contract.json
  equipment_slot_contract.json
  fixed_equipment_layer_contract.json
  gate1.config.json
  image_layer_contract.json
  image_replace.config.json
  manifest.json
  provenance.json
  release-notes.md
  source_repair_contract.json
  text_layout_policy.config.json
  thumbnail.jpg
].freeze
PREFERRED_BREAK_PATTERN = "(?<=[ァ-ヶー])(?=[一-龠々０-９])"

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

def run_jsx(jsx_path, config_path)
  escaped_jsx = ResidentialFlyerLocal.escape_apple_script_string(jsx_path.expand_path)
  escaped_config = ResidentialFlyerLocal.escape_apple_script_string(config_path.expand_path)
  apple_script = <<~APPLESCRIPT
    with timeout of 900 seconds
      tell application id "com.adobe.illustrator" to do javascript \
        (POSIX file "#{escaped_jsx}") with arguments {"#{escaped_config}"}
    end timeout
  APPLESCRIPT
  stdout, stderr, status = Open3.capture3("osascript", "-e", apple_script)
  return stdout.strip if status.success?

  raise "Illustrator authoring failed: #{[stdout, stderr].join("\n")}"
end

def update_version(path, version)
  payload = read_json(path)
  payload["version"] = version if payload.key?("version")
  write_json(path, payload)
end

def point_bounds(left, top, right, bottom)
  {
    "left" => left,
    "top" => top,
    "right" => right,
    "bottom" => bottom,
    "width" => right - left,
    "height" => top - bottom,
  }
end

abort("source bundle is missing") unless SOURCE_DIR.directory?
abort("source AI SHA mismatch") unless INPUT_AI.file? && sha256(INPUT_AI) == SOURCE_AI_SHA
abort("target already exists: #{TARGET_DIR}") if
  TARGET_DIR.exist? && TARGET_DIR.children.any?
abort("authoring report already exists") if REPORT_PATH.exist?
SOURCE_FILES.each do |name|
  abort("source file is missing: #{name}") unless SOURCE_DIR.join(name).file?
end
abort("Illustrator has open user documents") unless illustrator_count.zero?

room_name_bounds = point_bounds(70.0, -182.0, 122.0, -356.0)
completion_bounds = point_bounds(686.0, -30.062, 828.0, -45.0)
FileUtils.mkdir_p(CONFIG_PATH.dirname)
FileUtils.mkdir_p(OUTPUT_AI.dirname)
write_json(
  CONFIG_PATH,
  {
    "inputAi" => INPUT_AI.to_s,
    "outputAi" => OUTPUT_AI.to_s,
    "reportJson" => REPORT_PATH.to_s,
    "roomName" => {
      "position" => {"x" => 83.442, "y" => -190.0},
      "bounds" => room_name_bounds,
    },
    "completion" => {"bounds" => completion_bounds},
  },
)
run_jsx(JSX_PATH, CONFIG_PATH)

abort("Illustrator document leak") unless illustrator_count.zero?
abort("candidate AI is missing") unless OUTPUT_AI.file? && OUTPUT_AI.size.positive?
abort("authoring report is missing") unless REPORT_PATH.file?
abort("source AI changed") unless sha256(INPUT_AI) == SOURCE_AI_SHA
authoring_report = read_json(REPORT_PATH)
abort("authoring report failed") unless authoring_report.fetch("status") == "pass"
abort("room name font changed") unless
  authoring_report.fetch("roomName").fetch("size") == 20.305
abort("room name source frame moved") unless
  authoring_report.fetch("roomName").fetch("position") == {"x" => 83.442, "y" => -248.252}
abort("completion placement changed") unless
  authoring_report.fetch("completion").fetch("position") == {"x" => 688, "y" => -30.437}

SOURCE_FILES.each do |name|
  FileUtils.cp(SOURCE_DIR.join(name), TARGET_DIR.join(name), preserve: true)
end

contract_path = TARGET_DIR.join("canonical_render_contract.json")
contract = read_json(contract_path)
contract.dig("derivedBindings", "room_name", "displayValueTransform")[
  "preferredBreakPattern"
] = PREFERRED_BREAK_PATTERN
write_json(contract_path, contract)

policy_path = TARGET_DIR.join("text_layout_policy.config.json")
policy = read_json(policy_path)
policy.dig("items", "room_name")["preserveSourceFramePlacement"] = false
station_pattern = policy.dig("items", "station_name", "templateValuePattern")
station_pattern["suffix"] = "」駅"
policy.dig("items", "completion_date_and_is_it_done")[
  "preserveSourceFramePlacement"
] = false
write_json(policy_path, policy)

gate1_path = TARGET_DIR.join("gate1.config.json")
gate1 = read_json(gate1_path)
gate1["version"] = VERSION
write_json(gate1_path, gate1)

%w[
  equipment_slot_contract.json
  fixed_equipment_layer_contract.json
  image_layer_contract.json
  image_replace.config.json
].each do |name|
  update_version(TARGET_DIR.join(name), VERSION)
end

candidate_sha = sha256(OUTPUT_AI)
repair_path = TARGET_DIR.join("source_repair_contract.json")
repair = read_json(repair_path)
repair["version"] = VERSION
repair["immediatePredecessor"] = {
  "version" => SOURCE_VERSION,
  "sha256" => SOURCE_AI_SHA,
  "releaseState" => "REJECTED_BY_VISUAL_REVIEW",
}
repair["repair"]["script"] = "../../../scripts/#{JSX_PATH.basename}"
repair["repair"]["changeScope"] = [
  "extend the vertical building-name region while retaining the 20.305pt source style",
  "prefer the declared Katakana-to-Kanji-or-number boundary for two-column building names",
  "render the station suffix as part of station_name while preserving the source AI decoration",
  "preserve the source-frame placement of the completion note",
]
repair["repair"]["sourcePositions"]["room_name"] = {"x" => 83.442, "y" => -248.252}
repair["repair"]["sourcePositions"]["completion_date_and_is_it_done"] = {
  "x" => 688.0,
  "y" => -30.437,
}
repair["repair"]["logicalBounds"]["room_name"] = room_name_bounds
repair["repair"]["logicalBounds"]["completion_date_and_is_it_done"] = completion_bounds
repair["repair"]["stationSuffixRenderedByValuePattern"] = true
repair["repair"]["sourceTexts"] ||= {}
repair["repair"]["sourceTexts"]["station_name"] = "「南行徳」"
repair["sourceCandidate"] = {
  "path" => "base_templete.ai",
  "sha256" => candidate_sha,
  "status" => "saved_closed_and_reopened",
}
repair["runtime"] = {
  "inheritedCommit" => RUNTIME_COMMIT,
  "changed" => true,
  "commonApiChanged" => true,
  "workerChanged" => false,
  "illustratorRuntimeChanged" => false,
}
repair["releaseReady"] = false
repair.delete("sourceCommit")
repair.delete("localValidation")
write_json(repair_path, repair)

provenance_path = TARGET_DIR.join("provenance.json")
provenance = read_json(provenance_path)
provenance["version"] = VERSION
provenance["sourceCandidate"] = {
  "relativePath" => "templates/gracevista-3/#{VERSION}/base_templete.ai",
  "sha256" => candidate_sha,
  "sizeBytes" => OUTPUT_AI.size,
  "status" => "saved_closed_and_reopened",
}
provenance["conversion"] = {
  "mode" => "illustrator-template-layout-and-opt-in-word-boundary-successor",
  "sourceSaved" => false,
  "candidateSaveCountForThisVersion" => 1,
  "reopened" => true,
  "canonicalMeaningChanged" => true,
  "sharedRuntimeChanged" => true,
  "commonApiChanged" => true,
  "workerChanged" => false,
  "illustratorRuntimeChanged" => false,
  "databaseChanged" => false,
  "demoStandardChanged" => false,
  "existingAiChanged" => false,
}
provenance["immediatePredecessor"] = {
  "version" => SOURCE_VERSION,
  "sha256" => SOURCE_AI_SHA,
  "releaseState" => "REJECTED_BY_VISUAL_REVIEW",
}
provenance["scope"]["templateOnly"] = false
provenance["scope"]["windowsVmUsed"] = false
provenance["scope"]["uploadPerformed"] = false
provenance["scope"]["activationPerformed"] = false
provenance["runtime"]["commit"] = RUNTIME_COMMIT
provenance["localValidation"] = {
  "status" => "pending",
  "gate1" => "pending",
  "gate2" => "pending",
  "gate3" => "pending",
  "visualEvaluation" => "pending",
  "normal03StrictRegression" => "pending",
  "demoStandardLegacyRegression" => "pending",
}
provenance["releaseState"] = "LOCAL_GATE_PENDING"
provenance["releaseReady"] = false
provenance.delete("sourceCommit")
write_json(provenance_path, provenance)

TARGET_DIR.join("release-notes.md").write(<<~MARKDOWN)
  # gracevista-3 #{VERSION}

  状態: LOCAL GATE PENDING / RELEASE BLOCKED

  - 物件名の20.305ptを維持し、縦方向の表示領域を広げました。
  - カタカナ語と後続の漢字・棟番号との境界を優先し、語の途中で改行しません。
  - 固定文字だった「駅」を駅名TextFrameへ統合し、差し替え後も表示します。
  - 完了予定日は元AIのx=688pt、y=-30.437ptを保持します。
  - Worker、Illustrator runtime、DB schema、demo-standard資産は変更していません。
  - Local Gate、既存テンプレート回帰、Windows VM Gate、アップロード、DB参照変更、activate、pushは未実施です。
MARKDOWN

manifest_path = TARGET_DIR.join("manifest.json")
manifest = read_json(manifest_path)
manifest["version"] = VERSION
manifest["sourceVersion"] = "gracevista-3/#{SOURCE_VERSION}@#{SOURCE_AI_SHA}"
manifest["sourceCommit"] = nil
manifest["runtimeCommit"] = RUNTIME_COMMIT
manifest["sourceAssetProvenance"] = {
  "sourceAi" => "templates/gracevista-3/#{SOURCE_VERSION}/base_templete.ai",
  "sourceAiSha256" => SOURCE_AI_SHA,
  "copyMode" => "immutable-illustrator-layout-and-opt-in-word-boundary-successor",
}
manifest["releaseEligibility"] = false
manifest["releaseReady"] = false
manifest["releaseApproved"] = false
manifest["userVisualReviewApproved"] = false
manifest["activationPerformed"] = false
manifest["vmValidationStatus"] = "pending"
manifest["releaseState"] = "LOCAL_GATE_PENDING"
manifest["knownGateFailures"] = [
  "Gate1, Gate2, and Gate3 have not run for this successor",
  "normal-03 strict and demo-standard legacy regressions have not run after the API follow-up",
  "DEV Windows VM and user visual approval have not run",
]
manifest["allowedNextStep"] =
  "run local Gate1 through Gate3, visual comparison, and shared-API regressions; do not upload, activate, push, or update golden"
manifest["validation"] = {
  "gate1LocalIllustrator" => "pending",
  "gate2ActualAdapter" => "pending",
  "gate3ProcessFreshCases" => 0,
  "roomNameAndNumberVisual" => "pending",
  "stationSuffixVisual" => "pending",
  "renovationVisual" => "pending",
  "lifeInformationVisual" => "pending",
  "equipmentVisual" => "pending",
  "windowsVmIllustrator" => "pending",
  "normal03StrictRegression" => "pending",
  "demoStandardLegacyRegression" => "pending",
}
manifest.delete("remainingReleaseGates")
manifest["files"] = %w[
  base_templete.ai
  text_layout_policy.config.json
  image_replace.config.json
  thumbnail.jpg
].to_h { |name| [name, sha256(TARGET_DIR.join(name))] }
manifest["sidecarFiles"] = %w[
  canonical_render_contract.json
  image_layer_contract.json
  fixed_equipment_layer_contract.json
  equipment_slot_contract.json
  gate1.config.json
  provenance.json
  release-notes.md
  source_repair_contract.json
].to_h { |name| [name, sha256(TARGET_DIR.join(name))] }
write_json(manifest_path, manifest)

write_json(
  SUMMARY_PATH,
  {
    "schemaVersion" => 1,
    "status" => "pass",
    "version" => VERSION,
    "inputAi" => INPUT_AI.to_s,
    "inputAiSha256Before" => SOURCE_AI_SHA,
    "inputAiSha256After" => sha256(INPUT_AI),
    "candidateAi" => OUTPUT_AI.to_s,
    "candidateAiSha256" => candidate_sha,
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
  "sourceAiSha256" => candidate_sha,
  "commonApiChanged" => true,
  "workerChanged" => false,
  "illustratorRuntimeChanged" => false,
  "databaseChanged" => false,
  "demoStandardChanged" => false,
)
