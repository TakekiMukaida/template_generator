#!/usr/bin/env ruby
# frozen_string_literal: true

# API入力検証変更前後の同一payload成果物を、時刻情報を除外して比較する。

require "digest"
require "fileutils"
require "json"
require "open3"
require "pathname"

ROOT = Pathname(__dir__).parent
VERSION = "2026.08.08.1"
EVIDENCE_ROOT = ROOT.join("work/gracevista-3-#{VERSION}-candidate/evidence")
BEFORE_ROOT = EVIDENCE_ROOT.join(
  "gate3-failed-direct-jsx-malformed-case-20260808/jobs",
)
AFTER_ROOT = EVIDENCE_ROOT.join("gate3/jobs")
OUTPUT_DIR = EVIDENCE_ROOT.join("api-boundary-regression")
SUMMARY_PATH = OUTPUT_DIR.join("summary.json")
CASE_IDS = %w[
  source
  normal-renovation
  reform
  long
  empty
  life-0
  life-1
  life-2
  life-3
  life-4
  life-5
].freeze

def sha256(path)
  Digest::SHA256.file(path).hexdigest
end

def normalize_adjusted(path)
  sanitized = path.read.gsub("\u001f") { "\\u001f" }
  payload = JSON.parse(sanitized)
  payload.delete("generatedAt")
  payload.delete("timing")
  payload
end

def normalize_log(path)
  path.read.gsub("\r", "\n").lines.map(&:strip).reject do |line|
    line.start_with?("start ") || line.start_with?("[TIME]") || line.empty?
  end
end

def render(path, output)
  FileUtils.mkdir_p(output.dirname)
  prefix = output.to_s.delete_suffix(".png")
  _stdout, stderr, status = Open3.capture3(
    "pdftoppm", "-png", "-r", "300", "-singlefile", path.to_s, prefix,
  )
  raise "render failed: #{path}: #{stderr}" unless status.success? && output.file?
end

def raster_ae(before, after)
  _stdout, stderr, status = Open3.capture3(
    "compare", "-metric", "AE", before.to_s, after.to_s, "null:",
  )
  raise "compare failed: #{stderr}" unless status.success? || status.exitstatus == 1

  stderr[/\((\d+)\)/, 1]&.to_i || stderr.strip.to_i
end

abort("summary already exists: #{SUMMARY_PATH}") if SUMMARY_PATH.exist?
results = CASE_IDS.map do |case_id|
  before = BEFORE_ROOT.join(case_id)
  after = AFTER_ROOT.join(case_id)
  abort("missing comparison case: #{case_id}") unless before.directory? && after.directory?

  visual = OUTPUT_DIR.join(case_id)
  before_ai_png = visual.join("before-ai.png")
  after_ai_png = visual.join("after-ai.png")
  before_pdf_png = visual.join("before-pdf.png")
  after_pdf_png = visual.join("after-pdf.png")
  render(before.join("output/final_output.ai"), before_ai_png)
  render(after.join("output/final_output.ai"), after_ai_png)
  render(before.join("output/final_output.pdf"), before_pdf_png)
  render(after.join("output/final_output.pdf"), after_pdf_png)

  input_before = before.join("input/adjusted_text_bounds.json")
  input_after = after.join("input/adjusted_text_bounds.json")
  result = {
    "caseId" => case_id,
    "inputJsonSha256Before" => sha256(input_before),
    "inputJsonSha256After" => sha256(input_after),
    "inputJsonByteIdentical" => sha256(input_before) == sha256(input_after),
    "outputJsonNormalizedIdentical" =>
      normalize_adjusted(before.join("output/adjusted_text_bounds.json")) ==
        normalize_adjusted(after.join("output/adjusted_text_bounds.json")),
    "logNormalizedIdentical" =>
      normalize_log(before.join("output/inject_content_to_final_output.log")) ==
        normalize_log(after.join("output/inject_content_to_final_output.log")),
    "outputAiSha256Before" => sha256(before.join("output/final_output.ai")),
    "outputAiSha256After" => sha256(after.join("output/final_output.ai")),
    "outputAiRasterAe" => raster_ae(before_ai_png, after_ai_png),
    "outputPdfSha256Before" => sha256(before.join("output/final_output.pdf")),
    "outputPdfSha256After" => sha256(after.join("output/final_output.pdf")),
    "outputPdfRasterAe" => raster_ae(before_pdf_png, after_pdf_png),
  }
  result["pass"] =
    result.fetch("inputJsonByteIdentical") &&
    result.fetch("outputJsonNormalizedIdentical") &&
    result.fetch("logNormalizedIdentical") &&
    result.fetch("outputAiRasterAe").zero? &&
    result.fetch("outputPdfRasterAe").zero?
  result
end

summary = {
  "schemaVersion" => 1,
  "status" => results.all? { |result| result.fetch("pass") } ? "pass" : "fail",
  "version" => VERSION,
  "beforeRuntimeCommit" => "6a5490e32a79a462b99ead44d364e862ad4f92e6",
  "afterRuntimeCommit" => "9f9f7fb8c70b0dad42f0f76d0e24f9006d6b91f7",
  "illustratorRuntimeChanged" => false,
  "cases" => results,
  "releaseReady" => false,
}
FileUtils.mkdir_p(OUTPUT_DIR)
SUMMARY_PATH.write("#{JSON.pretty_generate(summary)}\n")
puts JSON.pretty_generate(
  "status" => summary.fetch("status"),
  "caseCount" => results.length,
  "aiRasterAeTotal" => results.sum { |result| result.fetch("outputAiRasterAe") },
  "pdfRasterAeTotal" => results.sum { |result| result.fetch("outputPdfRasterAe") },
)
exit(summary.fetch("status") == "pass" ? 0 : 1)
