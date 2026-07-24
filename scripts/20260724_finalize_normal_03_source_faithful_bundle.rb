#!/usr/bin/env ruby
# frozen_string_literal: true

# ローカルIllustratorでsource-faithful化したnormal-03 candidateの
# 派生JSONとprovenanceを、既存bundleを上書きしない作業ディレクトリ内で再生成する。

require "digest"
require "json"

ROOT = File.expand_path("..", __dir__)
RESIDENTIAL_ROOT = File.expand_path("../residential-flyer", ROOT)
require File.join(RESIDENTIAL_ROOT, "scripts/vm_test/lib/template_asset_builder")

WORK_ROOT = File.join(ROOT, "work/normal-03-2026.07.24.1-dev-candidate")
BUNDLE_DIR = File.join(WORK_ROOT, "bundle-v4-source-faithful")
PREDECESSOR_DIR = File.join(
  RESIDENTIAL_ROOT,
  "storage/blob-assets/templates/normal-03-v1-2026.07.22.3",
)

EXPECTED_BOUND_NAMES = %w[
  completion_date_and_is_it_done
  detail
  life_information_distance
  life_information_name
  point1
  point2_point3_display
  price
  property_type
  property_version
  room_name
  room_size
  room_type
  route_display
  station_name
  walking_time
].sort.freeze

def read_json(path)
  JSON.parse(File.read(path))
end

def write_json(path, payload)
  File.write(path, JSON.pretty_generate(payload) + "\n")
end

def sha256(path)
  Digest::SHA256.file(path).hexdigest
end

required_files = %w[
  adjusted_text_bounds.json
  base_templete.ai
  base_templete_text_frame_metadata.json
  base_text_bounds.json
  canonical_render_contract.json
  equipment_slot_contract.json
  fixed_raster_contract.json
  image_layer_contract.json
  image_replace.config.json
  property_version_slot_contract.json
  text_layout_policy.config.json
  thumbnail.jpg
]
required_files.each do |relative_path|
  path = File.join(BUNDLE_DIR, relative_path)
  abort("missing bundle file: #{path}") unless File.file?(path)
end

predecessor_adjusted_path = File.join(PREDECESSOR_DIR, "adjusted_text_bounds.json")
abort("missing predecessor adjusted bounds: #{predecessor_adjusted_path}") unless
  File.file?(predecessor_adjusted_path)

exported_text_bounds = read_json(File.join(BUNDLE_DIR, "base_text_bounds.json"))
exported_metadata = read_json(
  File.join(BUNDLE_DIR, "base_templete_text_frame_metadata.json"),
)
layout_policy = read_json(File.join(BUNDLE_DIR, "text_layout_policy.config.json"))
predecessor_adjusted = read_json(predecessor_adjusted_path)

actual_bound_names = exported_text_bounds
  .fetch("textBounds")
  .map { |entry| entry.fetch("name") }
  .sort
unless actual_bound_names == EXPECTED_BOUND_NAMES
  abort(
    "source-faithful text bounds mismatch:\n" \
    "expected=#{EXPECTED_BOUND_NAMES.inspect}\n" \
    "actual=#{actual_bound_names.inspect}",
  )
end

adjusted = TemplateAssetBuilder.merge_exported_text_bounds(
  exported_text_bounds:,
  existing_adjusted_text_bounds: predecessor_adjusted,
  layout_policy_config: layout_policy,
)
adjusted["equipmentIconLayoutProfile"] = read_json(
  File.join(BUNDLE_DIR, "equipment_slot_contract.json"),
)
adjusted["propertyVersionOutlineContract"] = read_json(
  File.join(BUNDLE_DIR, "property_version_slot_contract.json"),
)
adjusted["canonicalRenderContract"] = read_json(
  File.join(BUNDLE_DIR, "canonical_render_contract.json"),
)
write_json(File.join(BUNDLE_DIR, "adjusted_text_bounds.json"), adjusted)

exporter_provenance = {
  "schemaVersion" => 1,
  "executionEnvironment" => "local-macos-illustrator",
  "illustratorVersion" => "30.4.0",
  "exportTextBoundsSource" => "scripts/export_text_bounds.jsx",
  "exportTextBoundsSha256" => sha256(File.join(ROOT, "scripts/export_text_bounds.jsx")),
  "exportTextFrameMetadataSource" => "scripts/export_text_frame_metadata.jsx",
  "exportTextFrameMetadataSha256" => sha256(
    File.join(ROOT, "scripts/export_text_frame_metadata.jsx"),
  ),
  "sourceAiSha256" => sha256(File.join(BUNDLE_DIR, "base_templete.ai")),
  "openDocumentCountAfterExport" => 0,
}
write_json(File.join(BUNDLE_DIR, "exporter-provenance.json"), exporter_provenance)

inspection = TemplateAssetBuilder.build_static_inspection(
  exported_text_bounds: adjusted,
  exported_metadata:,
  exporter_provenance:,
)
image_layer_contract = read_json(File.join(BUNDLE_DIR, "image_layer_contract.json"))
physical_text_frames = adjusted
  .fetch("canonicalRenderContract")
  .fetch("physicalRenderTargets")
  .fetch("textFrames")
inspection["photoSlots"] = image_layer_contract.fetch("slots").map do |slot|
  slot.fetch("key")
end.sort
inspection["textFrames"] = inspection.fetch("textFrames").select do |entry|
  physical_text_frames.include?(entry.fetch("targetName"))
end
write_json(File.join(BUNDLE_DIR, "inspection.json"), inspection)

write_json(
  File.join(BUNDLE_DIR, "export-text-bounds.config.json"),
  {
    "inputAi" => "./base_templete.ai",
    "outputJson" => "./base_text_bounds.json",
    "layoutPolicyJson" => "./text_layout_policy.config.json",
    "targetLayer" => "__text_bounds_debug__",
    "requireName" => true,
    "closeDocumentAfterExport" => true,
    "quitAppAtEnd" => false,
    "logFile" => "./export-text-bounds.log",
  },
)
write_json(
  File.join(BUNDLE_DIR, "export-text-frame-metadata.config.json"),
  {
    "inputAi" => "./base_templete.ai",
    "outputJson" => "./base_templete_text_frame_metadata.json",
    "includeContents" => true,
    "includeCharacterSizeList" => true,
    "includeCharacterColorList" => true,
    "closeDocumentAfterExport" => true,
    "quitAppAtEnd" => false,
    "logFile" => "./export-text-frame-metadata.log",
  },
)

File.write(
  File.join(BUNDLE_DIR, "release-notes.md"),
  <<~MARKDOWN,
    # normal-03-v1 2026.07.24.1 source-faithful candidate

    `normal-03-v1` の既存DEV登録を上書きせず、新しい不変candidateとして作成した。

    - `point2` と任意の `point3` を `point2_point3_display` へ `join_nonempty` する。
    - `point3` が空のときは区切り記号も出さず、両方が空なら物理枠をclearする。
    - 元ネタの文字runと配置を保つため、完了日と完了表示を
      `completion_date_and_is_it_done`、鉄道と路線を `route_display` へ結合する。
    - `walking_time` と `room_size` は数値だけを差し替え、固定接尾辞をoutline化してcleanup対象外に置く。
    - 写真4枠はclipped groupと固定キャプションを分離し、元画像全体を保持する。
    - 改修済み設備はembedded library / slot / outputの3境界で管理する。
    - `pipe_update`（配管更新）を交換済み設備の対応項目に含める。
    - debug、property-version library/slot、equipment library/slotは非表示・非印刷。
    - sourceとの300dpi差分は、正規化RMSEが0.0249849から0.0196773へ、
      12%閾値の白pixel数が38,041から18,224へ減少した。
    - local Illustratorのクリーン起動では、point3あり・なし・point2/point3両方なしの
      3fixtureが、写真4枚、plan、property version、設備13点を含めて成功した。
    - 同じIllustratorプロセスの連続ジョブでは、共通runtimeのcanonical source registryが
      別targetで0件になる不安定性を再現した。DEV受入前の共通runtime課題として保留する。
    - 共通API、Worker、Illustrator runtimeは変更していない。

    このbundleはローカルIllustratorのstatic/export検証済みである。
    DEV登録、DEV E2E、人間の最終目視承認は別Gateとする。
  MARKDOWN
)

write_json(
  File.join(BUNDLE_DIR, "provenance.json"),
  {
    "schemaVersion" => 1,
    "templateId" => "normal-03-v1",
    "version" => "2026.07.24.1",
    "sourceAi" =>
      "work/normal-03-2026.07.24.1-dev-candidate/input/base_templete-current.ai",
    "sourceAiSha256" => sha256(
      File.join(WORK_ROOT, "input/base_templete-current.ai"),
    ),
    "candidateAiSha256" => sha256(File.join(BUNDLE_DIR, "base_templete.ai")),
    "authoringScripts" => [
      "scripts/20260724_patch_normal_03_optional_point3.jsx",
      "scripts/20260724_patch_normal_03_source_faithful_text_contract.jsx",
      "scripts/20260724_outline_normal_03_static_walk_suffix.jsx",
    ],
    "authoringReports" => [
      "evidence/patch-optional-point3-v2.json",
      "evidence/patch-source-faithful-text.json",
      "evidence/outline-static-walk-suffix.json",
    ],
    "strictAudit" => "evidence/strict-source-faithful.json",
    "sourceVisualDiff" =>
      "evidence/base-vs-source-current/source-vs-v4-white-diff-12pct.png",
    "localRuntimeReport" =>
      "evidence/source-faithful-local-runtime/report.md",
    "predecessorRuntimeBundle" =>
      "residential-flyer/storage/blob-assets/templates/normal-03-v1-2026.07.22.3",
    "commonRuntimeChanged" => false,
  },
)

puts "source-faithful bundle finalized: #{BUNDLE_DIR}"
puts "base AI SHA-256: #{sha256(File.join(BUNDLE_DIR, "base_templete.ai"))}"
puts "text bounds: #{adjusted.fetch("textBounds").length}"
puts "display keys: #{adjusted.fetch("displayTextMap").keys.sort.join(",")}"
