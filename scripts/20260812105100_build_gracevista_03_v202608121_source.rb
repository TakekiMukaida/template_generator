#!/usr/bin/env ruby
# frozen_string_literal: true

# 視覚評価済みAIを正本に、gracevista-3 2026.08.12.1 source bundleを一度だけ作る。

require "digest"
require "fileutils"
require "json"
require "open3"
require "pathname"

ROOT = Pathname(__dir__).parent
VERSION = "2026.08.12.1"
RUNTIME_COMMIT = "5f24908af4e880daa34ef68394162667e2fd3624"
RUNTIME_JSX_SHA256 =
  "4ae6d51a345d00c3b2abd163cdda3c7885707945b9d7bce20002d0f25878977e"
INPUT_AI = Pathname(
  ENV.fetch("GRACEVISTA_03_V202608121_INPUT_AI"),
).expand_path
INPUT_AI_SHA256 =
  "8a7c447f794ba68b7d83793703895c96785e11a1d2de181b4495d1a9fbc9fe94"
REFERENCE_AI_SHA256 =
  "4ad4fb2b36382f5441256a30ed210d95192ab1c65736f07a312b105aa77bd0c7"
REFERENCE_AI = Pathname(
  ENV.fetch("GRACEVISTA_03_V202608121_REFERENCE_AI"),
).expand_path
PREDECESSOR = ROOT.join("templates/gracevista-3/2026.08.09.2")
TARGET = ROOT.join("templates/gracevista-3", VERSION)
WORK = ROOT.join("work/gracevista-3-#{VERSION}-candidate")
CONFIG = WORK.join("authoring/author.config.json")
REPORT = WORK.join("evidence/authoring/report.json")
JSX = ROOT.join("scripts/20260812105000_author_gracevista_03_v202608121.jsx")
SOURCE_FILES = %w[
  canonical_render_contract.json
  equipment_slot_contract.json
  fixed_equipment_layer_contract.json
  gate1.config.json
  image_layer_contract.json
  image_replace.config.json
  source_repair_contract.json
  thumbnail.jpg
].freeze
CANONICAL_NAMES = %w[
  point3
  point2
  point1
  life_information_name
  life_information_distance
  route_display
  station_name
  walking_time
  room_type
  room_size
  price
  detail
  renovation_summary_inline
  room_name
].freeze
LOGICAL_BOUNDS = {
  "point1" => {
    "left" => 120.0,
    "top" => -426.0,
    "right" => 250.0,
    "bottom" => -448.0,
  },
  "point2" => {
    "left" => 265.0,
    "top" => -426.0,
    "right" => 395.0,
    "bottom" => -448.0,
  },
  "point3" => {
    "left" => 410.0,
    "top" => -426.0,
    "right" => 540.0,
    "bottom" => -448.0,
  },
  "life_information_distance" => {
    "left" => 562.0,
    "top" => -156.0,
    "right" => 674.0,
    "bottom" => -280.75,
  },
  "detail" => {
    "left" => 119.429,
    "top" => -451.428,
    "right" => 535.532,
    "bottom" => -496.079,
  },
}.freeze
SOURCE_CHARACTER_TRANSFORMS = {
  "point1" => [100, 100, 0],
  "point2" => [100, 100, 0],
  "point3" => [100, 100, 0],
  "life_information_name" => [50, 50, 2.343],
  "life_information_distance" => [50, 50, 2.343],
  "route_display" => [100, 100, 0],
  "station_name" => [100, 100, 0],
  "walking_time" => [100, 100, 0],
  "room_type" => [82.15, 100, 0],
  "room_size" => [82.15, 100, 0],
  "price" => [77.317, 100, 0],
  "detail" => [100, 100, 0],
  "renovation_summary_inline" => [100, 100, 0],
  "room_name" => [100, 100, 0],
}.freeze

def sha256(path)
  Digest::SHA256.file(path).hexdigest
end

def read_json(path)
  JSON.parse(path.read)
end

def write_json(path, payload)
  FileUtils.mkdir_p(path.dirname)
  path.write("#{JSON.pretty_generate(payload)}\n")
end

def run_illustrator(jsx_path, config_path)
  apple_script = <<~APPLESCRIPT
    with timeout of 900 seconds
      tell application id "com.adobe.illustrator" to do javascript \
        (POSIX file "#{jsx_path}") with arguments {"#{config_path}"}
    end timeout
  APPLESCRIPT
  stdout, stderr, status = Open3.capture3("osascript", "-e", apple_script)
  return stdout if status.success?

  raise "Illustrator authoring failed: #{[stdout, stderr].join("\n")}"
end

def render_ai(path, output_prefix)
  stdout, stderr, status = Open3.capture3(
    "pdftoppm",
    "-f", "1",
    "-singlefile",
    "-png",
    "-r", "150",
    path.to_s,
    output_prefix.to_s,
  )
  raise "AI render failed: #{[stdout, stderr].join("\n")}" unless status.success?

  Pathname("#{output_prefix}.png")
end

def raster_ae(before_path, after_path)
  _stdout, stderr, status = Open3.capture3(
    "compare",
    "-metric", "AE",
    before_path.to_s,
    after_path.to_s,
    "null:",
  )
  raise "visual compare failed: #{stderr}" unless status.success? || status.exitstatus == 1

  stderr[/\((\d+)\)/, 1]&.to_i || Integer(stderr.strip)
end

def build_policy
  policy = read_json(PREDECESSOR.join("text_layout_policy.config.json"))
  defaults = policy.fetch("defaults")
  defaults["recoverSourceFrameByContract"] = true
  defaults["deferSourceFrameRemoval"] = false
  items = policy.fetch("items")
  deferred_names = %w[
    point1
    point2
    point3
    life_information_name
    life_information_distance
    room_type
    room_size
    price
  ]
  CANONICAL_NAMES.each do |name|
    item = items.fetch(name)
    item["recoverSourceFrameByContract"] = true
    item["deferSourceFrameRemoval"] = deferred_names.include?(name)
    horizontal_scale, vertical_scale, baseline_shift =
      SOURCE_CHARACTER_TRANSFORMS.fetch(name)
    item["sourceCharacterTransform"] = {
      "horizontalScale" => horizontal_scale,
      "verticalScale" => vertical_scale,
      "baselineShift" => baseline_shift,
    }
  end
  %w[life_information_name life_information_distance].each do |name|
    item = items.fetch(name)
    item.delete("sharedFontGroup")
    item.delete("sharedFontPriority")
    item.delete("preserveSharedFontMemberPlacement")
  end
  items.fetch("life_information_name")["linkedLineDecoration"] = {
    "name" => "life_information_bullets_fixed",
    "lineValue" => "■",
    "sourceContents" => "■\n■\n■\n■\n■",
    "sourceLayerPath" => "テキスト/life_information_bullets_fixed",
    "createFromTarget" => true,
    "targetOffsetX" => -4.82,
  }
  items.fetch("life_information_distance")["maxSize"] = 12.3
  {
    "point1" => 30,
    "point2" => 20,
    "point3" => 10,
  }.each do |name, priority|
    item = items.fetch(name)
    item["minSize"] = 7
    item["preserveSourceFramePlacement"] = false
    item["sharedFontGroup"] = "selling_points"
    item["sharedFontPriority"] = priority
    item["templateValuePattern"] = {
      "stripInputPrefixes" => ["・", "●", "■"],
      "prefix" => "・",
      "suffix" => "",
    }
    item.delete("sourceTextCover")
  end
  items.fetch("renovation_summary_inline")
    .fetch("displayValueNormalization")["replacement"] = "$1 〈$3$4〉"
  items.fetch("room_name")["maxLines"] = 2
  items.fetch("room_name")["sourceStyleOverride"] = {
    "baseFontSize" => 15.2,
    "leading" => 16.955,
    "orientation" => "TextOrientation.VERTICAL",
  }
  items.fetch("detail")["preserveSourceFramePlacement"] = true
  policy
end

abort("input AI SHA mismatch") unless INPUT_AI.file? && sha256(INPUT_AI) == INPUT_AI_SHA256
abort("reference AI SHA mismatch") unless
  REFERENCE_AI.file? && sha256(REFERENCE_AI) == REFERENCE_AI_SHA256
abort("predecessor is missing") unless PREDECESSOR.directory?
abort("target already exists: #{TARGET}") if TARGET.exist?
abort("authoring report already exists: #{REPORT}") if REPORT.exist?
abort("authoring JSX is missing") unless JSX.file?
SOURCE_FILES.each do |name|
  abort("predecessor source file is missing: #{name}") unless PREDECESSOR.join(name).file?
end

FileUtils.mkdir_p(TARGET)
SOURCE_FILES.each do |name|
  FileUtils.cp(PREDECESSOR.join(name), TARGET.join(name), preserve: true)
end
write_json(TARGET.join("text_layout_policy.config.json"), build_policy)
write_json(
  CONFIG,
  {
    "inputAi" => INPUT_AI.to_s,
    "outputAi" => TARGET.join("base_templete.ai").to_s,
    "reportJson" => REPORT.to_s,
    "canonicalNames" => CANONICAL_NAMES,
    "logicalBounds" => LOGICAL_BOUNDS,
  },
)
run_illustrator(JSX, CONFIG)
authoring_report = read_json(REPORT)
abort("authoring report failed") unless authoring_report.fetch("status") == "pass"
abort("Illustrator document leak") unless authoring_report.fetch("openDocumentsAfter").zero?

visual_directory = WORK.join("evidence/authoring/visual")
FileUtils.mkdir_p(visual_directory)
reference_png = render_ai(REFERENCE_AI, visual_directory.join("reference"))
candidate_png = render_ai(TARGET.join("base_templete.ai"), visual_directory.join("candidate"))
source_raster_ae = raster_ae(reference_png, candidate_png)
abort("source visual changed: AE=#{source_raster_ae}") unless source_raster_ae.zero?

thumbnail_png = render_ai(TARGET.join("base_templete.ai"), visual_directory.join("thumbnail-source"))
stdout, stderr, status = Open3.capture3(
  "convert",
  thumbnail_png.to_s,
  "-quality", "90",
  TARGET.join("thumbnail.jpg").to_s,
)
abort("thumbnail generation failed: #{[stdout, stderr].join("\n")}") unless status.success?

gate1 = read_json(TARGET.join("gate1.config.json"))
gate1["version"] = VERSION
gate1["releaseReady"] = false
write_json(TARGET.join("gate1.config.json"), gate1)

release_notes = <<~MARKDOWN
  # gracevista-3 #{VERSION}

  状態: LOCAL GATE PENDING / RELEASE BLOCKED

  - 実物件PDF 5件の視覚評価で確定した文字差し込み契約を、新しい不変versionへ固定します。
  - Life Informationは施設名を`GenWanMin2JP-SB`、距離を`GenWanMin2JP-R`で表示します。
  - 物件名は縦書き2行・15.2pt、訴求文は3等分列・共通サイズ・7pt下限です。
  - 再生成用の非印刷logical boundsを保持し、PDF-compatible streamの表示差は150dpi AE=0です。
  - runtime commitは`#{RUNTIME_COMMIT}`、runtime JSX SHA-256は`#{RUNTIME_JSX_SHA256}`です。
  - DBスキーマ、Alembic、PROD、goldenは変更しません。
  - DEV Blob/DB stage、Windows VM Gate、ユーザー同一version承認は未実施です。
MARKDOWN
TARGET.join("release-notes.md").write(release_notes)

provenance = read_json(PREDECESSOR.join("provenance.json"))
provenance["version"] = VERSION
provenance["sourceAssetProvenance"] = {
  "inputAi" => INPUT_AI.to_s,
  "inputAiSha256" => INPUT_AI_SHA256,
  "visualReferenceAi" => REFERENCE_AI.to_s,
  "visualReferenceAiSha256" => REFERENCE_AI_SHA256,
  "sourceVisualRasterAe150Dpi" => source_raster_ae,
}
provenance["sourceCandidate"] = {
  "relativePath" => "templates/gracevista-3/#{VERSION}/base_templete.ai",
  "sha256" => sha256(TARGET.join("base_templete.ai")),
  "sizeBytes" => TARGET.join("base_templete.ai").size,
  "status" => "authored_once_reopened_visual_ae_zero",
}
provenance["conversion"] = {
  "mode" => "visual-qa-text-contract-successor",
  "sourceSaved" => true,
  "candidateSaveCountForThisVersion" => 1,
  "reopened" => true,
  "canonicalMeaningChanged" => false,
  "sharedRuntimeChanged" => true,
  "commonApiChanged" => true,
  "databaseSchemaChanged" => false,
  "existingAiChanged" => false,
}
provenance["runtime"] = {
  "commit" => RUNTIME_COMMIT,
  "runtimeJsxSha256" => RUNTIME_JSX_SHA256,
  "changed" => true,
  "commonApiChanged" => true,
  "workerChanged" => false,
  "illustratorRuntimeChanged" => true,
}
provenance["generator"]["sourceCommit"] = nil
provenance["scope"]["windowsVmUsed"] = false
provenance["scope"]["uploadPerformed"] = false
provenance["scope"]["activationPerformed"] = false
provenance["localValidation"] = {
  "status" => "LOCAL_GATE_PENDING",
  "authoring" => "pass",
  "sourceVisualRasterAe150Dpi" => source_raster_ae,
  "apiEquivalentFiveProperties" => "pass",
  "apiEquivalentFivePropertiesWarnings" => 0,
}
provenance["releaseReady"] = false
provenance["releaseState"] = "LOCAL_GATE_PENDING"
write_json(TARGET.join("provenance.json"), provenance)

files = %w[
  base_templete.ai
  text_layout_policy.config.json
  image_replace.config.json
  thumbnail.jpg
].to_h { |name| [name, sha256(TARGET.join(name))] }
sidecar_files = %w[
  canonical_render_contract.json
  image_layer_contract.json
  fixed_equipment_layer_contract.json
  equipment_slot_contract.json
  gate1.config.json
  provenance.json
  release-notes.md
  source_repair_contract.json
].to_h { |name| [name, sha256(TARGET.join(name))] }
manifest = read_json(PREDECESSOR.join("manifest.json"))
manifest["version"] = VERSION
manifest["sourceVersion"] = "local-visual-candidate@#{REFERENCE_AI_SHA256}"
manifest["sourceCommit"] = nil
manifest["runtimeCommit"] = RUNTIME_COMMIT
manifest["runtimeJsxSha256"] = RUNTIME_JSX_SHA256
manifest["sourceAssetProvenance"] = {
  "sourceAi" => INPUT_AI.to_s,
  "sourceAiSha256" => INPUT_AI_SHA256,
  "copyMode" => "single-save-text-contract-successor",
}
manifest["files"] = files
manifest["sidecarFiles"] = sidecar_files
manifest["releaseEligibility"] = false
manifest["releaseReady"] = false
manifest["releaseApproved"] = false
manifest["userVisualReviewApproved"] = false
manifest["activationPerformed"] = false
manifest["vmValidationStatus"] = "pending"
manifest["releaseState"] = "LOCAL_GATE_PENDING"
manifest["knownGateFailures"] = [
  "local source build and generator visual Gate have not completed",
  "DEV Windows VM and strict/legacy regression have not run",
  "same-version user visual approval has not been requested",
  "sourceCommit remains pending until the first local source commit",
]
manifest["allowedNextStep"] =
  "build derived assets and run local target/strict/legacy visual gates; do not activate or push"
manifest["validation"] = {
  "authoring" => "pass",
  "sourceVisualRasterAe150Dpi" => source_raster_ae,
  "apiEquivalentFiveProperties" => "pass",
  "windowsVmIllustrator" => "pending",
  "normal03StrictRegression" => "pending_dev_gate",
  "demoStandardLegacyRegression" => "pending_dev_gate",
}
write_json(TARGET.join("manifest.json"), manifest)

puts JSON.pretty_generate(
  "status" => manifest.fetch("releaseState"),
  "version" => VERSION,
  "candidateAiSha256" => sha256(TARGET.join("base_templete.ai")),
  "sourceVisualRasterAe150Dpi" => source_raster_ae,
  "authoringReport" => REPORT.to_s,
)
