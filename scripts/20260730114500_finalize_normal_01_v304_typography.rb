#!/usr/bin/env ruby
# frozen_string_literal: true

# VMで修復したライブ文字AIからnormal-01 2026.07.30.4のimmutable候補を作る。

require "digest"
require "fileutils"
require "json"
require "pathname"

ROOT = Pathname(__dir__).parent
VERSION = "2026.07.30.4"
PREDECESSOR_VERSION = "2026.07.30.3"
PREDECESSOR_DIR = ROOT.join("templates", "normal-01", PREDECESSOR_VERSION)
CANDIDATE_DIR = ROOT.join("templates", "normal-01", VERSION)
WORK_DIR = ROOT.join("work", "normal-01-v304-20260730", "authoring")
REPAIRED_AI = WORK_DIR.join("base_templete.ai")
REPAIR_REPORT = WORK_DIR.join("property-type-typography-report.json")
REPAIR_SCRIPT =
  ROOT.join("scripts", "20260730113100_repair_normal_01_property_type_typography.jsx")
EXPECTED_PREDECESSOR_SHA256 =
  "2059d93817a9a82f7997015c885327532c65bbdaeb4fd623a1f23a05078a5f1e"
RUNTIME_COMMIT = "05eb8fbd07c93f6ed065a64f48a86d00daadef5b"
REFERENCE_BOUNDS = {
  "left" => 420.794,
  "top" => -155.978,
  "right" => 603.338,
  "bottom" => -171.912,
}.freeze
EDGE_TOLERANCE_PT = 0.1

def read_json(path)
  JSON.parse(path.read)
end

def write_json(path, payload)
  path.write("#{JSON.pretty_generate(payload)}\n")
end

def sha256(path)
  Digest::SHA256.file(path).hexdigest
end

def assert_near(actual, expected, tolerance, label)
  return if (Float(actual) - Float(expected)).abs <= tolerance

  abort("#{label} is out of tolerance: actual=#{actual}, expected=#{expected}")
end

abort("refusing to overwrite candidate: #{CANDIDATE_DIR}") if CANDIDATE_DIR.exist?
[
  PREDECESSOR_DIR,
  REPAIRED_AI,
  REPAIR_REPORT,
  REPAIR_SCRIPT,
].each do |path|
  abort("required input is missing: #{path}") unless path.exist?
end

predecessor_ai = PREDECESSOR_DIR.join("base_templete.ai")
abort("predecessor AI changed") unless
  sha256(predecessor_ai) == EXPECTED_PREDECESSOR_SHA256

report = read_json(REPAIR_REPORT)
abort("repair target is not a live TextFrame") unless
  report["typename"] == "TextFrame" &&
    report["kind"] == "TextType.POINTTEXT"
abort("repair text changed") unless
  report["contents"] == "新規リノベーション物件"
abort("repair opacity must be 100") unless report["opacity"] == 100
abort("repair font is not GenWanMin2JP-SB") unless
  report.dig("font", "postScriptName") == "GenWanMin2JP-SB"
abort("repair color changed") unless
  report.dig("fill", "spotName") == "C=65 M=70 Y=35 K=0" &&
    report.dig("fill", "tint") == 100
abort("repair horizontal scale changed") unless report["horizontalScale"] == 160
abort("repair vertical scale changed") unless report["verticalScale"] == 100
REFERENCE_BOUNDS.each do |edge, expected|
  assert_near(
    report.dig("visibleBounds", edge),
    expected,
    EDGE_TOLERANCE_PT,
    "property_type #{edge}",
  )
end

temporary_dir = Pathname("#{CANDIDATE_DIR}.tmp-#{Process.pid}")
abort("temporary candidate already exists: #{temporary_dir}") if temporary_dir.exist?
FileUtils.cp_r(PREDECESSOR_DIR, temporary_dir, preserve: true)
FileUtils.cp(REPAIRED_AI, temporary_dir.join("base_templete.ai"), preserve: true)

policy_path = temporary_dir.join("text_layout_policy.config.json")
policy = read_json(policy_path)
property_type_policy = policy.fetch("items").fetch("property_type")
property_type_policy["lineBreakJoiner"] = ""
property_type_policy["preserveSourceCharacterTransforms"] = true
write_json(policy_path, policy)

typography_contract = {
  "schemaVersion" => 1,
  "templateId" => "normal-01",
  "version" => VERSION,
  "targetTextFrame" => "property_type",
  "referenceText" => "新規リノベーション物件",
  "requireLiveText" => true,
  "font" => {
    "family" => "源雲明朝",
    "style" => "SB",
    "postScriptName" => "GenWanMin2JP-SB",
  },
  "fill" => {
    "spotName" => "C=65 M=70 Y=35 K=0",
    "tint" => 100,
  },
  "referenceVisibleBounds" => REFERENCE_BOUNDS,
  "visibleBoundsTolerancePt" => EDGE_TOLERANCE_PT,
  "characterTransforms" => {
    "horizontalScale" => 160,
    "verticalScale" => 100,
  },
  "measuredTypography" => {
    "fontSizePt" => report.fetch("fontSize"),
    "tracking" => report.fetch("tracking"),
  },
  "forbiddenOutlineGroup" => "背景/property_type__renovation_outline",
  "fontIdentification" => {
    "method" => "normalized_glyph_raster_shape_comparison",
    "selectedMeanRmse" => 0.317450,
    "alternatives" => {
      "HiraMinProN-W6" => 0.335016,
      "GenWanMin2JP-M" => 0.339073,
      "HiraMinProN-W3" => 0.386079,
    },
  },
}
write_json(
  temporary_dir.join("property_type_typography_contract.json"),
  typography_contract,
)

predecessor_provenance = read_json(PREDECESSOR_DIR.join("provenance.json"))
candidate_ai_sha256 = sha256(temporary_dir.join("base_templete.ai"))
provenance = predecessor_provenance.merge(
  "version" => VERSION,
  "predecessorVersion" => PREDECESSOR_VERSION,
  "sourceAi" =>
    "templates/normal-01/#{PREDECESSOR_VERSION}/base_templete.ai",
  "sourceAiSha256" => EXPECTED_PREDECESSOR_SHA256,
  "candidateAi" => "templates/normal-01/#{VERSION}/base_templete.ai",
  "candidateAiSha256" => candidate_ai_sha256,
  "sourceAiUnchanged" => false,
  "sourceCommitBacked" => false,
  "sourceCommit" => nil,
  "transformation" => {
    "kind" => "restore_property_type_live_typography",
    "targetTextFrame" => "property_type",
    "referenceText" => "新規リノベーション物件",
    "fontIdentification" => "font_shape_comparison",
    "fontPostScriptName" => "GenWanMin2JP-SB",
    "fontSizePt" => report.fetch("fontSize"),
    "horizontalScale" => report.fetch("horizontalScale"),
    "verticalScale" => report.fetch("verticalScale"),
    "tracking" => report.fetch("tracking"),
    "fillSpotName" => report.dig("fill", "spotName"),
    "fillTint" => report.dig("fill", "tint"),
    "referenceVisibleBounds" => REFERENCE_BOUNDS,
    "finalVisibleBounds" => report.fetch("visibleBounds"),
    "outlined" => false,
    "forbiddenOutlineGroup" => "背景/property_type__renovation_outline",
    "lineBreakJoiner" => "",
    "authoringScript" =>
      "scripts/20260730113100_repair_normal_01_property_type_typography.jsx",
    "authoringScriptSha256" => sha256(REPAIR_SCRIPT),
    "authoringReport" =>
      "work/normal-01-v304-20260730/authoring/" \
      "property-type-typography-report.json",
    "aiResaved" => true,
  },
  "runtime" => predecessor_provenance.fetch("runtime").merge(
    "observedCommit" => RUNTIME_COMMIT,
    "commonRuntimeChangedForThisVersion" => false,
    "runtimeProfile" => "strict-named-contract-v1",
  ),
  "localValidation" => predecessor_provenance.fetch("localValidation").transform_values {
    "pending"
  },
  "evidence" => {
    "root" => "work/normal-01-v304-20260730/evidence",
    "fontIdentification" =>
      "output/pdf/normal-01-property-type-font-analysis-20260730/" \
      "glyph-font-comparison.png",
    "sourceComparison" =>
      "output/pdf/normal-01-2026.07.30.4-typography-source-20260730/" \
      "outline-v303-v304-source.png",
  },
  "windowsVmValidation" => "pending",
  "uploaded" => false,
  "activated" => false,
)
write_json(temporary_dir.join("provenance.json"), provenance)

temporary_dir.join("release-notes.md").write(
  <<~MARKDOWN,
    # normal-01 #{VERSION} 物件種別タイポグラフィ修正候補

    `#{PREDECESSOR_VERSION}` のライブ文字が元アウトラインと異なる組版になっていたため、
    元字形から特定した源雲明朝SBを通常の編集可能なTextFrameとして再構成した後継release unit。

    - `property_type` は `GenWanMin2JP-SB` のライブ文字で、アウトライン化していない。
    - 元アウトラインと同じ紫スポットカラー `C=65 M=70 Y=35 K=0` を使用する。
    - 元アウトラインの外接矩形へ、横比率160%とtracking 64で0.1pt以内に合わせる。
    - API入力の改行は空白を挿入せず連結し、`新規リノベーション物件` と表示する。
    - 共通API・Worker・Illustrator runtimeは変更しない。
    - `#{PREDECESSOR_VERSION}` は上書き・有効化しない。
    - Blob upload、DEV DB登録、Windows VM E2E、有効化は未実施。
  MARKDOWN
)

predecessor_manifest = read_json(PREDECESSOR_DIR.join("manifest.json"))
primary_file_names = predecessor_manifest.fetch("files").keys
sidecar_file_names =
  predecessor_manifest.fetch("sidecarFiles").keys +
  ["property_type_typography_contract.json"]
manifest = predecessor_manifest.merge(
  "version" => VERSION,
  "sourceCommit" => nil,
  "sourceCommitPending" => true,
  "sourceAiSha256" => candidate_ai_sha256,
  "files" => primary_file_names.to_h do |relative_path|
    [relative_path, sha256(temporary_dir.join(relative_path))]
  end,
  "sidecarFiles" => sidecar_file_names.to_h do |relative_path|
    [relative_path, sha256(temporary_dir.join(relative_path))]
  end,
  "validation" => predecessor_manifest.fetch("validation").transform_values {
    "pending"
  }.merge(
    "warnings" => nil,
    "errors" => nil,
    "fallbacks" => nil,
    "publicRouteSmoke" => "not_run",
  ),
  "releaseEligibility" => false,
  "releaseReady" => false,
  "releaseApproved" => false,
  "activationPerformed" => false,
  "uploaded" => false,
  "sharedRuntimeChanged" => false,
  "runtimeCommit" => RUNTIME_COMMIT,
  "devValidationStatus" => "source_candidate",
  "releaseState" => "SOURCE_CANDIDATE",
  "knownGateFailures" => [
    "sourceCommit-backed manifest validation is pending",
    "Windows DEV VM static and API E2E validation is pending",
    "strict regression and 300dpi visual comparison are pending",
    "same-version user visual approval is pending",
  ],
)
write_json(temporary_dir.join("manifest.json"), manifest)

FileUtils.mv(temporary_dir, CANDIDATE_DIR)
puts "normal-01 #{VERSION} source candidate finalized"
puts "predecessor AI SHA-256: #{EXPECTED_PREDECESSOR_SHA256}"
puts "candidate AI SHA-256: #{candidate_ai_sha256}"
puts "candidate directory: #{CANDIDATE_DIR}"
