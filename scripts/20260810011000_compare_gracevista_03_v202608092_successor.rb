#!/usr/bin/env ruby
# frozen_string_literal: true

# renovation summary policy変更前後の共通15ケースを意味・視覚比較する。

require "fileutils"
require "json"
require "open3"
require "pathname"

ROOT = Pathname(__dir__).parent
BEFORE_VERSION = "2026.08.09.1"
AFTER_VERSION = "2026.08.09.2"
BEFORE_ROOT = ROOT.join(
  "work/gracevista-3-#{BEFORE_VERSION}-candidate/evidence/gate3/jobs",
)
AFTER_ROOT = ROOT.join(
  "work/gracevista-3-#{AFTER_VERSION}-candidate/evidence/gate3/jobs",
)
OUTPUT_DIR = ROOT.join(
  "work/gracevista-3-#{AFTER_VERSION}-candidate/evidence/predecessor-regression",
)
SUMMARY_PATH = OUTPUT_DIR.join("summary.json")
CASE_IDS = %w[
  source
  vm-point1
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
  equipment-unknown
  repeat-a
  repeat-b
].freeze

def parse_json(path)
  JSON.parse(path.read.gsub("\u001f", "\\u001f"))
end

def deep_copy(value)
  Marshal.load(Marshal.dump(value))
end

def normalize_paths(value)
  case value
  when Hash
    value.transform_values { |child| normalize_paths(child) }
  when Array
    value.map { |child| normalize_paths(child) }
  when String
    value
      .gsub(
        /gracevista-3-2026\.08\.09\.[12]-candidate/,
        "gracevista-3-<version>-candidate",
      )
      .gsub(
        /gracevista-3-2026\.08\.09\.[12]-[a-z0-9-]+-local-gate3/,
        "gracevista-3-<version>-<case>-local-gate3",
      )
  else
    value
  end
end

def normalize_policy(payload)
  target = payload.fetch("textBounds", []).find do |entry|
    entry.fetch("name") == "renovation_summary_inline"
  end
  if target
    target.fetch("layoutPolicy")["displayValueNormalization"] =
      "<renovation-summary-normalization-policy>"
  end
  payload
end

def normalize_input(payload)
  normalized = normalize_policy(deep_copy(payload))
  normalized.delete("generatedAt")
  normalized["layoutPolicyJson"] = "<layout-policy-path>"
  normalized["runtimeCommit"] = "<runtime-commit>"
  normalized["sourceAi"] = "<source-ai-path>"
  normalized["outputPurpose"] = "<output-purpose>" if
    normalized.key?("outputPurpose")
  normalize_paths(normalized)
end

def normalize_output(payload)
  normalized = deep_copy(payload)
  normalized.delete("generatedAt")
  normalized.delete("timing")
  item = normalized.fetch("items", {}).fetch(
    "renovation_summary_inline",
    nil,
  )
  if item
    layout_policy = item.dig("appliedStyle", "layoutPolicy")
    if layout_policy
      layout_policy["displayValueNormalization"] =
        "<renovation-summary-normalization-policy>"
    end
    normalization = item["displayValueNormalization"]
    if normalization
      normalization["appliedRule"] = "<renovation-summary-rule>"
      normalization["source"] = "<renovation-summary-source>"
    end
  end
  normalize_paths(normalized)
end

def normalize_log(path)
  path.read.gsub("\r", "\n").lines.map(&:strip).reject do |line|
    line.start_with?("start ") || line.start_with?("[TIME]") || line.empty?
  end.map do |line|
    line
      .gsub(
        /gracevista-3-2026\.08\.09\.[12]-candidate/,
        "gracevista-3-<version>-candidate",
      )
      .gsub(
        /gracevista_renovation_summary_inline_v[12]/,
        "<renovation-summary-rule>",
      )
      .gsub(
        /source=canonical property_type.*$/,
        "source=<renovation-summary-source>",
      )
  end
end

def render(path, output)
  FileUtils.mkdir_p(output.dirname)
  prefix = output.to_s.delete_suffix(".png")
  _stdout, stderr, status = Open3.capture3(
    "pdftoppm", "-png", "-r", "300", "-singlefile",
    path.to_s, prefix,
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
  abort("missing case: #{case_id}") unless before.directory? && after.directory?

  before_input = parse_json(before.join("input/adjusted_text_bounds.json"))
  after_input = parse_json(after.join("input/adjusted_text_bounds.json"))
  before_policy = before_input
    .fetch("textBounds")
    .find { |entry| entry.fetch("name") == "renovation_summary_inline" }
    .dig("layoutPolicy", "displayValueNormalization")
  after_policy = after_input
    .fetch("textBounds")
    .find { |entry| entry.fetch("name") == "renovation_summary_inline" }
    .dig("layoutPolicy", "displayValueNormalization")
  visual = OUTPUT_DIR.join(case_id)
  before_ai_png = visual.join("before-ai.png")
  after_ai_png = visual.join("after-ai.png")
  before_pdf_png = visual.join("before-pdf.png")
  after_pdf_png = visual.join("after-pdf.png")
  success_case = case_id != "equipment-unknown"
  if success_case
    render(before.join("output/final_output.ai"), before_ai_png)
    render(after.join("output/final_output.ai"), after_ai_png)
    render(before.join("output/final_output.pdf"), before_pdf_png)
    render(after.join("output/final_output.pdf"), after_pdf_png)
  end
  result = {
    "caseId" => case_id,
    "normalizationRuleBefore" => before_policy.fetch("rule"),
    "normalizationRuleAfter" => after_policy.fetch("rule"),
    "inputExpectedDifferenceOnly" =>
      normalize_input(before_input) == normalize_input(after_input),
    "logNormalizedIdentical" =>
      normalize_log(before.join("output/inject_content_to_final_output.log")) ==
        normalize_log(after.join("output/inject_content_to_final_output.log")),
    "outputJsonNormalizedIdentical" => if success_case
      normalize_output(parse_json(before.join("output/adjusted_text_bounds.json"))) ==
        normalize_output(parse_json(after.join("output/adjusted_text_bounds.json")))
    else
      true
    end,
    "outputAiRasterAe" => success_case ?
      raster_ae(before_ai_png, after_ai_png) : 0,
    "outputPdfRasterAe" => success_case ?
      raster_ae(before_pdf_png, after_pdf_png) : 0,
  }
  result["pass"] =
    result.fetch("normalizationRuleBefore") ==
      "gracevista_renovation_summary_inline_v1" &&
    result.fetch("normalizationRuleAfter") ==
      "gracevista_renovation_summary_inline_v2" &&
    result.fetch("inputExpectedDifferenceOnly") &&
    result.fetch("logNormalizedIdentical") &&
    result.fetch("outputJsonNormalizedIdentical") &&
    result.fetch("outputAiRasterAe").zero? &&
    result.fetch("outputPdfRasterAe").zero?
  result
end

summary = {
  "schemaVersion" => 1,
  "status" => results.all? { |result| result.fetch("pass") } ? "pass" : "fail",
  "beforeVersion" => BEFORE_VERSION,
  "afterVersion" => AFTER_VERSION,
  "expectedChange" =>
    "renovation_summary_inline.displayValueNormalization: v1 -> v2",
  "acceptedEvidenceMetadataChanges" => %w[
    generatedAt
    layoutPolicyJson
    runtimeCommit
    sourceAi
    outputPurpose
    normalizationRule
    normalizationSource
  ],
  "commonCaseCount" => results.length,
  "cases" => results,
  "releaseReady" => false,
}
FileUtils.mkdir_p(OUTPUT_DIR)
SUMMARY_PATH.write("#{JSON.pretty_generate(summary)}\n")
puts JSON.pretty_generate(
  "status" => summary.fetch("status"),
  "caseCount" => results.length,
  "failedCases" => results.reject { |result| result.fetch("pass") }.map { |result|
    result.fetch("caseId")
  },
  "aiRasterAeTotal" => results.sum { |result| result.fetch("outputAiRasterAe") },
  "pdfRasterAeTotal" => results.sum { |result| result.fetch("outputPdfRasterAe") },
)
exit(summary.fetch("status") == "pass" ? 0 : 1)
