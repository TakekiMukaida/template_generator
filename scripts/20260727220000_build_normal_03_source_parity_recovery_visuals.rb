#!/usr/bin/env ruby
# frozen_string_literal: true

# normal-03 2026.07.27.1の300dpi比較証跡を生成する。

require "digest"
require "fileutils"
require "json"
require "open3"
require "pathname"

ROOT = Pathname(__dir__).parent
VERSION = ENV.fetch("NORMAL03_VERSION", "2026.07.27.1")
CANDIDATE = ROOT / "work/normal-03-#{VERSION}-candidate"
FIXTURE_JOBS = CANDIDATE / ENV.fetch(
  "NORMAL03_FIXTURE_OUTPUT_VARIANT",
  "local-layout-jobs-r2",
)
PROPERTY_JOBS = CANDIDATE / ENV.fetch(
  "NORMAL03_PROPERTY_OUTPUT_VARIANT",
  "local-layout-jobs",
)
EVIDENCE = CANDIDATE / "evidence/source-parity-recovery"
OUTPUT = ROOT / ENV.fetch(
  "NORMAL03_VISUAL_OUTPUT",
  "output/pdf/normal-03-source-parity-recovery-#{VERSION}",
)
SOURCE_FULL = ROOT /
  "work/normal-03-2026.07.26.4-candidate/evidence/access-layout/" \
  "comparison/source-full-300dpi.png"
BEFORE_FULL = ROOT /
  "work/normal-03-2026.07.26.6-candidate/evidence/access-layout/" \
  "eclair-komatsushima-301/full-300dpi.png"
CANDIDATE_AI = ROOT /
  "templates/normal-03/#{VERSION}/base_templete.ai"
EXPECTED_AI_SHA256 =
  "97eb6cb45eaba8477d06d24be0f6d1a059fc972ebe7638b3bf8b5f896d1f6589"
CASES = {
  "walk-8-station-3" => FIXTURE_JOBS,
  "walk-10-station-4" => FIXTURE_JOBS,
  "walk-12-station-5" => FIXTURE_JOBS,
  "walk-19-station-4" => FIXTURE_JOBS,
  "walk-99-station-5" => FIXTURE_JOBS,
  "eclair-komatsushima-301" => PROPERTY_JOBS,
  "chisan-ichijoji-307" => PROPERTY_JOBS,
}.freeze
CROPS = {
  "completion" => "900x360+470+55",
  "room-points" => "1390x420+780+1390",
  "roomtype-price" => "650x440+2070+1710",
  "access" => "620x330+0+1810",
}.freeze

def run!(*command)
  output, error, status = Open3.capture3(*command)
  return output if status.success?

  abort("command failed: #{command.join(' ')}\n#{output}\n#{error}")
end

def sha256(path)
  Digest::SHA256.file(path).hexdigest
end

def write_json(path, payload)
  path.write("#{JSON.pretty_generate(payload)}\n")
end

def crop(source, destination, geometry)
  run!(
    "magick",
    source.to_s,
    "-crop",
    geometry,
    "+repage",
    destination.to_s,
  )
end

def label(source, destination, text)
  run!(
    "magick",
    source.to_s,
    "-background",
    "white",
    "-gravity",
    "south",
    "-splice",
    "0x54",
    "-pointsize",
    "24",
    "-fill",
    "black",
    "-annotate",
    "+0+14",
    text,
    destination.to_s,
  )
end

abort("candidate AI is missing") unless CANDIDATE_AI.file?
abort("candidate AI SHA-256 mismatch") unless
  sha256(CANDIDATE_AI) == EXPECTED_AI_SHA256
abort("source visual is missing") unless SOURCE_FULL.file?
abort("before visual is missing") unless BEFORE_FULL.file?
abort("refusing to overwrite evidence: #{EVIDENCE}") if EVIDENCE.exist?
abort("refusing to overwrite output: #{OUTPUT}") if OUTPUT.exist?

FileUtils.mkdir_p(EVIDENCE)
FileUtils.mkdir_p(OUTPUT)

rendered = {}
CASES.each do |case_id, jobs_root|
  pdf = jobs_root / case_id / "output/final_output.pdf"
  abort("missing PDF: #{pdf}") unless pdf.file?

  case_evidence = EVIDENCE / case_id
  FileUtils.mkdir_p(case_evidence)
  full = case_evidence / "full-300dpi.png"
  run!(
    "pdftoppm",
    "-png",
    "-r",
    "300",
    "-singlefile",
    pdf.to_s,
    full.sub_ext("").to_s,
  )
  CROPS.each do |name, geometry|
    crop(full, case_evidence / "#{name}-300dpi.png", geometry)
  end
  rendered[case_id] = {
    "pdf" => pdf.relative_path_from(ROOT).to_s,
    "pdfSha256" => sha256(pdf),
    "full300Dpi" => full.relative_path_from(ROOT).to_s,
    "full300DpiSha256" => sha256(full),
  }
end

comparison = EVIDENCE / "comparison"
FileUtils.mkdir_p(comparison)
reference_visuals = {
  "source" => SOURCE_FULL,
  "before-2026.07.26.6" => BEFORE_FULL,
  "after-#{VERSION}" =>
    EVIDENCE / "eclair-komatsushima-301/full-300dpi.png",
  "after-chisan-#{VERSION}" =>
    EVIDENCE / "chisan-ichijoji-307/full-300dpi.png",
}
reference_visuals.each do |id, source|
  destination = comparison / "#{id}-full-300dpi.png"
  FileUtils.cp(source, destination)
  CROPS.each do |name, geometry|
    crop(
      destination,
      comparison / "#{id}-#{name}-300dpi.png",
      geometry,
    )
  end
end

full_labels = reference_visuals.keys.map do |id|
  labeled = comparison / "#{id}-full-labeled.png"
  run!(
    "magick",
    (comparison / "#{id}-full-300dpi.png").to_s,
    "-resize",
    "25%",
    "-background",
    "white",
    "-gravity",
    "south",
    "-splice",
    "0x54",
    "-pointsize",
    "24",
    "-fill",
    "black",
    "-annotate",
    "+0+14",
    id,
    labeled.to_s,
  )
  labeled
end
run!(
  "magick",
  *full_labels.map(&:to_s),
  "+append",
  (OUTPUT / "normal-03-full-source-before-after-300dpi.png").to_s,
)

CROPS.keys.each do |crop_name|
  labels = reference_visuals.keys.map do |id|
    labeled = comparison / "#{id}-#{crop_name}-labeled.png"
    label(
      comparison / "#{id}-#{crop_name}-300dpi.png",
      labeled,
      id,
    )
    labeled
  end
  run!(
    "magick",
    *labels.map(&:to_s),
    "+append",
    (OUTPUT / "normal-03-#{crop_name}-source-before-after-300dpi.png").to_s,
  )
end

before = comparison / "before-2026.07.26.6-full-300dpi.png"
after = comparison / "after-#{VERSION}-full-300dpi.png"
run!(
  "magick",
  before.to_s,
  after.to_s,
  "-evaluate-sequence",
  "mean",
  (OUTPUT / "normal-03-eclair-before-after-overlay-50.png").to_s,
)
run!(
  "magick",
  before.to_s,
  after.to_s,
  "-compose",
  "difference",
  "-composite",
  "-auto-level",
  (OUTPUT / "normal-03-eclair-before-after-absolute-diff.png").to_s,
)

fixture_labels = %w[
  walk-8-station-3
  walk-10-station-4
  walk-12-station-5
  walk-19-station-4
  walk-99-station-5
].map do |case_id|
  labeled = EVIDENCE / "#{case_id}-access-labeled.png"
  label(
    EVIDENCE / case_id / "access-300dpi.png",
    labeled,
    case_id,
  )
  labeled
end
run!(
  "magick",
  *fixture_labels.map(&:to_s),
  "+append",
  (OUTPUT / "normal-03-access-fixtures-300dpi.png").to_s,
)

%w[eclair-komatsushima-301 chisan-ichijoji-307].each do |case_id|
  FileUtils.cp(
    CASES.fetch(case_id) / case_id / "output/final_output.pdf",
    OUTPUT / "normal-03-#{case_id}.pdf",
  )
  FileUtils.cp(
    EVIDENCE / case_id / "full-300dpi.png",
    OUTPUT / "normal-03-#{case_id}-300dpi.png",
  )
end

write_json(
  EVIDENCE / "visual-report.json",
  {
    "status" => "pass",
    "version" => VERSION,
    "dpi" => 300,
    "candidateAiSha256" => EXPECTED_AI_SHA256,
    "source" => SOURCE_FULL.relative_path_from(ROOT).to_s,
    "before" => BEFORE_FULL.relative_path_from(ROOT).to_s,
    "rendered" => rendered,
    "crops" => CROPS,
    "outputDirectory" => OUTPUT.relative_path_from(ROOT).to_s,
  },
)

puts "normal-03 #{VERSION} visual evidence status=pass"
puts "cases=#{CASES.length}"
puts "output=#{OUTPUT}"
