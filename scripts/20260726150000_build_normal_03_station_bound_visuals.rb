#!/usr/bin/env ruby
# frozen_string_literal: true

require "fileutils"
require "open3"
require "pathname"

ROOT = Pathname(__dir__).parent
VERSION = ENV.fetch("NORMAL03_VERSION", "2026.07.26.2")
CANDIDATE = ROOT / "work/normal-03-#{VERSION}-candidate"
JOBS = CANDIDATE / "access-layout-jobs"
EVIDENCE = CANDIDATE / "evidence/access-layout"
OUTPUT = ROOT / ENV.fetch(
  "NORMAL03_VISUAL_OUTPUT",
  "output/pdf/normal-03-access-layout-base-shift-20260726",
)
PREVIOUS_EVIDENCE = ROOT /
  "work/normal-03-2026.07.26.1-candidate/evidence/access-layout"
CASES = %w[
  walk-8-station-3
  walk-10-station-4
  walk-12-station-5
  walk-19-station-4
  walk-99-station-5
  eclair-komatsushima-301
  chisan-ichijoji-307
].freeze
FIXTURE_LABELS = {
  "walk-8-station-3" => "Source / 8 min / 3 chars",
  "walk-10-station-4" => "10 min / 4 chars",
  "walk-12-station-5" => "12 min / 5 chars",
  "walk-19-station-4" => "19 min / 4 chars",
  "walk-99-station-5" => "99 min / 5 chars",
}.freeze

def run!(*command)
  output, error, status = Open3.capture3(*command)
  return output if status.success?

  abort(
    "command failed: #{command.join(' ')}\n#{output}\n#{error}",
  )
end

def labeled_image(source, destination, label)
  run!(
    "magick",
    source.to_s,
    "-background",
    "white",
    "-gravity",
    "south",
    "-splice",
    "0x44",
    "-pointsize",
    "20",
    "-fill",
    "black",
    "-annotate",
    "+0+10",
    label,
    destination.to_s,
  )
end

abort("missing jobs: #{JOBS}") unless JOBS.directory?
abort("refusing to overwrite evidence: #{EVIDENCE}") if EVIDENCE.exist?
abort("refusing to overwrite output: #{OUTPUT}") if OUTPUT.exist?

FileUtils.mkdir_p(EVIDENCE)
FileUtils.mkdir_p(OUTPUT)

CASES.each do |case_id|
  pdf = JOBS / case_id / "output/final_output.pdf"
  abort("missing PDF: #{pdf}") unless pdf.file?

  case_evidence = EVIDENCE / case_id
  FileUtils.mkdir_p(case_evidence)
  full_prefix = case_evidence / "full-300dpi"
  run!(
    "pdftoppm",
    "-png",
    "-r",
    "300",
    "-singlefile",
    pdf.to_s,
    full_prefix.to_s,
  )
  run!(
    "magick",
    (case_evidence / "full-300dpi.png").to_s,
    "-crop",
    "620x330+0+1810",
    "+repage",
    (case_evidence / "access-300dpi.png").to_s,
  )
end

comparison = EVIDENCE / "comparison"
FileUtils.mkdir_p(comparison)
%w[
  source-access-300dpi.png
  source-full-300dpi.png
  eclair-before-access-300dpi.png
  eclair-before-full-300dpi.png
  chisan-before-access-300dpi.png
  chisan-before-full-300dpi.png
].each do |filename|
  source = PREVIOUS_EVIDENCE / "comparison" / filename
  abort("missing previous comparison: #{source}") unless source.file?

  FileUtils.cp(source, comparison / filename)
end

fixture_labels = FIXTURE_LABELS.map do |case_id, label|
  labeled = EVIDENCE / "#{case_id}-labeled.png"
  labeled_image(EVIDENCE / case_id / "access-300dpi.png", labeled, label)
  labeled
end
run!(
  "magick",
  *fixture_labels.map(&:to_s),
  "+append",
  (OUTPUT / "normal-03-access-fixtures-base-shift-300dpi.png").to_s,
)

comparison_specs = [
  [comparison / "source-access-300dpi.png", "Source / Sumikawa"],
  [comparison / "eclair-before-access-300dpi.png", "Before / Eclair"],
  [
    EVIDENCE / "eclair-komatsushima-301/access-300dpi.png",
    "After / Eclair",
  ],
  [comparison / "chisan-before-access-300dpi.png", "Before / Chisan"],
  [
    EVIDENCE / "chisan-ichijoji-307/access-300dpi.png",
    "After / Chisan",
  ],
]
comparison_labels = comparison_specs.each_with_index.map do |(source, label), index|
  labeled = EVIDENCE / "comparison-#{index + 1}-labeled.png"
  labeled_image(source, labeled, label)
  labeled
end
run!(
  "magick",
  *comparison_labels.map(&:to_s),
  "+append",
  (OUTPUT / "normal-03-access-source-before-after-base-shift-300dpi.png").to_s,
)

{
  "eclair" => [
    comparison / "eclair-before-access-300dpi.png",
    EVIDENCE / "eclair-komatsushima-301/access-300dpi.png",
  ],
  "chisan" => [
    comparison / "chisan-before-access-300dpi.png",
    EVIDENCE / "chisan-ichijoji-307/access-300dpi.png",
  ],
}.each do |name, (before, after)|
  run!(
    "magick",
    before.to_s,
    after.to_s,
    "-compose",
    "blend",
    "-define",
    "compose:args=50",
    "-composite",
    (OUTPUT / "#{name}-access-before-after-overlay-50.png").to_s,
  )
  run!(
    "magick",
    before.to_s,
    after.to_s,
    "-compose",
    "difference",
    "-composite",
    "-auto-level",
    (OUTPUT / "#{name}-access-before-after-absolute-diff.png").to_s,
  )
end

%w[eclair-komatsushima-301 chisan-ichijoji-307].each do |case_id|
  FileUtils.cp(
    JOBS / case_id / "output/final_output.pdf",
    OUTPUT / "normal-03-#{case_id}-base-shift.pdf",
  )
  FileUtils.cp(
    EVIDENCE / case_id / "full-300dpi.png",
    OUTPUT / "normal-03-#{case_id}-base-shift-300dpi.png",
  )
end

full_labels = %w[eclair-komatsushima-301 chisan-ichijoji-307].map do |case_id|
  labeled = EVIDENCE / "#{case_id}-full-labeled.png"
  run!(
    "magick",
    (EVIDENCE / case_id / "full-300dpi.png").to_s,
    "-resize",
    "25%",
    "-background",
    "white",
    "-gravity",
    "south",
    "-splice",
    "0x44",
    "-pointsize",
    "20",
    "-fill",
    "black",
    "-annotate",
    "+0+10",
    case_id,
    labeled.to_s,
  )
  labeled
end
run!(
  "magick",
  *full_labels.map(&:to_s),
  "+append",
  (OUTPUT / "normal-03-real-properties-overview-base-shift.png").to_s,
)

puts "built normal-03 #{VERSION} station-bound visual evidence"
puts "output=#{OUTPUT}"
