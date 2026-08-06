# frozen_string_literal: true

# 検証済みの画像最適化成果物を、不変のsource candidate bundleとして確定する。

require "digest"
require "fileutils"
require "json"
require "pathname"
require "tmpdir"

ROOT = Pathname.new(__dir__).join("..").expand_path
VERSION = "2026.08.06.1"
PREDECESSOR_VERSION = "2026.08.05.3"
RUNTIME_COMMIT = "e7c80ffe806ddc421d165ab883dca3748ca4fe72"
RUNTIME_JSX_SHA256 =
  "b9817bb18a3322efaa65d9ea6edca253a6a0020d074ef0325214331ae181c56a"
WORK_ROOT = ROOT.join("work/normal-01-v312-20260806/attempt-03")
PREDECESSOR_DIR = ROOT.join("templates/normal-01", PREDECESSOR_VERSION)
TARGET_DIR = ROOT.join("templates/normal-01", VERSION)
CANDIDATE_AI = WORK_ROOT.join("output/base_templete.ai")
METRICS_PATH = WORK_ROOT.join("optimization-metrics.json")
STATIC_SUMMARY_PATH = WORK_ROOT.join(
  "evidence/static-audits/static-audit-summary.json",
)
PAIRED_REPORT_PATH = WORK_ROOT.join(
  "runtime-regression/paired-runtime-regression.json",
)
BENCHMARK_REPORT_PATH = WORK_ROOT.join(
  "runtime-benchmark/benchmark-report.json",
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

def update_audit_output_paths!(directory)
  outputs = {
    "strict-audit.config.json" => "strict-audit.json",
    "equipment-audit.config.json" => "equipment-audit.json",
    "property-version-audit.config.json" => "property-version-audit.json",
    "font-audit.config.json" => "font-audit.json",
  }
  outputs.each do |filename, output_filename|
    path = directory.join(filename)
    document = read_json(path)
    document["outputJson"] = [
      "../../../work/normal-01-v312-20260806/attempt-03/evidence/static-audits",
      output_filename,
    ].join("/")
    document["label"] = "normal-01-#{VERSION}" if filename == "font-audit.config.json"
    write_json(path, document)
  end
end

def update_image_replace_config!(directory)
  path = directory.join("image_replace.config.json")
  document = read_json(path)
  document.fetch("rules").each do |rule|
    preprocess = rule.fetch("preprocess")
    preprocess["preserveFullSource"] = false
    preprocess.delete("fullSourcePlacement")
  end
  write_json(path, document)
end

def write_provenance!(directory, metrics, benchmark)
  write_json(
    directory.join("provenance.json"),
    {
      "schemaVersion" => 1,
      "templateId" => "normal-01",
      "runtimeTemplateKey" => "normal-01",
      "version" => VERSION,
      "predecessorVersion" => PREDECESSOR_VERSION,
      "sourceAi" => "templates/normal-01/#{PREDECESSOR_VERSION}/base_templete.ai",
      "sourceAiSha256" => metrics.fetch("predecessorAiSha256"),
      "candidateAi" => "templates/normal-01/#{VERSION}/base_templete.ai",
      "candidateAiSha256" => metrics.fetch("candidateAiSha256"),
      "sourceAiUnchanged" => false,
      "sourceCommitBacked" => false,
      "sourceCommit" => nil,
      "transformation" => {
        "kind" => "optimize_embedded_and_replacement_raster_resolution",
        "dynamicPlaceholderPpi" => 72,
        "fixedArtworkPpi" => 300,
        "maximumMeasuredRasterPpi" => metrics.fetch("maximumRasterPpi"),
        "replacementImagePreprocessPpi" => 300,
        "preserveFullSource" => false,
        "predecessorAiBytes" => metrics.fetch("sourceAiBytes"),
        "candidateAiBytes" => metrics.fetch("candidateAiBytes"),
        "savedBytes" => metrics.fetch("savedBytes"),
        "savedPercent" => metrics.fetch("savedPercent"),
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
        "fontAudit" => "pending",
        "pairedRuntimeRegression" => "pass",
        "pairedRuntimeOutsideExpectedRasterMaskChangedPixels" => 0,
        "replacementImagePreprocessRuntime" => "pending",
        "benchmarkMedianTotalSavedMs" => benchmark.fetch("medianTotalSavedMs"),
        "namedContractBuild" => "pending",
        "windowsVmRuntimeFixtures" => "pending",
        "webApplicationE2e" => "pending",
        "visualApproval" => "pending",
      },
      "evidence" => {
        "root" => "work/normal-01-v312-20260806/attempt-03",
        "optimizationMetrics" => "optimization-metrics.json",
        "staticAudits" => "evidence/static-audits/static-audit-summary.json",
        "pairedRuntimeRegression" =>
          "runtime-regression/paired-runtime-regression.json",
        "runtimeBenchmark" => "runtime-benchmark/benchmark-report.json",
      },
      "windowsVmValidation" => "pending",
      "uploaded" => false,
      "activated" => false,
    },
  )
end

def write_release_notes!(directory, metrics, benchmark)
  directory.join("release-notes.md").write(<<~MARKDOWN)
    # normal-01 #{VERSION} 画像解像度最適化候補

    `#{PREDECESSOR_VERSION}`を上書きせず、テンプレートと置換画像の過剰な解像度を抑える。

    - 差し替え対象のプレースホルダー4点を72ppi、固定画像3点を300ppiへ再ラスタライズする。
    - テンプレート固有の`image_replace.config.json`で`preserveFullSource=false`を指定し、
      置換画像を表示寸法に対応する300dpiへ前処理してからIllustratorへ渡す。
    - 元AIは#{metrics.fetch("sourceAiBytes")} bytes、候補AIは
      #{metrics.fetch("candidateAiBytes")} bytesで、#{metrics.fetch("savedPercent")}%削減した。
    - 現行runtimeの同一入力比較では、文字・位置・`fits`・スタイルが一致し、
      300dpi差分は解像度を変更した固定画像3点の範囲内だけだった。
    - 常駐Illustratorで交互に各3回計測したtotal中央値は
      #{benchmark.fetch("medianTotalSavedMs")}ms短縮したが、現行AI側の時間変動が大きいため、
      Windows VMの同一条件でも再計測する。
    - 共通API、Worker、Illustrator runtimeは変更しない。
    - Blob upload、DEV DB登録、Windows VM runtime E2E、Web E2E、視覚承認、有効化は未実施。
  MARKDOWN
end

def update_manifest!(directory, metrics)
  path = directory.join("manifest.json")
  manifest = read_json(path)
  manifest["version"] = VERSION
  manifest["sourceCommit"] = nil
  manifest["sourceCommitPending"] = true
  manifest["sourceAiSha256"] = metrics.fetch("candidateAiSha256")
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
    "warnings" => 0,
    "errors" => 0,
    "fallbacks" => 0,
    "localVisualReview" => "paired_300dpi_pass_expected_fixed_raster_changes_only",
    "windowsVmIllustrator" => "pending",
    "publicRouteSmoke" => "not_run",
  }
  manifest["knownGateFailures"] = [
    "source commit pinning is pending",
    "replacement-image 300dpi preprocessing runtime E2E is pending",
    "font audit and named-contract build are pending",
    "Windows DEV VM runtime E2E is pending",
    "same-version user visual approval is pending",
    "same-version DEV activation approval is pending",
  ]
  manifest.fetch("files").keys.each do |filename|
    manifest["files"][filename] = sha256(directory.join(filename))
  end
  manifest.fetch("sidecarFiles").keys.each do |filename|
    manifest["sidecarFiles"][filename] = sha256(directory.join(filename))
  end
  write_json(path, manifest)
end

required_paths = [
  PREDECESSOR_DIR,
  CANDIDATE_AI,
  METRICS_PATH,
  STATIC_SUMMARY_PATH,
  PAIRED_REPORT_PATH,
  BENCHMARK_REPORT_PATH,
]
required_paths.each do |path|
  raise "required finalization input is missing: #{path}" unless path.exist?
end
raise "target bundle already exists: #{TARGET_DIR}" if TARGET_DIR.exist?

metrics = read_json(METRICS_PATH)
static_summary = read_json(STATIC_SUMMARY_PATH)
paired_report = read_json(PAIRED_REPORT_PATH)
benchmark = read_json(BENCHMARK_REPORT_PATH)
[metrics, static_summary, paired_report, benchmark].each do |report|
  raise "required report failed: #{report.inspect}" unless report["status"] == "pass"
end
raise "candidate SHA-256 mismatch" unless
  metrics.fetch("candidateAiSha256") == sha256(CANDIDATE_AI)
raise "paired regression changed outside the expected raster mask" unless
  paired_report.fetch("comparisons").values.all? do |comparison|
    comparison.fetch("outsideFixedRasterMaskChangedPixels").zero?
  end

Dir.mktmpdir("normal-01-v312-") do |temporary_root|
  temporary_directory = Pathname.new(temporary_root).join(VERSION)
  FileUtils.cp_r(PREDECESSOR_DIR, temporary_directory)
  FileUtils.cp(CANDIDATE_AI, temporary_directory.join("base_templete.ai"), preserve: true)

  equipment_path = temporary_directory.join("equipment_slot_contract.json")
  equipment_contract = read_json(equipment_path)
  equipment_contract["version"] = VERSION
  write_json(equipment_path, equipment_contract)
  update_image_replace_config!(temporary_directory)
  update_audit_output_paths!(temporary_directory)
  write_provenance!(temporary_directory, metrics, benchmark)
  write_release_notes!(temporary_directory, metrics, benchmark)
  update_manifest!(temporary_directory, metrics)

  FileUtils.mkdir_p(TARGET_DIR.parent)
  FileUtils.mv(temporary_directory, TARGET_DIR)
end

puts JSON.pretty_generate(
  "status" => "source_candidate_created",
  "version" => VERSION,
  "targetDirectory" => TARGET_DIR.to_s,
  "candidateAiSha256" => metrics.fetch("candidateAiSha256"),
  "candidateAiBytes" => metrics.fetch("candidateAiBytes"),
  "sourceCommitPending" => true,
  "sharedRuntimeChanged" => false,
)
