# frozen_string_literal: true

# 長い住所へ対応したnormal-01のsource candidate bundleを確定する。

require "digest"
require "json"
require "open3"
require "pathname"

ROOT = Pathname.new(__dir__).join("..").expand_path
VERSION = "2026.08.08.1"
PREDECESSOR_VERSION = "2026.08.06.1"
RUNTIME_COMMIT = "7b83b5bbd9ca82427c90aee1e7037525e4c748ac"
RUNTIME_JSX_SHA256 =
  "b9817bb18a3322efaa65d9ea6edca253a6a0020d074ef0325214331ae181c56a"
EXPECTED_AI_SHA256 =
  "f8f7f304640714480d71f6f3ace88228ca8f67623c1eb6e0e491236e569fe215"
EXPECTED_SOURCE_AI_SHA256 =
  "430e2fa6b9a38226ea0973c8e2894c9153c053a021c513185ad68969fab34c53"
EXPECTED_BOUNDS = {
  "before" => {
    "left" => 44.422,
    "top" => -46.351,
    "width" => 71.659,
    "height" => 30.165,
  },
  "after" => {
    "left" => 44.422,
    "top" => -46.351,
    "width" => 91.659,
    "height" => 30.165,
  },
}.freeze
WORK_ROOT = ROOT.join("work/normal-01-v313-20260808/attempt-05")
TARGET_DIR = ROOT.join("templates/normal-01", VERSION)
PREDECESSOR_DIR = ROOT.join("templates/normal-01", PREDECESSOR_VERSION)
BUILD_REPORT_PATH = WORK_ROOT.join("output/build-report.json")
STATIC_SUMMARY_PATH = WORK_ROOT.join(
  "evidence/static-audits/static-audit-summary.json",
)
SOURCE_PNG_PATH = WORK_ROOT.join("evidence/source-base-300dpi.png")
CANDIDATE_PNG_PATH = WORK_ROOT.join("evidence/candidate-base-300dpi.png")
CONTACT_SHEET_PATH = WORK_ROOT.join(
  "evidence/source-candidate-contact-sheet.png",
)

def read_json(path)
  JSON.parse(path.read)
end

def write_json(path, payload)
  path.write("#{JSON.pretty_generate(payload)}\n")
end

def sha256(path)
  Digest::SHA256.file(path).hexdigest
end

def assert_close!(actual, expected, label)
  return if (Float(actual) - Float(expected)).abs <= 0.01

  raise "#{label} mismatch: expected=#{expected} actual=#{actual}"
end

def validate_bounds!(report)
  {
    "before" => report.fetch("beforeBounds"),
    "after" => report.fetch("afterBounds"),
    "reopened" => report.dig("reopenedAudit", "bounds"),
  }.each do |phase, actual_bounds|
    expected_phase = phase == "before" ? "before" : "after"
    EXPECTED_BOUNDS.fetch(expected_phase).each do |name, expected|
      assert_close!(actual_bounds.fetch(name), expected, "#{phase}.#{name}")
    end
  end
end

def normalized_rmse(source_path, candidate_path)
  _output, error, status = Open3.capture3(
    "compare", "-metric", "RMSE", source_path.to_s, candidate_path.to_s,
    "null:",
  )
  raise "ImageMagick comparison failed: #{error}" unless status.exitstatus == 1

  match = error.match(/\(([0-9.eE+-]+)\)/)
  raise "normalized RMSE is missing: #{error}" unless match

  Float(match[1])
end

def update_audit_output_paths!
  outputs = {
    "strict-audit.config.json" => "strict-audit.json",
    "equipment-audit.config.json" => "equipment-audit.json",
    "property-version-audit.config.json" => "property-version-audit.json",
    "font-audit.config.json" => "font-audit.json",
  }
  outputs.each do |filename, output_filename|
    path = TARGET_DIR.join(filename)
    document = read_json(path)
    document["outputJson"] = [
      "../../../work/normal-01-v313-20260808/attempt-05/evidence/static-audits",
      output_filename,
    ].join("/")
    document["label"] = "normal-01-#{VERSION}" if filename == "font-audit.config.json"
    write_json(path, document)
  end
end

def write_provenance!(build_report, normalized_visual_rmse)
  source_ai = PREDECESSOR_DIR.join("base_templete.ai")
  candidate_ai = TARGET_DIR.join("base_templete.ai")
  write_json(
    TARGET_DIR.join("provenance.json"),
    {
      "schemaVersion" => 1,
      "templateId" => "normal-01",
      "runtimeTemplateKey" => "normal-01",
      "version" => VERSION,
      "predecessorVersion" => PREDECESSOR_VERSION,
      "sourceAi" => "templates/normal-01/#{PREDECESSOR_VERSION}/base_templete.ai",
      "sourceAiSha256" => sha256(source_ai),
      "candidateAi" => "templates/normal-01/#{VERSION}/base_templete.ai",
      "candidateAiSha256" => sha256(candidate_ai),
      "sourceAiUnchanged" => false,
      "sourceCommitBacked" => false,
      "sourceCommit" => nil,
      "transformation" => {
        "kind" => "widen_address_logical_bound_and_reduce_minimum_size",
        "addressLogicalBoundWidthBefore" => 71.659,
        "addressLogicalBoundWidthAfter" => 91.659,
        "addressMinimumFontSizeBefore" => 8,
        "addressMinimumFontSizeAfter" => 7,
        "inheritedLightweightVersion" => PREDECESSOR_VERSION,
        "maximumEmbeddedRasterPpi" => 303.0,
        "replacementImagePreprocessPpi" => 300,
        "preserveFullSource" => false,
        "predecessorAiBytes" => build_report.fetch("inputAiBytes"),
        "candidateAiBytes" => build_report.fetch("outputAiBytes"),
        "sizeIncreaseBytes" =>
          build_report.fetch("outputAiBytes") - build_report.fetch("inputAiBytes"),
        "sharedRuntimeChanged" => false,
      },
      "runtime" => {
        "repository" => "residential-flyer",
        "observedCommit" => RUNTIME_COMMIT,
        "illustratorJsxSha256" => RUNTIME_JSX_SHA256,
        "commonRuntimeChangedForThisVersion" => false,
        "runtimeProfile" => "strict-named-contract-v1",
      },
      "localValidation" => {
        "releaseContract" => "pass",
        "authoringLocalBuild" => "pass",
        "authoringLocalReopenAudit" => "pass",
        "strictIllustratorAudit" => "pass",
        "equipmentContractAudit" => "pass",
        "propertyVersionAudit" => "pass",
        "sourceCandidateVisualComparison" => "pass",
        "sourceCandidateVisualNormalizedRmse" => normalized_visual_rmse,
        "fontAudit" => "pending",
        "namedContractBuild" => "pending",
        "windowsVmMultiPropertyFixtures" => "pending",
        "windowsVmEquipmentFixtures" => "pending",
        "webApplicationE2e" => "pending",
        "visualApproval" => "pending",
      },
      "evidence" => {
        "root" => "work/normal-01-v313-20260808/attempt-05",
        "authoringBuild" => "output/build-report.json",
        "staticAudits" => "evidence/static-audits/static-audit-summary.json",
        "sourceCandidateContactSheet" =>
          "evidence/source-candidate-contact-sheet.png",
      },
      "windowsVmValidation" => "pending",
      "uploaded" => false,
      "activated" => false,
    },
  )
end

def write_release_notes!(build_report, normalized_visual_rmse)
  TARGET_DIR.join("release-notes.md").write(<<~MARKDOWN)
    # normal-01 #{VERSION} 住所長文対応候補

    `#{PREDECESSOR_VERSION}`を上書きせず、軽量化を維持したまま長い住所へ対応する。

    - `address`の論理枠を右へ20pt拡張し、左上位置と高さは変更しない。
    - `address`だけの最小文字サイズを8ptから7ptへ変更する。
    - AIは#{build_report.fetch("outputAiBytes")} bytesで、20MiB以下の軽量化条件を維持する。
    - 埋め込み画像は最大303ppi、置換画像の前処理は300dpiを維持する。
    - 保存後の再オープン監査、strict・equipment・property-version監査はすべて合格した。
    - 変更前後の300dpi比較はnormalized RMSE #{normalized_visual_rmse}だった。
    - 共通API、Worker、Illustrator runtimeは変更しない。
    - 実物件PDF 5件と設備回帰のWindows VM実行、Web E2E、視覚承認、DEV有効化は未実施。
  MARKDOWN
end

def update_manifest!
  path = TARGET_DIR.join("manifest.json")
  manifest = read_json(path)
  manifest["version"] = VERSION
  manifest["sourceCommit"] = nil
  manifest["sourceCommitPending"] = true
  manifest["sourceAiSha256"] = EXPECTED_AI_SHA256
  manifest["releaseEligibility"] = false
  manifest["releaseReady"] = false
  manifest["releaseApproved"] = false
  manifest["activationPerformed"] = false
  manifest["uploaded"] = false
  manifest["sharedRuntimeChanged"] = false
  manifest["runtimeCommit"] = RUNTIME_COMMIT
  manifest["illustratorJsxSha256"] = RUNTIME_JSX_SHA256
  manifest["devValidationStatus"] = "source_candidate"
  manifest["releaseState"] = "SOURCE_CANDIDATE"
  manifest["validation"] = {
    "releaseContract" => "pass",
    "strictIllustratorAudit" => "pass",
    "equipmentContractAudit" => "pass",
    "propertyVersionAudit" => "pass",
    "fontAudit" => "pending",
    "namedContractBuild" => "pending",
    "canonicalFixtures" => "pending",
    "fullCapabilityFixture" => "pending",
    "emptyOptionalFixture" => "pending",
    "multiPropertyFixtures" => "pending",
    "warnings" => 0,
    "errors" => 0,
    "fallbacks" => 0,
    "localVisualReview" => "paired_300dpi_pass_no_visible_artwork_change",
    "windowsVmIllustrator" => "pending",
    "publicRouteSmoke" => "not_run",
  }
  manifest["knownGateFailures"] = [
    "source commit pinning is pending",
    "font audit and named-contract build are pending",
    "Windows DEV VM multi-property and equipment runtime E2E are pending",
    "same-version user visual approval is pending",
    "same-version DEV activation approval is pending",
  ]
  manifest.fetch("files").keys.each do |filename|
    manifest["files"][filename] = sha256(TARGET_DIR.join(filename))
  end
  manifest.fetch("sidecarFiles").keys.each do |filename|
    manifest["sidecarFiles"][filename] = sha256(TARGET_DIR.join(filename))
  end
  write_json(path, manifest)
end

[
  TARGET_DIR,
  PREDECESSOR_DIR,
  BUILD_REPORT_PATH,
  STATIC_SUMMARY_PATH,
  SOURCE_PNG_PATH,
  CANDIDATE_PNG_PATH,
  CONTACT_SHEET_PATH,
].each do |path|
  raise "required finalization input is missing: #{path}" unless path.exist?
end

build_report = read_json(BUILD_REPORT_PATH)
static_summary = read_json(STATIC_SUMMARY_PATH)
raise "authoring build failed" unless build_report["status"] == "pass"
raise "reopen audit failed" unless build_report.dig("reopenedAudit", "status") == "pass"
raise "Illustrator inherited open documents" unless
  build_report.fetch("beforeDocuments").empty? &&
    build_report.fetch("afterDocuments").empty?
raise "static audits failed" unless static_summary["status"] == "pass"
raise "a static audit contains issues" unless
  static_summary.fetch("audits").all? do |audit|
    audit["status"] == "pass" && audit.fetch("issues").empty?
  end
raise "source AI SHA-256 mismatch" unless
  sha256(PREDECESSOR_DIR.join("base_templete.ai")) == EXPECTED_SOURCE_AI_SHA256
raise "candidate AI SHA-256 mismatch" unless
  sha256(TARGET_DIR.join("base_templete.ai")) == EXPECTED_AI_SHA256
raise "candidate audit SHA-256 mismatch" unless
  static_summary["candidateAiSha256"] == EXPECTED_AI_SHA256
validate_bounds!(build_report)

address_policy = read_json(TARGET_DIR.join("text_layout_policy.config.json")).dig(
  "derivedItems", "address",
)
raise "address minimum size must be 7pt" unless address_policy.fetch("minSize") == 7

normalized_visual_rmse = normalized_rmse(SOURCE_PNG_PATH, CANDIDATE_PNG_PATH)
raise "source/candidate visual difference is too large" unless normalized_visual_rmse < 0.001

equipment_path = TARGET_DIR.join("equipment_slot_contract.json")
equipment_contract = read_json(equipment_path)
equipment_contract["version"] = VERSION
write_json(equipment_path, equipment_contract)
update_audit_output_paths!
write_provenance!(build_report, normalized_visual_rmse)
write_release_notes!(build_report, normalized_visual_rmse)
update_manifest!

puts JSON.pretty_generate(
  "status" => "source_candidate_finalized",
  "version" => VERSION,
  "candidateAiSha256" => EXPECTED_AI_SHA256,
  "candidateAiBytes" => TARGET_DIR.join("base_templete.ai").size,
  "normalizedVisualRmse" => normalized_visual_rmse,
  "sourceCommitPending" => true,
  "sharedRuntimeChanged" => false,
)
