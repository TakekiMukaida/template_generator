#!/usr/bin/env ruby
# frozen_string_literal: true

# GraceVista固有の文字配置を修正したimmutable successorを作る。

require "digest"
require "fileutils"
require "json"
require "open3"
require "pathname"
require_relative "../lib/residential_flyer_local"

ROOT = Pathname(__dir__).parent
SOURCE_VERSION = "2026.08.09.2"
VERSION = "2026.08.13.2"
SOURCE_AI_SHA =
  "e2764aa6b586e351433b92b80538e8469b9c49bc89cf2d80c7498a12a9a6783e"
SOURCE_DIR = ROOT.join("templates", "gracevista-3", SOURCE_VERSION)
TARGET_DIR = ROOT.join("templates", "gracevista-3", VERSION)
INPUT_AI = SOURCE_DIR.join("base_templete.ai")
OUTPUT_AI = TARGET_DIR.join("base_templete.ai")
WORK_DIR = ROOT.join("work", "gracevista-3-#{VERSION}-candidate")
CONFIG_PATH = WORK_DIR.join("authoring", "repair-layout.config.json")
REPORT_PATH = WORK_DIR.join("evidence", "authoring", "repair-layout-report.json")
SUMMARY_PATH = WORK_DIR.join("evidence", "authoring", "summary.json")
JSX_PATH = ROOT.join(
  "scripts/20260813110000_repair_gracevista_03_v202608132_layout.jsx",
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
POINT_BOUNDS = {
  "point1" => {
    "left" => 120.0,
    "top" => -426.0,
    "right" => 190.0,
    "bottom" => -448.0,
  },
  "point2" => {
    "left" => 195.0,
    "top" => -426.0,
    "right" => 365.0,
    "bottom" => -448.0,
  },
  "point3" => {
    "left" => 355.0,
    "top" => -426.0,
    "right" => 540.0,
    "bottom" => -448.0,
  },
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

abort("source bundle is missing") unless SOURCE_DIR.directory?
abort("source AI SHA mismatch") unless INPUT_AI.file? && sha256(INPUT_AI) == SOURCE_AI_SHA
abort("target already exists: #{TARGET_DIR}") if
  TARGET_DIR.exist? && TARGET_DIR.children.any?
abort("authoring report already exists") if REPORT_PATH.exist?
SOURCE_FILES.each do |name|
  abort("source file is missing: #{name}") unless SOURCE_DIR.join(name).file?
end
abort("Illustrator has open user documents") unless illustrator_count.zero?

FileUtils.mkdir_p(CONFIG_PATH.dirname)
FileUtils.mkdir_p(OUTPUT_AI.dirname)
write_json(
  CONFIG_PATH,
  {
    "inputAi" => INPUT_AI.to_s,
    "outputAi" => OUTPUT_AI.to_s,
    "reportJson" => REPORT_PATH.to_s,
    "roomNamePosition" => {"x" => 83.442, "y" => -248.252},
    "pointBounds" => POINT_BOUNDS,
    "lifeInformation" => {
      "namePosition" => {"x" => 561.127, "y" => -151.091},
      "distancePosition" => {"x" => 584.087, "y" => -162.427},
      "namePostScriptName" => "GenWanMin2JP-SB",
      "distancePostScriptName" => "GenWanMin2JP-R",
      "leadingPt" => 22.672,
    },
  },
)
run_jsx(JSX_PATH, CONFIG_PATH)

abort("Illustrator document leak") unless illustrator_count.zero?
abort("candidate AI is missing") unless OUTPUT_AI.file? && OUTPUT_AI.size.positive?
abort("authoring report is missing") unless REPORT_PATH.file?
abort("source AI changed") unless sha256(INPUT_AI) == SOURCE_AI_SHA
authoring_report = read_json(REPORT_PATH)
abort("authoring report failed") unless authoring_report.fetch("status") == "pass"

SOURCE_FILES.each do |name|
  FileUtils.cp(SOURCE_DIR.join(name), TARGET_DIR.join(name), preserve: true)
end

policy_path = TARGET_DIR.join("text_layout_policy.config.json")
policy = read_json(policy_path)
room_name = policy.fetch("items").fetch("room_name")
room_name.merge!(
  "verticalAlign" => "TOP",
  "maxLines" => 2,
  "maxInputLines" => 2,
  "allowWrap" => false,
  "preserveSourceFramePlacement" => true,
)

%w[point1 point2 point3].each_with_index do |name, index|
  policy.fetch("items").fetch(name).replace(
    "horizontalAlign" => "CENTER",
    "verticalAlign" => "MIDDLE",
    "maxLines" => 1,
    "maxInputLines" => 1,
    "allowWrap" => false,
    "minSize" => 7,
    "sharedFontGroup" => "selling_points",
    "sharedFontPriority" => (index + 1) * 10,
    "preserveSharedFontMemberPlacement" => false,
    "preserveSourceFramePlacement" => false,
    "reuseSourceFrame" => false,
    "templateValuePattern" => {
      "stripInputPrefixes" => ["・"],
      "prefix" => "・",
      "preserveSourceValueStyle" => true,
    },
  )
end

normalization = policy
  .fetch("items")
  .fetch("renovation_summary_inline")
  .fetch("displayValueNormalization")
normalization.merge!(
  "rule" => "gracevista_renovation_summary_inline_v3",
  "source" =>
    "canonical property_type without its optional 物件 suffix, completion_date, and is_it_done joined with U+001F",
  "inputPattern" =>
    "^([^\\r\\n\\u001f]+?)(?:\\r\\n|\\r|\\n)?(物件)?\\u001f([^\\r\\n\\u001f]+)\\u001f([^\\r\\n\\u001f]+)$",
  "replacement" => "$1 〈$3$4〉",
)
life_name = policy.fetch("items").fetch("life_information_name")
life_distance = policy.fetch("items").fetch("life_information_distance")
life_name.merge!(
  "verticalAlign" => "TOP",
  "maxLines" => 5,
  "maxInputLines" => 5,
  "allowWrap" => false,
  "sharedFontGroup" => "life_information",
  "sharedFontPriority" => 0,
  "preserveSharedFontMemberPlacement" => true,
  "preserveSourceFramePlacement" => true,
)
life_distance.merge!(
  "verticalAlign" => "TOP",
  "maxLines" => 5,
  "maxInputLines" => 5,
  "allowWrap" => false,
  "sharedFontGroup" => "life_information",
  "sharedFontPriority" => 0,
  "preserveSharedFontMemberPlacement" => true,
  "preserveSourceFramePlacement" => true,
)
write_json(policy_path, policy)

SOURCE_FILES.grep(/\.json\z/).each do |name|
  next if %w[manifest.json provenance.json source_repair_contract.json].include?(name)

  update_version(TARGET_DIR.join(name), VERSION)
end

candidate_sha = sha256(OUTPUT_AI)
repair_path = TARGET_DIR.join("source_repair_contract.json")
repair = read_json(repair_path)
repair["version"] = VERSION
repair["status"] = "executed_saved_closed_and_reopened"
repair["immediatePredecessor"] = {
  "version" => SOURCE_VERSION,
  "sha256" => SOURCE_AI_SHA,
  "releaseState" => "STATIC_PASS_VM_PENDING",
}
repair["repair"] = {
  "script" => "../../../scripts/#{JSX_PATH.basename}",
  "changeScope" => [
    "restore room_name to the original GraceVista source position",
    "restore point1 through point3 logical widths from the original GraceVista design",
    "make life_information_name semibold and restore exact alternating row rhythm",
    "preserve embedded equipment library, slots, output, and fixed frame",
  ],
  "sourcePositions" => {
    "room_name" => {"x" => 83.442, "y" => -248.252},
    "life_information_name" => {"x" => 561.127, "y" => -151.091},
    "life_information_distance" => {"x" => 584.087, "y" => -162.427},
  },
  "logicalBounds" => POINT_BOUNDS.transform_values do |bounds|
    bounds.merge(
      "width" => bounds.fetch("right") - bounds.fetch("left"),
      "height" => bounds.fetch("top") - bounds.fetch("bottom"),
    )
  end,
  "textFrameStyles" => {
    "life_information_name" => {
      "postScriptName" => "GenWanMin2JP-SB",
      "leading" => 22.672,
    },
    "life_information_distance" => {
      "postScriptName" => "GenWanMin2JP-R",
      "leading" => 22.672,
    },
  },
  "lifeInformation" => {"rowOffsetPt" => 11.336},
  "equipmentContractPreserved" => true,
  "saveCount" => 1,
  "closedAfterSave" => true,
  "reopenedForVerification" => true,
}
repair["sourceCandidate"] = {
  "path" => "base_templete.ai",
  "sha256" => candidate_sha,
  "status" => "saved_closed_and_reopened",
}
repair["runtime"] = {
  "inheritedCommit" => repair.dig("runtime", "commit") || "9f9f7fb8c70b0dad42f0f76d0e24f9006d6b91f7",
  "changed" => false,
  "commonApiChanged" => false,
  "workerChanged" => false,
  "illustratorRuntimeChanged" => false,
}
repair["releaseReady"] = false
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
  "mode" => "illustrator-template-local-layout-repair-successor",
  "sourceSaved" => false,
  "candidateSaveCountForThisVersion" => 1,
  "reopened" => true,
  "canonicalMeaningChanged" => false,
  "sharedRuntimeChanged" => false,
  "commonApiChanged" => false,
  "workerChanged" => false,
  "databaseChanged" => false,
  "demoStandardChanged" => false,
  "existingAiChanged" => false,
}
provenance["immediatePredecessor"] = {
  "version" => SOURCE_VERSION,
  "sha256" => SOURCE_AI_SHA,
  "releaseState" => "STATIC_PASS_VM_PENDING",
}
provenance["scope"]["windowsVmUsed"] = false
provenance["scope"]["uploadPerformed"] = false
provenance["scope"]["activationPerformed"] = false
provenance["localValidation"] = {
  "status" => "pending",
  "gate1" => "pending",
  "gate2" => "pending",
  "gate3" => "pending",
  "sellingPointsVisual" => "pending",
  "equipmentVisual" => "pending",
}
provenance["releaseState"] = "LOCAL_GATE_PENDING"
provenance["releaseReady"] = false
write_json(provenance_path, provenance)

TARGET_DIR.join("release-notes.md").write(<<~MARKDOWN)
  # gracevista-3 #{VERSION}

  状態: LOCAL GATE PENDING / RELEASE BLOCKED

  - 写真下の「南東向き」等を表示する`point1`〜`point3`は、元GraceVistaの枠幅を維持しながら中央配置・同一フォントサイズにしました。
  - 各おすすめポイントの先頭の中黒をテンプレート側で保証します。
  - 物件名は元のGraceVista AIと同じ縦組み位置を固定し、正規の2行入力を許容します。
  - リノベーション帯は元デザインに合わせて「物件」を表示から省き、文字サイズを確保します。
  - Life Informationは施設名を太字にし、施設名と距離の行間・半行オフセットを揃えました。
  - 埋込済み改修設備のlibrary / slots / output / fixed frameは維持しています。
  - 共通API、Worker、Illustrator runtime、DB、`demo-standard`は変更していません。
  - Local Gate、Windows VM Gate、アップロード、DB参照変更、activate、pushは未実施です。
MARKDOWN

manifest_path = TARGET_DIR.join("manifest.json")
manifest = read_json(manifest_path)
manifest["version"] = VERSION
manifest["sourceVersion"] = "gracevista-3/#{SOURCE_VERSION}@#{SOURCE_AI_SHA}"
manifest["sourceCommit"] = nil
manifest["sourceAssetProvenance"] = {
  "sourceAi" => "templates/gracevista-3/#{SOURCE_VERSION}/base_templete.ai",
  "sourceAiSha256" => SOURCE_AI_SHA,
  "copyMode" => "immutable-illustrator-template-local-layout-repair-successor",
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
  "the corrected selling-points strip has not passed local visual review",
  "the equipment output has not passed same-version local visual review",
  "DEV Windows VM and user visual approval have not run",
]
manifest["allowedNextStep"] =
  "run local Gate1 through Gate3 and visual comparison; do not upload, activate, push, or update golden"
manifest["validation"] = {
  "gate1LocalIllustrator" => "pending",
  "gate2ActualAdapter" => "pending",
  "gate3ProcessFreshCases" => 0,
  "sellingPointsVisual" => "pending",
  "equipmentVisual" => "pending",
  "windowsVmIllustrator" => "pending",
  "normal03StrictRegression" => "not_required_template_local_change",
  "gracevista01StrictRegression" => "not_required_template_local_change",
  "demoStandardLegacyRegression" => "not_required_template_local_change",
}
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
  "sharedRuntimeChanged" => false,
  "databaseChanged" => false,
  "demoStandardChanged" => false,
)
