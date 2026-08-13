#!/usr/bin/env ruby
# frozen_string_literal: true

# 元GraceVistaの物理構造に合わせたimmutable successorを作る。

require "digest"
require "fileutils"
require "json"
require "open3"
require "pathname"
require_relative "../lib/residential_flyer_local"

ROOT = Pathname(__dir__).parent
SOURCE_VERSION = "2026.08.13.2"
VERSION = "2026.08.14.3"
SOURCE_AI_SHA =
  "37d2662f1416c9ac461a56b608bfebe1e4af08c36d16fd9a5541cd7cf91f4f12"
SOURCE_DIR = ROOT.join("templates", "gracevista-3", SOURCE_VERSION)
TARGET_DIR = ROOT.join("templates", "gracevista-3", VERSION)
INPUT_AI = SOURCE_DIR.join("base_templete.ai")
OUTPUT_AI = TARGET_DIR.join("base_templete.ai")
WORK_DIR = ROOT.join("work", "gracevista-3-#{VERSION}-candidate")
CONFIG_PATH = WORK_DIR.join("authoring", "repair-layout.config.json")
REPORT_PATH = WORK_DIR.join("evidence", "authoring", "repair-layout-report.json")
SUMMARY_PATH = WORK_DIR.join("evidence", "authoring", "summary.json")
JSX_PATH = ROOT.join(
  "scripts/20260813230500_repair_gracevista_03_v202608143_layout.jsx",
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
KANJI_DIGITS = {
  "0" => "○", "1" => "一", "2" => "二", "3" => "三", "4" => "四",
  "5" => "五", "6" => "六", "7" => "七", "8" => "八", "9" => "九",
  "０" => "○", "１" => "一", "２" => "二", "３" => "三", "４" => "四",
  "５" => "五", "６" => "六", "７" => "七", "８" => "八", "９" => "九",
}.freeze
ROOM_INPUT_PATTERN =
  "^\\s*(.+?)[\\s\\r\\n　]+([0-9０-９]+)号室\\s*$"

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

room_name_bounds = point_bounds(70.0, -240.0, 122.0, -356.0)
room_number_bounds = point_bounds(78.0, -368.0, 110.0, -486.0)
property_type_bounds = point_bounds(565.0, -18.0, 690.0, -45.0)
completion_bounds = point_bounds(686.0, -18.0, 828.0, -45.0)
life_name_bounds = point_bounds(556.0, -144.0, 666.0, -268.75)
life_distance_bounds = point_bounds(590.0, -156.0, 666.0, -280.75)
selling_point_bounds = {
  "point1" => point_bounds(120.0, -426.0, 250.0, -448.0),
  "point2" => point_bounds(265.0, -426.0, 395.0, -448.0),
  "point3" => point_bounds(410.0, -426.0, 540.0, -448.0),
}.freeze

FileUtils.mkdir_p(CONFIG_PATH.dirname)
FileUtils.mkdir_p(OUTPUT_AI.dirname)
write_json(
  CONFIG_PATH,
  {
    "inputAi" => INPUT_AI.to_s,
    "outputAi" => OUTPUT_AI.to_s,
    "reportJson" => REPORT_PATH.to_s,
    "roomName" => {
      "sourceText" => "コープ行徳",
      "position" => {"x" => 83.442, "y" => -248.252},
      "bounds" => room_name_bounds,
    },
    "roomNumber" => {
      "sourceText" => "四○六号室",
      "position" => {"x" => 83.442, "y" => -374.792},
      "bounds" => room_number_bounds,
    },
    "renovation" => {
      "propertyType" => {
        "sourceText" => "新規リノベーション",
        "position" => {"x" => 569.78, "y" => -23.725},
        "bounds" => property_type_bounds,
        "style" => {
          "postScriptName" => "KozMinPr6N-Medium",
          "size" => 11.803,
          "tracking" => 100,
          "baselineShift" => 0,
        },
      },
      "completion" => {
        "sourceText" => "〈令和8年3月10日完了〉",
        "position" => {"x" => 688.0, "y" => -27.959},
        "bounds" => completion_bounds,
        "style" => {
          "postScriptName" => "KozMinPr6N-Medium",
          "size" => 7.869,
          "tracking" => 100,
          "baselineShift" => 0.984,
        },
      },
    },
    "lifeInformation" => {
      "sourceNames" => [
        "■ 市川市立南行徳小学校",
        "■ 市川市立福栄中学校",
        "■ セブンイレブンかけまま店",
        "■ まいばすけっと欠真間2丁目店",
        "■ くすりの福太郎相之川店",
      ].join("\r"),
      "namePosition" => {"x" => 556.307, "y" => -151.091},
      "distancePosition" => {"x" => 590.0, "y" => -162.427},
      "nameBounds" => life_name_bounds,
      "distanceBounds" => life_distance_bounds,
      "nameStyle" => {
        "postScriptName" => "GenWanMin2JP-SB",
        "leading" => 22.672,
      },
      "distanceStyle" => {
        "postScriptName" => "GenWanMin2JP-R",
        "leading" => 22.672,
      },
    },
    "sellingPointBounds" => selling_point_bounds,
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

contract_path = TARGET_DIR.join("canonical_render_contract.json")
contract = read_json(contract_path)
text_targets = contract.dig("physicalRenderTargets", "textFrames")
text_targets.delete("renovation_summary_inline")
text_targets.insert(1, "room_number")
text_targets.insert(2, "property_type")
text_targets.insert(3, "completion_date_and_is_it_done")
contract.dig("physicalRenderTargets", "fixedDecorations")
  .delete("life_information_bullets_fixed")

canonical_bindings = contract.fetch("canonicalBindings")
canonical_bindings["room_name"] = {
  "kind" => "derived_input",
  "derivedTargets" => %w[room_name room_number],
}
canonical_bindings["property_type"] = {
  "kind" => "derived_input",
  "derivedTarget" => "property_type",
}
canonical_bindings["completion_date"] = {
  "kind" => "derived_input",
  "derivedTarget" => "completion_date_and_is_it_done",
}
canonical_bindings["is_it_done"] = {
  "kind" => "derived_input",
  "derivedTarget" => "completion_date_and_is_it_done",
}
canonical_bindings["property_version"] = {
  "kind" => "non_rendered_control",
  "renderBehavior" => "omit",
}
canonical_bindings["life_information_name"] = {
  "kind" => "derived_input",
  "derivedTarget" => "life_information_name",
}

derived_bindings = contract.fetch("derivedBindings")
derived_bindings.delete("renovation_summary_inline")
derived_bindings["room_name"] = {
  "kind" => "text_frame",
  "sources" => ["room_name"],
  "target" => "room_name",
  "bounds" => "room_name",
  "operation" => "join_nonempty",
  "separator" => "",
  "consumeSources" => true,
  "displayValueTransform" => {
    "operation" => "regex_capture_balanced_lines",
    "inputPattern" => ROOM_INPUT_PATTERN,
    "captureGroup" => 1,
    "maximumLineLength" => 7,
    "maximumLines" => 2,
    "outputPattern" => "^[^\\r\\n]+(?:\\n[^\\r\\n]+)?$",
  },
}
derived_bindings["room_number"] = {
  "kind" => "text_frame",
  "sources" => ["room_name"],
  "target" => "room_number",
  "bounds" => "room_number",
  "operation" => "join_nonempty",
  "separator" => "",
  "consumeSources" => true,
  "displayValueTransform" => {
    "operation" => "regex_capture_character_map",
    "inputPattern" => ROOM_INPUT_PATTERN,
    "captureGroup" => 2,
    "characterMap" => KANJI_DIGITS,
    "suffix" => "号室",
    "outputPattern" => "^[○一二三四五六七八九]+号室$",
  },
}
derived_bindings["property_type"] = {
  "kind" => "text_frame",
  "sources" => ["property_type"],
  "target" => "property_type",
  "bounds" => "property_type",
  "operation" => "join_nonempty",
  "separator" => "",
  "consumeSources" => true,
}
derived_bindings["completion_date_and_is_it_done"] = {
  "kind" => "text_frame",
  "sources" => %w[completion_date is_it_done],
  "target" => "completion_date_and_is_it_done",
  "bounds" => "completion_date_and_is_it_done",
  "operation" => "join_nonempty",
  "separator" => "",
  "consumeSources" => true,
}
derived_bindings["life_information_name"] = {
  "kind" => "text_frame",
  "sources" => ["life_information_name"],
  "target" => "life_information_name",
  "bounds" => "life_information_name",
  "operation" => "join_nonempty",
  "separator" => "",
  "consumeSources" => true,
  "displayValueTransform" => {
    "operation" => "prefix_nonempty_lines",
    "prefix" => "■ ",
  },
}
write_json(contract_path, contract)

policy_path = TARGET_DIR.join("text_layout_policy.config.json")
policy = read_json(policy_path)
items = policy.fetch("items")
items.delete("renovation_summary_inline")
items["room_name"] = {
  "textType" => "POINTTEXT",
  "horizontalAlign" => "CENTER",
  "verticalAlign" => "TOP",
  "maxLines" => 2,
  "maxInputLines" => 2,
  "allowWrap" => false,
  "minSize" => 7,
  "reuseSourceFrame" => true,
  "preserveSourceFramePlacement" => true,
}
items["room_number"] = {
  "horizontalAlign" => "CENTER",
  "verticalAlign" => "TOP",
  "maxLines" => 1,
  "maxInputLines" => 1,
  "allowWrap" => false,
  "minSize" => 13,
  "preserveSourceFramePlacement" => true,
}
items["property_type"] = {
  "horizontalAlign" => "LEFT",
  "verticalAlign" => "TOP",
  "maxLines" => 1,
  "maxInputLines" => 2,
  "allowWrap" => false,
  "minSize" => 10.5,
  "preserveSourceFramePlacement" => true,
  "displayValueNormalization" => {
    "rule" => "gracevista_property_type_v1",
    "source" => "canonical property_type without its optional 物件 suffix",
    "inputPattern" => "^([^\\r\\n]+?)(?:\\r\\n|\\r|\\n)?(?:物件)?$",
    "replacement" => "$1",
    "normalizedPattern" => "^[^\\r\\n]+$",
  },
}
items["completion_date_and_is_it_done"] = {
  "horizontalAlign" => "LEFT",
  "verticalAlign" => "TOP",
  "maxLines" => 1,
  "maxInputLines" => 1,
  "allowWrap" => false,
  "minSize" => 6,
  "preserveSourceFramePlacement" => false,
  "displayValueNormalization" => {
    "rule" => "gracevista_completion_v1",
    "source" => "canonical completion_date and is_it_done joined with U+001F",
    "inputPattern" => "^([^\\r\\n\\u001f]+)\\u001f([^\\r\\n\\u001f]+)$",
    "replacement" => "〈$1$2〉",
    "normalizedPattern" => "^〈[^\\r\\n]+〉$",
  },
}
%w[life_information_name life_information_distance].each do |name|
  items.fetch(name).merge!(
    "horizontalAlign" => "LEFT",
    "verticalAlign" => "TOP",
    "maxLines" => 6,
    "maxInputLines" => 6,
    "allowWrap" => false,
    "sharedFontGroup" => "life_information",
    "sharedFontPriority" => 0,
    "preserveSharedFontMemberPlacement" => true,
    "preserveSourceFramePlacement" => true,
  )
end
write_json(policy_path, policy)

gate1_path = TARGET_DIR.join("gate1.config.json")
gate1 = read_json(gate1_path)
gate1["version"] = VERSION
gate1["textTargets"] = text_targets
gate1.fetch("fixedTextTargets").delete("life_information_bullets_fixed")
write_json(gate1_path, gate1)

%w[equipment_slot_contract.json fixed_equipment_layer_contract.json image_layer_contract.json image_replace.config.json].each do |name|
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
    "split the vertical building name and Japanese-numeral room number across the original separator",
    "split the renovation heading and completion note to preserve the original 11.803pt and 7.869pt hierarchy",
    "prefix each life-information name with a black square and left-align distances from x=590pt",
    "preserve embedded equipment library, slots, output, and fixed frame",
  ],
  "sourcePositions" => {
    "room_name" => {"x" => 83.442, "y" => -248.252},
    "room_number" => {"x" => 83.442, "y" => -374.792},
    "property_type" => {"x" => 569.78, "y" => -23.725},
    "completion_date_and_is_it_done" => {"x" => 688.0, "y" => -27.959},
    "life_information_name" => {"x" => 556.307, "y" => -151.091},
    "life_information_distance" => {"x" => 590.0, "y" => -162.427},
  },
  "separatorLine" => {"y" => -360.967, "strokeWidth" => 0.472},
  "logicalBounds" => {
    "room_name" => room_name_bounds,
    "room_number" => room_number_bounds,
    "property_type" => property_type_bounds,
    "completion_date_and_is_it_done" => completion_bounds,
    "life_information_name" => life_name_bounds,
    "life_information_distance" => life_distance_bounds,
  }.merge(selling_point_bounds),
  "textFrameStyles" => {
    "room_name" => {"postScriptName" => "GenWanMin2JP-M", "size" => 20.305},
    "room_number" => {"postScriptName" => "GenWanMin2JP-M", "size" => 20.305},
    "property_type" => {"postScriptName" => "KozMinPr6N-Medium", "size" => 11.803},
    "completion_date_and_is_it_done" => {"postScriptName" => "KozMinPr6N-Medium", "size" => 7.869},
    "life_information_name" => {"postScriptName" => "GenWanMin2JP-SB", "leading" => 22.672},
    "life_information_distance" => {"postScriptName" => "GenWanMin2JP-R", "leading" => 22.672},
  },
  "equipmentContractPreserved" => true,
  "saveCount" => 1,
  "closedAfterSave" => true,
  "reopenedForVerification" => true,
}
repair["mustPreserve"]["physicalNamedTextFrames"] = 16
repair["sourceCandidate"] = {
  "path" => "base_templete.ai",
  "sha256" => candidate_sha,
  "status" => "saved_closed_and_reopened",
}
repair["runtime"] = {
  "inheritedCommit" => "9f9f7fb8c70b0dad42f0f76d0e24f9006d6b91f7",
  "changed" => true,
  "commonApiChanged" => true,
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
  "mode" => "illustrator-template-layout-and-opt-in-display-transform-successor",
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
  "releaseState" => "STATIC_PASS_VM_PENDING",
}
provenance["scope"]["templateOnly"] = false
provenance["scope"]["windowsVmUsed"] = false
provenance["scope"]["uploadPerformed"] = false
provenance["scope"]["activationPerformed"] = false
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
write_json(provenance_path, provenance)

TARGET_DIR.join("release-notes.md").write(<<~MARKDOWN)
  # gracevista-3 #{VERSION}

  状態: LOCAL GATE PENDING / RELEASE BLOCKED

  - 縦組みの物件名と部屋番号を、元デザインの横線を挟む2つの物理TextFrameへ分離しました。
  - 部屋番号は、このテンプレートが明示したAPI表示変換で数字を`○一二三四五六七八九`へ置換します。
  - 「新規リノベーション」は11.803pt、完了日は7.869ptの元デザインの大小へ分離しました。
  - Life Informationは各施設名に`■ `を付け、距離をx=590ptから左揃えにしました。施設名のSBと22.672ptの行送りを維持します。
  - 埋込済み改修設備のlibrary / slots / output / fixed frameは維持しています。
  - 共通APIには宣言がある物理枠だけに働く表示変換を追加しました。Worker、Illustrator runtime、DBは変更していません。
  - Local Gate、`normal-03` / `demo-standard`回帰、Windows VM Gate、アップロード、DB参照変更、activate、pushは未実施です。
MARKDOWN

manifest_path = TARGET_DIR.join("manifest.json")
manifest = read_json(manifest_path)
manifest["version"] = VERSION
manifest["sourceVersion"] = "gracevista-3/#{SOURCE_VERSION}@#{SOURCE_AI_SHA}"
manifest["sourceCommit"] = nil
manifest["sourceAssetProvenance"] = {
  "sourceAi" => "templates/gracevista-3/#{SOURCE_VERSION}/base_templete.ai",
  "sourceAiSha256" => SOURCE_AI_SHA,
  "copyMode" => "immutable-illustrator-template-layout-and-opt-in-transform-successor",
}
manifest["contract"]["physicalNamedTextFrames"] = 16
manifest["releaseEligibility"] = false
manifest["releaseReady"] = false
manifest["releaseApproved"] = false
manifest["userVisualReviewApproved"] = false
manifest["activationPerformed"] = false
manifest["vmValidationStatus"] = "pending"
manifest["releaseState"] = "LOCAL_GATE_PENDING"
manifest["knownGateFailures"] = [
  "Gate1, Gate2, and Gate3 have not run for this successor",
  "normal-03 strict and demo-standard legacy regressions have not run after the common API change",
  "DEV Windows VM and user visual approval have not run",
]
manifest["allowedNextStep"] =
  "run local Gate1 through Gate3, visual comparison, and shared-API regressions; do not upload, activate, push, or update golden"
manifest["validation"] = {
  "gate1LocalIllustrator" => "pending",
  "gate2ActualAdapter" => "pending",
  "gate3ProcessFreshCases" => 0,
  "roomNameAndNumberVisual" => "pending",
  "renovationVisual" => "pending",
  "lifeInformationVisual" => "pending",
  "equipmentVisual" => "pending",
  "windowsVmIllustrator" => "pending",
  "normal03StrictRegression" => "pending",
  "demoStandardLegacyRegression" => "pending",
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
  "commonApiChanged" => true,
  "workerChanged" => false,
  "illustratorRuntimeChanged" => false,
  "databaseChanged" => false,
  "demoStandardChanged" => false,
)
