# frozen_string_literal: true

# 2026.08.12.14を正本として、写真・間取りの実行時配置先と生成開始レイヤーを編集可能にする。

require "digest"
require "fileutils"
require "json"
require "open3"
require "pathname"

ROOT = Pathname(__dir__).parent
TEMPLATE_ID = "gracevista-3"
SOURCE_VERSION = "2026.08.12.14"
VERSION = "2026.08.12.18"
SOURCE = ROOT.join("templates", TEMPLATE_ID, SOURCE_VERSION)
TARGET = ROOT.join("templates", TEMPLATE_ID, VERSION)
WORK = ROOT.join("work", "#{TEMPLATE_ID}-#{VERSION}-candidate")
INPUT_COPY = WORK.join("authoring/input/2026.08.12.14-copy.ai")
CONFIG = WORK.join("authoring/runtime-writable.config.json")
REPORT = WORK.join("evidence/authoring/runtime-writable-report.json")
JSX = ROOT.join(
  "scripts/20260812232100_make_gracevista_03_v2026081215_runtime_writable.jsx",
)
RUNTIME_COMMIT = "ef16f5be6364b99e034e8ac9c6bcc10ab1844b56"
RUNTIME_JSX_SHA256 =
  "4ae6d51a345d00c3b2abd163cdda3c7885707945b9d7bce20002d0f25878977e"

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

def illustrator_document_count
  stdout, stderr, status = Open3.capture3(
    "osascript",
    "-e",
    'tell application id "com.adobe.illustrator" to return count documents',
  )
  raise "Illustrator document snapshot failed: #{stderr}" unless status.success?

  Integer(stdout.strip)
end

def run_illustrator(jsx_path, config_path)
  escape = ->(value) { value.to_s.gsub("\\", "\\\\").gsub('"', '\\"') }
  apple_script = <<~APPLESCRIPT
    with timeout of 900 seconds
      tell application id "com.adobe.illustrator" to do javascript \
        (POSIX file "#{escape.call(jsx_path.expand_path)}") with arguments {"#{escape.call(config_path.expand_path)}"}
    end timeout
  APPLESCRIPT
  stdout, stderr, status = Open3.capture3("osascript", "-e", apple_script)
  return stdout if status.success?

  raise "Illustrator authoring failed: #{[stdout, stderr].join("\n")}"
end

def render_ai(path, output_prefix)
  stdout, stderr, status = Open3.capture3(
    "pdftoppm", "-f", "1", "-singlefile", "-png", "-r", "150",
    path.to_s, output_prefix.to_s,
  )
  raise "AI render failed: #{[stdout, stderr].join("\n")}" unless status.success?

  Pathname("#{output_prefix}.png")
end

def raster_ae(before_path, after_path)
  _stdout, stderr, status = Open3.capture3(
    "compare", "-metric", "AE", before_path.to_s, after_path.to_s, "null:",
  )
  raise "visual compare failed: #{stderr}" unless status.success? || status.exitstatus == 1

  stderr[/\((\d+)\)/, 1]&.to_i || Integer(stderr.strip)
end

abort("source bundle is missing") unless SOURCE.directory?
abort("runtime-writable JSX is missing") unless JSX.file?
abort("target already exists: #{TARGET}") if TARGET.exist?
abort("work directory already exists: #{WORK}") if WORK.exist?
abort("Illustrator has open user documents") unless illustrator_document_count.zero?

source_manifest = read_json(SOURCE.join("manifest.json"))
source_ai_sha256 = source_manifest.dig("files", "base_templete.ai")
abort("source AI SHA mismatch") unless
  sha256(SOURCE.join("base_templete.ai")) == source_ai_sha256

FileUtils.mkdir_p(INPUT_COPY.dirname)
FileUtils.cp(SOURCE.join("base_templete.ai"), INPUT_COPY, preserve: true)
FileUtils.mkdir_p(TARGET)
write_json(
  CONFIG,
  {
    "inputAi" => INPUT_COPY.to_s,
    "outputAi" => TARGET.join("base_templete.ai").to_s,
    "reportJson" => REPORT.to_s,
  },
)
run_illustrator(JSX, CONFIG)
report = read_json(REPORT)
abort("runtime-writable authoring failed") unless report.fetch("status") == "pass"
abort("Illustrator document leak") unless illustrator_document_count.zero?
abort("source AI changed") unless
  sha256(SOURCE.join("base_templete.ai")) == source_ai_sha256
abort("temporary source copy changed") unless sha256(INPUT_COPY) == source_ai_sha256

photo_slot = report.fetch("photoSlot")
plan_destination = report.fetch("planDestination")
abort("photo group remains locked") if photo_slot.fetch("locked")
abort("photo placeholder remains locked") if photo_slot.fetch("placeholderLocked")
abort("photo clip remains locked") if photo_slot.fetch("clipLocked")
abort("plan destination remains locked") if plan_destination.fetch("locked")
abort("plan destination is hidden") unless plan_destination.fetch("visible")
abort("plan destination is non-printing") unless plan_destination.fetch("printable")
abort("runtime active layer is not writable") unless
  report.fetch("activeLayer") == "__runtime_placement__"

source_files = source_manifest.fetch("files").keys +
  source_manifest.fetch("sidecarFiles").keys
source_files.reject { |name| name == "base_templete.ai" }.each do |name|
  FileUtils.cp(SOURCE.join(name), TARGET.join(name), preserve: true)
end

text_policy = read_json(TARGET.join("text_layout_policy.config.json"))
text_policy.fetch("items").each_value do |item|
  item["recoverSourceFrameByContract"] = false
end
write_json(TARGET.join("text_layout_policy.config.json"), text_policy)

%w[
  canonical_render_contract.json
  fixed_equipment_layer_contract.json
  gate1.config.json
  image_layer_contract.json
  source_reference_contract.json
  source_repair_contract.json
].each do |name|
  payload = read_json(TARGET.join(name))
  payload["version"] = VERSION if payload.key?("version")
  write_json(TARGET.join(name), payload)
end

visual_directory = WORK.join("evidence/authoring/visual")
FileUtils.mkdir_p(visual_directory)
source_png = render_ai(SOURCE.join("base_templete.ai"), visual_directory.join("source-14"))
candidate_png = render_ai(TARGET.join("base_templete.ai"), visual_directory.join("candidate-15"))
source_raster_ae = raster_ae(source_png, candidate_png)

runtime_writable_contract = {
  "schemaVersion" => 1,
  "templateId" => TEMPLATE_ID,
  "version" => VERSION,
  "sourceVersion" => SOURCE_VERSION,
  "photoSlot" => photo_slot,
  "planDestination" => plan_destination,
  "activeLayer" => report.fetch("activeLayer"),
  "sourceVisualRasterAe150Dpi" => source_raster_ae,
  "contractSourceRefreshRequired" => false,
  "sharedRuntimeChanged" => false,
  "databaseSchemaChanged" => false,
}
write_json(TARGET.join("runtime_writable_contract.json"), runtime_writable_contract)

release_notes = <<~MARKDOWN
  # gracevista-3 #{VERSION}

  状態: LOCAL GATE PENDING / DEV GATE PENDING / RELEASE BLOCKED

  - #{SOURCE_VERSION}の文字・固定設備・元AIレイアウトを保持します。
  - DEV Windows VMで判明した写真差替先と間取り配置先のロックを解除し、空の編集可能な実行用レイヤーから画像生成を開始します。
  - 一意な名前付き文字枠を直接解決し、不要な文字ソース再読込をテンプレート設定で無効化します。
  - 共通API、Worker、Illustrator runtime、DBスキーマ、既存versionは変更しません。
  - ローカル実物件検証、DEV Blob/DB stage、VM Gate、ユーザー同一version承認までは有効化しません。
MARKDOWN
TARGET.join("release-notes.md").write(release_notes)

provenance = read_json(TARGET.join("provenance.json"))
provenance["version"] = VERSION
provenance["sourceCandidate"] = {
  "relativePath" => "templates/#{TEMPLATE_ID}/#{VERSION}/base_templete.ai",
  "sha256" => sha256(TARGET.join("base_templete.ai")),
  "sizeBytes" => TARGET.join("base_templete.ai").size,
  "status" => "authored_once_reopened",
}
provenance["conversion"] = provenance.fetch("conversion").merge(
  "mode" => "template-runtime-target-unlock-successor",
  "candidateSaveCountForThisVersion" => 1,
  "sharedRuntimeChanged" => false,
  "commonApiChanged" => false,
  "databaseSchemaChanged" => false,
  "existingAiChanged" => false,
)
provenance["generator"]["startingCommit"] =
  `git -C #{ROOT} rev-parse HEAD`.strip
provenance["generator"]["sourceCommit"] = nil
provenance["scope"] = provenance.fetch("scope").merge(
  "windowsVmUsed" => true,
  "uploadPerformed" => false,
  "activationPerformed" => false,
  "pushPerformed" => false,
)
provenance["releaseReady"] = false
provenance["releaseState"] = "LOCAL_GATE_PENDING"
provenance["localValidation"] = provenance.fetch("localValidation").merge(
  "status" => "LOCAL_GATE_PENDING",
  "runtimeWritableTargets" => "pass",
  "sourceVisualRasterAe150Dpi" => source_raster_ae,
  "apiEquivalentProperties" => "pending",
)
write_json(TARGET.join("provenance.json"), provenance)

files = %w[
  base_templete.ai
  text_layout_policy.config.json
  image_replace.config.json
  thumbnail.jpg
].to_h { |name| [name, sha256(TARGET.join(name))] }
sidecar_names = %w[
  canonical_render_contract.json
  fixed_equipment_layer_contract.json
  gate1.config.json
  image_layer_contract.json
  provenance.json
  release-notes.md
  runtime_writable_contract.json
  source_reference_contract.json
  source_repair_contract.json
]
sidecar_files = sidecar_names.to_h { |name| [name, sha256(TARGET.join(name))] }
manifest = source_manifest.merge(
  "version" => VERSION,
  "sourceVersion" => SOURCE_VERSION,
  "sourceCommit" => nil,
  "runtimeCommit" => RUNTIME_COMMIT,
  "runtimeJsxSha256" => RUNTIME_JSX_SHA256,
  "files" => files,
  "sidecarFiles" => sidecar_files,
  "releaseEligibility" => false,
  "releaseReady" => false,
  "releaseApproved" => false,
  "userVisualReviewApproved" => false,
  "activationPerformed" => false,
  "vmValidationStatus" => "pending",
  "releaseState" => "LOCAL_GATE_PENDING",
  "knownGateFailures" => [
    "local derived and actual visual gates have not completed",
    "DEV Windows VM gate has not passed for this successor",
    "same-version user visual approval has not been requested",
    "sourceCommit remains pending until the first local source commit",
  ],
  "allowedNextStep" =>
    "run local target visual gates, then stage a new immutable DEV release unit; do not activate or push",
  "validation" => source_manifest.fetch("validation").merge(
    "runtimeWritableTargets" => "pass",
    "sourceVisualRasterAe150Dpi" => source_raster_ae,
    "apiEquivalentProperties" => "pending",
    "windowsVmIllustrator" => "pending",
  ),
  "conversion" => {
    "sharedRuntimeChanged" => false,
    "commonApiChanged" => false,
    "databaseSchemaChanged" => false,
  },
)
write_json(TARGET.join("manifest.json"), manifest)

puts JSON.pretty_generate(
  "status" => "pass",
  "version" => VERSION,
  "candidateAiSha256" => sha256(TARGET.join("base_templete.ai")),
  "sourceVisualRasterAe150Dpi" => source_raster_ae,
  "runtimeWritableContract" => runtime_writable_contract,
)
