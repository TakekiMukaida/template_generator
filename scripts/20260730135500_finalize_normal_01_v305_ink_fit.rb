#!/usr/bin/env ruby
# frozen_string_literal: true

# VMで実インクboundsへ合わせたAIからnormal-01 2026.07.30.5候補を作る。

require "digest"
require "fileutils"
require "json"
require "pathname"

ROOT = Pathname(__dir__).parent
VERSION = "2026.07.30.5"
PREDECESSOR_VERSION = "2026.07.30.4"
SOURCE_OUTLINE_VERSION = "2026.07.30.1"
PREDECESSOR_DIR = ROOT.join("templates", "normal-01", PREDECESSOR_VERSION)
SOURCE_OUTLINE_DIR = ROOT.join("templates", "normal-01", SOURCE_OUTLINE_VERSION)
CANDIDATE_DIR = ROOT.join("templates", "normal-01", VERSION)
WORK_DIR = ROOT.join("work", "normal-01-v305-20260730")
AUTHORING_DIR = WORK_DIR.join("authoring")
REPAIRED_AI = AUTHORING_DIR.join("base_templete.ai")
INK_REPORT = AUTHORING_DIR.join("property-type-ink-fit-report.json")
WHITE_DIFFERENCE_REPORT =
  WORK_DIR.join(
    "evidence",
    "white-difference",
    "source-outline-white-difference-report.json",
  )
REPAIR_SCRIPT =
  ROOT.join(
    "scripts",
    "20260730131500_repair_normal_01_property_type_ink_bounds.jsx",
  )
EVALUATION_SCRIPT =
  ROOT.join(
    "scripts",
    "20260730134000_evaluate_normal_01_property_type_white_difference.rb",
  )
EXPECTED_PREDECESSOR_SHA256 =
  "ab39465a1e995c6564c0ed2e54e28d3a52a835d6e64191428d8de8a2ce2ae37a"
EXPECTED_SOURCE_OUTLINE_SHA256 =
  "2d002285cc6df014d62d65d3d0e246a8e5388563228e790b3d2b2e5fcd647f39"
RUNTIME_COMMIT = "05eb8fbd07c93f6ed065a64f48a86d00daadef5b"
INK_EDGE_TOLERANCE_PT = 0.1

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
  SOURCE_OUTLINE_DIR,
  REPAIRED_AI,
  INK_REPORT,
  WHITE_DIFFERENCE_REPORT,
  REPAIR_SCRIPT,
  EVALUATION_SCRIPT,
].each do |path|
  abort("required input is missing: #{path}") unless path.exist?
end

predecessor_ai = PREDECESSOR_DIR.join("base_templete.ai")
source_outline_ai = SOURCE_OUTLINE_DIR.join("base_templete.ai")
abort("predecessor AI changed") unless
  sha256(predecessor_ai) == EXPECTED_PREDECESSOR_SHA256
abort("source outline AI changed") unless
  sha256(source_outline_ai) == EXPECTED_SOURCE_OUTLINE_SHA256

ink_report = read_json(INK_REPORT)
white_difference_report = read_json(WHITE_DIFFERENCE_REPORT)
white_metrics = white_difference_report.fetch("metrics")
abort("repair target is not a live TextFrame") unless
  ink_report["typename"] == "TextFrame" &&
    ink_report["kind"] == "TextType.POINTTEXT"
abort("repair text changed") unless
  ink_report["contents"] == "新規リノベーション物件"
abort("repair opacity must be 100") unless ink_report["opacity"] == 100
abort("repair font is not GenWanMin2JP-SB") unless
  ink_report.dig("font", "postScriptName") == "GenWanMin2JP-SB"
abort("repair color changed") unless
  ink_report.dig("fill", "spotName") == "C=65 M=70 Y=35 K=0" &&
    ink_report.dig("fill", "tint") == 100
abort("repair vertical scale changed") unless ink_report["verticalScale"] == 100
abort("white difference gate failed") unless
  white_difference_report["status"] == "pass" &&
    white_metrics["status"] == "pass"
%w[left top right bottom].each do |edge|
  assert_near(
    ink_report.dig("candidateInkBounds", edge),
    ink_report.dig("sourceInkBounds", edge),
    INK_EDGE_TOLERANCE_PT,
    "property_type ink #{edge}",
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

predecessor_contract =
  read_json(PREDECESSOR_DIR.join("property_type_typography_contract.json"))
typography_contract = predecessor_contract.merge(
  "version" => VERSION,
  "referenceVisibleBounds" => nil,
  "visibleBoundsTolerancePt" => nil,
  "sourceOutline" => {
    "version" => SOURCE_OUTLINE_VERSION,
    "groupName" => "property_type__renovation_outline",
    "aiSha256" => EXPECTED_SOURCE_OUTLINE_SHA256,
    "inkBounds" => ink_report.fetch("sourceInkBounds"),
  },
  "inkBoundsTolerancePt" => INK_EDGE_TOLERANCE_PT,
  "characterTransforms" => {
    "horizontalScale" => ink_report.fetch("horizontalScale"),
    "verticalScale" => ink_report.fetch("verticalScale"),
  },
  "measuredTypography" => {
    "fontSizePt" => ink_report.fetch("fontSize"),
    "tracking" => ink_report.fetch("tracking"),
  },
  "sourceOutlineWhiteDifference" => {
    "status" => white_metrics.fetch("status"),
    "sourceWhitePixelCount" => white_metrics.fetch("sourceWhitePixelCount"),
    "candidateWhitePixelCount" =>
      white_metrics.fetch("candidateWhitePixelCount"),
    "exactOverlapPixelCount" =>
      white_metrics.fetch("exactOverlapPixelCount"),
    "absoluteDifferencePixelCount" =>
      white_metrics.fetch("absoluteDifferencePixelCount"),
    "intersectionOverUnionPercent" =>
      white_metrics.fetch("intersectionOverUnionPercent"),
    "dicePercent" => white_metrics.fetch("dicePercent"),
    "whitePixelRatioPercent" =>
      white_metrics.fetch("whitePixelRatioPercent"),
    "widthDeltaPx" => white_metrics.fetch("widthDeltaPx"),
    "heightDeltaPx" => white_metrics.fetch("heightDeltaPx"),
    "renderDpi" => 300,
    "thresholds" => white_metrics.fetch("thresholds"),
  },
)
typography_contract.delete("referenceVisibleBounds")
typography_contract.delete("visibleBoundsTolerancePt")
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
    "kind" => "fit_property_type_live_text_to_source_outline_ink_bounds",
    "targetTextFrame" => "property_type",
    "referenceText" => "新規リノベーション物件",
    "fontPostScriptName" => "GenWanMin2JP-SB",
    "fontSizePt" => ink_report.fetch("fontSize"),
    "horizontalScale" => ink_report.fetch("horizontalScale"),
    "verticalScale" => ink_report.fetch("verticalScale"),
    "tracking" => ink_report.fetch("tracking"),
    "fillSpotName" => ink_report.dig("fill", "spotName"),
    "fillTint" => ink_report.dig("fill", "tint"),
    "sourceOutlineVersion" => SOURCE_OUTLINE_VERSION,
    "sourceOutlineAiSha256" => EXPECTED_SOURCE_OUTLINE_SHA256,
    "sourceInkBounds" => ink_report.fetch("sourceInkBounds"),
    "candidateInkBounds" => ink_report.fetch("candidateInkBounds"),
    "outlined" => false,
    "forbiddenOutlineGroup" => "背景/property_type__renovation_outline",
    "lineBreakJoiner" => "",
    "authoringScript" =>
      "scripts/20260730131500_repair_normal_01_property_type_ink_bounds.jsx",
    "authoringScriptSha256" => sha256(REPAIR_SCRIPT),
    "evaluationScript" =>
      "scripts/20260730134000_evaluate_normal_01_property_type_white_difference.rb",
    "evaluationScriptSha256" => sha256(EVALUATION_SCRIPT),
    "whiteDifferenceMetrics" => white_metrics,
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
    "root" => "work/normal-01-v305-20260730/evidence",
    "sourceOutlineWhiteDifference" =>
      "work/normal-01-v305-20260730/evidence/white-difference/" \
      "white-difference-contact-sheet-300dpi.png",
    "sourceOutlineWhiteDifferenceReport" =>
      "work/normal-01-v305-20260730/evidence/white-difference/" \
      "source-outline-white-difference-report.json",
  },
  "windowsVmValidation" => "pending",
  "uploaded" => false,
  "activated" => false,
)
write_json(temporary_dir.join("provenance.json"), provenance)

temporary_dir.join("release-notes.md").write(
  <<~MARKDOWN,
    # normal-01 #{VERSION} 物件種別インク形状修正候補

    `#{PREDECESSOR_VERSION}` はIllustrator TextFrameの論理boundsだけを元アウトラインへ
    合わせていたため、実際の字面が縦に小さかった。本版では一時アウトライン計測により、
    編集可能なTextFrameの実インクboundsと各文字幅を元アウトラインへ合わせる。

    - `property_type` は `GenWanMin2JP-SB` のライブ文字で、アウトライン化していない。
    - font size #{ink_report.fetch("fontSize")}pt、
      horizontal scale #{ink_report.fetch("horizontalScale")}%、
      tracking #{ink_report.fetch("tracking")}。
    - 元アウトラインと候補の白マスクはともに761×67px。
    - 白画素比 #{white_metrics.fetch("whitePixelRatioPercent")}%、
      IoU #{white_metrics.fetch("intersectionOverUnionPercent")}%。
    - 元アウトラインと同じ紫スポットカラー `C=65 M=70 Y=35 K=0` を使用する。
    - API入力の改行は空白を挿入せず連結する。
    - 共通API・Worker・Illustrator runtimeは変更しない。
    - `#{PREDECESSOR_VERSION}` は上書き・有効化しない。
    - Blob upload、DEV DB登録、Windows VM E2E、有効化は未実施。
  MARKDOWN
)

predecessor_manifest = read_json(PREDECESSOR_DIR.join("manifest.json"))
primary_file_names = predecessor_manifest.fetch("files").keys
sidecar_file_names = predecessor_manifest.fetch("sidecarFiles").keys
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
puts "source outline AI SHA-256: #{EXPECTED_SOURCE_OUTLINE_SHA256}"
puts "candidate AI SHA-256: #{candidate_ai_sha256}"
puts "candidate directory: #{CANDIDATE_DIR}"
