#!/usr/bin/env ruby
# frozen_string_literal: true

# 物件名、完了予定、おすすめポイント、設備「その他」を直した後継版を作る。

require "digest"
require "fileutils"
require "json"
require "open3"
require "pathname"
require_relative "../lib/residential_flyer_local"

ROOT = Pathname(__dir__).parent
SOURCE_VERSION = "2026.08.14.8"
VERSION = "2026.08.14.11"
SOURCE_AI_SHA =
  "057f318781e07532e978e2f415305c72d35c274123163dd6bff3ec6be3a7bbf1"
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
  "scripts/20260814160500_repair_gracevista_03_v2026081411_layout.jsx",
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
target_files = TARGET_DIR.exist? ? TARGET_DIR.children : []
unexpected_target_files = target_files.reject { |path| path == OUTPUT_AI }
abort("target contains unexpected files: #{unexpected_target_files.join(', ')}") if
  unexpected_target_files.any?
if OUTPUT_AI.exist?
  abort("authoring report is missing for the saved candidate") unless REPORT_PATH.file?
  abort("saved candidate authoring report failed") unless
    read_json(REPORT_PATH).fetch("status") == "pass"
elsif REPORT_PATH.exist?
  abort("authoring report exists without a saved candidate")
end
SOURCE_FILES.each do |name|
  abort("source file is missing: #{name}") unless SOURCE_DIR.join(name).file?
end
abort("Illustrator has open user documents") unless illustrator_count.zero?

room_name_bounds = point_bounds(70.0, -120.0, 122.0, -356.0)
completion_bounds = point_bounds(686.0, -26.812, 828.0, -45.0)
point_bounds_by_name = {
  "point1" => point_bounds(120.0, -426.0, 560.0, -448.0),
}
other_label_slot = point_bounds(739.539, -414.726, 750.875, -471.14)
other_item_slot = point_bounds(754.941, -423.78, 790.388, -462.392)
FileUtils.mkdir_p(CONFIG_PATH.dirname)
FileUtils.mkdir_p(OUTPUT_AI.dirname)
write_json(
  CONFIG_PATH,
  {
    "inputAi" => INPUT_AI.to_s,
    "outputAi" => OUTPUT_AI.to_s,
    "reportJson" => REPORT_PATH.to_s,
    "roomName" => {"bounds" => room_name_bounds},
    "completion" => {"bounds" => completion_bounds},
    "points" => point_bounds_by_name.map do |name, bounds|
      {"name" => name, "bounds" => bounds}
    end,
    "equipmentOther" => {
      "library" => {
        "left" => 893.563,
        "width" => 12.874,
        "centerY" => -520.0,
        "outerHeight" => 51.676,
      },
      "labelSlot" => other_label_slot,
      "itemSlot" => other_item_slot,
    },
  },
)
run_jsx(JSX_PATH, CONFIG_PATH, expected_output: REPORT_PATH) unless OUTPUT_AI.exist?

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
abort("completion source frame moved") unless
  authoring_report.fetch("completion").fetch("position") == {"x" => 688, "y" => -30.437}
abort("selling points were not merged") unless
  authoring_report.fetch("points").length == 1 &&
  authoring_report.dig("points", 0, "size") == 11.265 &&
  authoring_report.dig("points", 0, "contents") ==
    "・南東向き　・開放的な対面キッチン採用　・スーパー・薬局徒歩10分圏内"
abort("other label is not full height") unless
  authoring_report.dig("equipmentOther", "groupBounds", "height") >= 51.67

SOURCE_FILES.each do |name|
  FileUtils.cp(SOURCE_DIR.join(name), TARGET_DIR.join(name), preserve: true)
end

contract_path = TARGET_DIR.join("canonical_render_contract.json")
contract = read_json(contract_path)
room_transform = contract.dig("derivedBindings", "room_name", "displayValueTransform")
room_transform["maximumLineLength"] = 12
room_transform["maximumLines"] = 1
room_transform["outputPattern"] = "^[^\\r\\n]+$"
room_transform.delete("preferredBreakPattern")
contract.fetch("physicalRenderTargets").fetch("textFrames").delete("point2")
contract.fetch("physicalRenderTargets").fetch("textFrames").delete("point3")
%w[point1 point2 point3].each do |name|
  contract.fetch("canonicalBindings")[name] = {
    "kind" => "derived_input",
    "derivedTarget" => "selling_points_line",
  }
end
contract.fetch("derivedBindings")["selling_points_line"] = {
  "kind" => "text_frame",
  "sources" => %w[point1 point2 point3],
  "target" => "point1",
  "bounds" => "point1",
  "operation" => "join_nonempty",
  "separator" => "　・",
  "finalOwner" => "point1",
  "consumeSources" => true,
}
write_json(contract_path, contract)

policy_path = TARGET_DIR.join("text_layout_policy.config.json")
policy = read_json(policy_path)
room_policy = policy.dig("items", "room_name")
room_policy["verticalAlign"] = "BOTTOM"
room_policy["maxLines"] = 1
room_policy["maxInputLines"] = 1
room_policy["minSize"] = 14
room_policy["preserveSourceFramePlacement"] = false
policy.dig("items", "completion_date_and_is_it_done")[
  "preserveSourceFramePlacement"
] = false
%w[point1 point2 point3].each do |name|
  point_policy = policy.dig("items", name)
  point_policy.delete("sharedFontGroup")
  point_policy.delete("sharedFontPriority")
  point_policy.delete("preserveSharedFontMemberPlacement")
  point_policy["minSize"] = 7
end
policy.fetch("items").delete("point2")
policy.fetch("items").delete("point3")
write_json(policy_path, policy)

gate1_path = TARGET_DIR.join("gate1.config.json")
gate1 = read_json(gate1_path)
gate1["version"] = VERSION
gate1["textTargets"] -= %w[point2 point3]
write_json(gate1_path, gate1)

%w[
  equipment_slot_contract.json
  fixed_equipment_layer_contract.json
  image_layer_contract.json
  image_replace.config.json
].each do |name|
  update_version(TARGET_DIR.join(name), VERSION)
end

equipment_path = TARGET_DIR.join("equipment_slot_contract.json")
equipment = read_json(equipment_path)
equipment.dig("groups", "other")["labelSlotLayout"] = "full_height_like_new_replace"
equipment.dig("groups", "other")["itemSlotLayout"] = "centered_like_new_replace_single_item"
write_json(equipment_path, equipment)

candidate_sha = sha256(OUTPUT_AI)
repair_path = TARGET_DIR.join("source_repair_contract.json")
repair = read_json(repair_path)
repair["version"] = VERSION
repair["immediatePredecessor"] = {
  "version" => "2026.08.14.10",
  "sha256" => "fc2ad4f41873c493eea6a363b359a32f14a6443bb5ba8ed2b2d9fdf390e404c6",
  "releaseState" => "REJECTED_BY_VISUAL_REVIEW",
}
repair["repair"]["script"] = "../../../scripts/#{JSX_PATH.basename}"
repair["repair"]["changeScope"] = [
  "render building names as one unbroken vertical column above the separator line",
  "retain long-text repositioning and lift the completion note by 3.25pt to the source-AI height",
  "merge all selling points into the source-like single 11.265pt line",
  "make the other equipment label and item use the full-height new-replace layout",
]
repair["repair"]["logicalBounds"]["room_name"] = room_name_bounds
repair["repair"]["logicalBounds"]["completion_date_and_is_it_done"] = completion_bounds
point_bounds_by_name.each do |name, bounds|
  repair["repair"]["logicalBounds"][name] = bounds
end
repair["repair"]["logicalBounds"].delete("point2")
repair["repair"]["logicalBounds"].delete("point3")
repair["repair"]["textFrameStyles"]["point1"] = {
  "postScriptName" => "KozMinPr6N-Medium",
  "size" => 11.265,
}
repair["repair"]["textFrameStyles"].delete("point2")
repair["repair"]["textFrameStyles"].delete("point3")
repair["repair"]["equipmentOtherLayout"] = {
  "mode" => "full_height_like_new_replace",
  "libraryLabelBounds" => authoring_report.dig("equipmentOther", "groupBounds"),
  "labelSlot" => other_label_slot.merge("centerY" => -442.933),
  "itemSlot" => other_item_slot.merge("centerY" => -443.086),
}
repair["sourceCandidate"] = {
  "path" => "base_templete.ai",
  "sha256" => candidate_sha,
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
  "mode" => "illustrator-template-only-layout-successor",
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
  "version" => "2026.08.14.10",
  "sha256" => "fc2ad4f41873c493eea6a363b359a32f14a6443bb5ba8ed2b2d9fdf390e404c6",
  "releaseState" => "REJECTED_BY_VISUAL_REVIEW",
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

  - 物件名を改行しない縦1列とし、区切り線の直上へ下揃えします。
  - 完了予定日は長文対応の再配置方式を維持し、元AIの高さへ3.25pt上げます。
  - おすすめポイント3項目は元AIと同じ横一続きの11.265pt一行へ結合します。
  - 設備「その他」は「新規貼替」と同じ全高のラベル帯・中央配置にします。
  - 共通API、Worker、Illustrator runtime、DB schema、demo-standard資産は変更していません。
  - Local Gate、Windows VM Gate、アップロード、DB参照変更、activate、pushは未実施です。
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
  "copyMode" => "immutable-template-only-layout-successor",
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
  "completionVisual" => "pending",
  "sellingPointsVisual" => "pending",
  "equipmentOtherVisual" => "pending",
  "windowsVmIllustrator" => "pending",
  "normal03StrictRegression" => "not_required_template_only",
  "demoStandardLegacyRegression" => "not_required_template_only",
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
  "commonApiChanged" => false,
  "workerChanged" => false,
  "illustratorRuntimeChanged" => false,
  "databaseChanged" => false,
  "demoStandardChanged" => false,
)
