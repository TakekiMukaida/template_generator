#!/usr/bin/env ruby
# frozen_string_literal: true

# レイヤー状態復元前後の同一fixtureを300dpiで比較し、印刷結果が不変か確認する。

require "fileutils"
require "json"
require "open3"

ROOT = File.expand_path("..", __dir__)
PREDECESSOR_VERSION = "2026.07.26.5"
VERSION = "2026.07.26.6"
PREDECESSOR_EVIDENCE = File.join(
  ROOT,
  "work",
  "normal-03-#{PREDECESSOR_VERSION}-candidate",
  "evidence",
  "access-layout",
)
CANDIDATE_EVIDENCE = File.join(
  ROOT,
  "work",
  "normal-03-#{VERSION}-candidate",
  "evidence",
  "access-layout",
)
OUTPUT_DIR = File.join(
  ROOT,
  "work",
  "normal-03-#{VERSION}-candidate",
  "evidence",
  "layer-state-visual-comparison",
)
CASES = %w[
  walk-8-station-3
  walk-10-station-4
  walk-12-station-5
  walk-19-station-4
  walk-99-station-5
  eclair-komatsushima-301
  chisan-ichijoji-307
].freeze
KINDS = {
  "full" => "full-300dpi.png",
  "access" => "access-300dpi.png",
}.freeze
PAIRED_CASES = %w[
  walk-19-station-4
  walk-99-station-5
].freeze
PAIRED_JOBS_VARIANT = "layer-state-paired-jobs-r2"

def run!(*command)
  output, error, status = Open3.capture3(*command)
  return [output, error] if status.success?

  abort("command failed: #{command.join(' ')}\n#{output}\n#{error}")
end

def absolute_error_pixels(before, after)
  _output, error, status = Open3.capture3(
    "magick",
    "compare",
    "-metric",
    "AE",
    before,
    after,
    "null:",
  )
  abort("image comparison failed: #{error}") unless [0, 1].include?(status.exitstatus)

  Float(error.strip.split.first).round
end

abort("missing predecessor evidence: #{PREDECESSOR_EVIDENCE}") unless
  File.directory?(PREDECESSOR_EVIDENCE)
abort("missing candidate evidence: #{CANDIDATE_EVIDENCE}") unless
  File.directory?(CANDIDATE_EVIDENCE)
abort("refusing to overwrite comparison evidence: #{OUTPUT_DIR}") if
  File.exist?(OUTPUT_DIR)
FileUtils.mkdir_p(OUTPUT_DIR)

PAIRED_CASES.each do |case_id|
  [PREDECESSOR_VERSION, VERSION].each do |version|
    pdf = File.join(
      ROOT,
      "work",
      "normal-03-#{version}-candidate",
      PAIRED_JOBS_VARIANT,
      case_id,
      "output",
      "final_output.pdf",
    )
    abort("missing paired PDF: #{pdf}") unless File.file?(pdf)

    run!(
      "pdftoppm",
      "-png",
      "-r",
      "300",
      "-singlefile",
      pdf,
      File.join(OUTPUT_DIR, "#{version}-#{case_id}-full-300dpi"),
    )
  end
end

comparisons = CASES.flat_map do |case_id|
  KINDS.map do |kind, file_name|
    use_paired_full = kind == "full" && PAIRED_CASES.include?(case_id)
    before = if use_paired_full
      File.join(
        OUTPUT_DIR,
        "#{PREDECESSOR_VERSION}-#{case_id}-full-300dpi.png",
      )
    else
      File.join(PREDECESSOR_EVIDENCE, case_id, file_name)
    end
    after = if use_paired_full
      File.join(OUTPUT_DIR, "#{VERSION}-#{case_id}-full-300dpi.png")
    else
      File.join(CANDIDATE_EVIDENCE, case_id, file_name)
    end
    abort("missing predecessor image: #{before}") unless File.file?(before)
    abort("missing candidate image: #{after}") unless File.file?(after)

    {
      "caseId" => case_id,
      "kind" => kind,
      "predecessorImage" => before,
      "candidateImage" => after,
      "comparisonSource" =>
        use_paired_full ? "clean-paired-r2" : "original-fixture-pair",
      "absoluteErrorPixels" => absolute_error_pixels(before, after),
    }
  end
end

%w[eclair-komatsushima-301 chisan-ichijoji-307].each do |case_id|
  before = File.join(
    PREDECESSOR_EVIDENCE,
    case_id,
    "access-300dpi.png",
  )
  after = File.join(
    CANDIDATE_EVIDENCE,
    case_id,
    "access-300dpi.png",
  )
  run!(
    "magick",
    before,
    after,
    "-compose",
    "blend",
    "-define",
    "compose:args=50",
    "-composite",
    File.join(OUTPUT_DIR, "#{case_id}-overlay-50.png"),
  )
  run!(
    "magick",
    before,
    after,
    "-compose",
    "difference",
    "-composite",
    File.join(OUTPUT_DIR, "#{case_id}-absolute-diff.png"),
  )
end

status = comparisons.all? do |comparison|
  comparison.fetch("absoluteErrorPixels").zero?
end ? "pass" : "fail"
File.write(
  File.join(OUTPUT_DIR, "report.json"),
  "#{JSON.pretty_generate(
    {
      'status' => status,
      'predecessorVersion' => PREDECESSOR_VERSION,
      'version' => VERSION,
      'renderResolutionDpi' => 300,
      'comparisons' => comparisons,
    },
  )}\n",
)
puts "normal-03 layer-state visual comparison status=#{status}"
puts "comparisons=#{comparisons.length}"
