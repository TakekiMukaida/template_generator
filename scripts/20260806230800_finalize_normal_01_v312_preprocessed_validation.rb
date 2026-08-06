# frozen_string_literal: true

# 300dpi置換画像runtime検証の結果をsource candidateのsidecarへ反映する。

require "digest"
require "json"
require "pathname"

ROOT = Pathname.new(__dir__).join("..").expand_path
VERSION = "2026.08.06.1"
TEMPLATE_DIR = ROOT.join("templates/normal-01", VERSION)
REPORT_PATH = ROOT.join(
  "work/normal-01-v312-20260806/attempt-03/runtime-preprocessed",
  "preprocessed-runtime-report.json",
)
CLEAN_BENCHMARK_PATH = ROOT.join(
  "work/normal-01-v312-20260806/attempt-03/runtime-clean-benchmark",
  "clean-benchmark-report.json",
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

raise "template bundle is missing: #{TEMPLATE_DIR}" unless TEMPLATE_DIR.directory?
raise "preprocessed runtime report is missing: #{REPORT_PATH}" unless REPORT_PATH.file?
raise "clean benchmark report is missing: #{CLEAN_BENCHMARK_PATH}" unless
  CLEAN_BENCHMARK_PATH.file?

report = read_json(REPORT_PATH)
clean_benchmark = read_json(CLEAN_BENCHMARK_PATH)
raise "preprocessed runtime report failed" unless report["status"] == "pass"
raise "clean benchmark failed" unless clean_benchmark["status"] == "pass"
raise "photo raster PPI is not 300" unless report["maximumPhotoRasterPpi"] == 300.0
raise "photo dimensions do not match the contract" unless
  report["photoRasterDimensionsMatchContract"] == true
raise "non-photo rasters changed" unless report["nonPhotoRasterRowsEqual"] == true
raise "visual difference escaped the photo masks" unless
  report.dig("visual", "outsidePhotoMaskChangedPixels").zero?

provenance_path = TEMPLATE_DIR.join("provenance.json")
provenance = read_json(provenance_path)
local_validation = provenance.fetch("localValidation")
local_validation["replacementImagePreprocessRuntime"] = "pass"
local_validation["replacementImageMaximumPpi"] = report.fetch("maximumPhotoRasterPpi")
local_validation["replacementImageInputSavedPercent"] =
  report.fetch("inputImageSavedPercent")
local_validation["preprocessedOutputAiBytes"] = report.fetch("preprocessedOutputAiBytes")
local_validation["preprocessedOutputPdfBytes"] = report.fetch("preprocessedOutputPdfBytes")
local_validation["preprocessedRuntimeOutsidePhotoMaskChangedPixels"] =
  report.dig("visual", "outsidePhotoMaskChangedPixels")
resident_benchmark_saved_ms =
  local_validation["residentBenchmarkMedianTotalSavedMs"] ||
  local_validation.delete("benchmarkMedianTotalSavedMs")
local_validation["residentBenchmarkMedianTotalSavedMs"] = resident_benchmark_saved_ms
local_validation["cleanBenchmarkMedianTotalSavedMs"] =
  clean_benchmark.fetch("medianTotalSavedMs")
local_validation["cleanBenchmarkMedianTotalSavedPercent"] =
  clean_benchmark.fetch("medianTotalSavedPercent")
local_validation["cleanBenchmarkMedianLocalDurationSavedSeconds"] =
  clean_benchmark.fetch("medianLocalDurationSavedSeconds")
provenance.fetch("evidence")["preprocessedRuntime"] =
  "runtime-preprocessed/preprocessed-runtime-report.json"
provenance.fetch("evidence")["cleanRuntimeBenchmark"] =
  "runtime-clean-benchmark/clean-benchmark-report.json"
write_json(provenance_path, provenance)

release_notes_path = TEMPLATE_DIR.join("release-notes.md")
release_notes = release_notes_path.read
release_notes.sub!(
  <<~BEFORE.chomp,
    - 常駐Illustratorで交互に各3回計測したtotal中央値は
      27680ms短縮したが、現行AI側の時間変動が大きいため、
      Windows VMの同一条件でも再計測する。
  BEFORE
  <<~AFTER.chomp,
    - Illustratorを毎回再起動して各3回計測したtotal中央値は
      #{clean_benchmark.fetch("medianTotalSavedMs")}ms（
      #{clean_benchmark.fetch("medianTotalSavedPercent")}%）短縮し、プロセス全体の中央値は
      #{clean_benchmark.fetch("medianLocalDurationSavedSeconds")}秒短縮した。
  AFTER
)
release_notes.sub!(
  <<~BEFORE.chomp,
    - Illustratorを毎回再起動して各3回計測したtotal中央値は
      #{clean_benchmark.fetch("medianTotalSavedMs")}ms（
      #{clean_benchmark.fetch("medianTotalSavedPercent")}%）短縮し、プロセス全体の中央値は
      #{clean_benchmark.fetch("medianLocalDurationSavedSeconds")}秒短縮した。
  BEFORE
  <<~AFTER.chomp,
    - Illustratorを毎回再起動して各3回計測したtotal中央値は
      #{clean_benchmark.fetch("medianTotalSavedMs")}ms（#{clean_benchmark.fetch("medianTotalSavedPercent")}%）、
      プロセス全体の中央値は#{clean_benchmark.fetch("medianLocalDurationSavedSeconds")}秒短縮した。
  AFTER
)
unless release_notes.include?("- API実装による300dpi前処理を同一入力へ適用した結果")
  release_notes.sub!(
    "- Blob upload、DEV DB登録、Windows VM runtime E2E、Web E2E、視覚承認、有効化は未実施。",
    <<~MARKDOWN.chomp,
      - API実装による300dpi前処理を同一入力へ適用した結果、入力写真は
        #{report.fetch("sourceImageBytes")} bytesから#{report.fetch("preprocessedImageBytes")} bytes、
        最終AIは#{report.fetch("fullSourceOutputAiBytes")} bytesから
        #{report.fetch("preprocessedOutputAiBytes")} bytes、PDFは
        #{report.fetch("fullSourceOutputPdfBytes")} bytesから
        #{report.fetch("preprocessedOutputPdfBytes")} bytesへ減少した。
      - 置換写真4点はすべて実効300ppiで、文字・位置・`fits`・スタイルは一致し、
        300dpi視覚差分は写真枠の外側で0画素だった。
      - Blob upload、DEV DB登録、Windows VM runtime E2E、Web E2E、視覚承認、有効化は未実施。
    MARKDOWN
  )
end
release_notes_path.write(release_notes)

manifest_path = TEMPLATE_DIR.join("manifest.json")
manifest = read_json(manifest_path)
manifest.fetch("validation")["fullCapabilityFixture"] =
  "local_preprocessed_runtime_pass_vm_pending"
manifest.fetch("knownGateFailures").delete(
  "replacement-image 300dpi preprocessing runtime E2E is pending",
)
manifest.fetch("sidecarFiles")["provenance.json"] = sha256(provenance_path)
manifest.fetch("sidecarFiles")["release-notes.md"] = sha256(release_notes_path)
write_json(manifest_path, manifest)

puts JSON.pretty_generate(
  "status" => "source_candidate_preprocessed_runtime_recorded",
  "version" => VERSION,
  "maximumPhotoRasterPpi" => report.fetch("maximumPhotoRasterPpi"),
  "preprocessedOutputAiBytes" => report.fetch("preprocessedOutputAiBytes"),
  "preprocessedOutputPdfBytes" => report.fetch("preprocessedOutputPdfBytes"),
  "outsidePhotoMaskChangedPixels" =>
    report.dig("visual", "outsidePhotoMaskChangedPixels"),
)
