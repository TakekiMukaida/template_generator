#!/usr/bin/env ruby
# frozen_string_literal: true

# residential側のimmutable predecessorからnormal-03の視覚修正candidateを組み立てる。

require "digest"
require "fileutils"
require "json"
require "open3"
require "optparse"
require "pathname"
require_relative "../lib/normal_03_visual_fixes"
require_relative "../lib/residential_flyer_local"

ROOT = Pathname.new(__dir__).parent.expand_path
PATCH_JSX = ROOT.join("scripts/20260720_patch_normal_03_visual_fixes.jsx")

options = {
  execute_illustrator: false,
  resume_existing: false,
  timeout: 900,
}

OptionParser.new do |parser|
  parser.banner = <<~TEXT
    Usage: ruby scripts/20260720_build_normal03_visual_fix_candidate.rb \
      --source-dir DIR --candidate-dir DIR [--execute-illustrator]
  TEXT
  parser.on("--source-dir DIR", "2026.07.20.1 bundle") { |value| options[:source_dir] = value }
  parser.on("--candidate-dir DIR", "new 2026.07.20.2 bundle") do |value|
    options[:candidate_dir] = value
  end
  parser.on("--execute-illustrator", "run the template-specific Illustrator patch") do
    options[:execute_illustrator] = true
  end
  parser.on("--resume-existing", "finalize an already patched candidate") do
    options[:resume_existing] = true
  end
  parser.on("--timeout SECONDS", Integer, "Illustrator timeout (default: 900)") do |value|
    options[:timeout] = value
  end
end.parse!

abort("--source-dir is required") unless options[:source_dir]
abort("--candidate-dir is required") unless options[:candidate_dir]

source_dir = Pathname.new(options[:source_dir]).expand_path
candidate_dir = Pathname.new(options[:candidate_dir]).expand_path
abort("source bundle is missing: #{source_dir}") unless source_dir.directory?
if candidate_dir.exist? && !options[:resume_existing]
  abort("candidate already exists: #{candidate_dir}")
end
if !candidate_dir.exist? && options[:resume_existing]
  abort("candidate is missing: #{candidate_dir}")
end
abort("patch JSX is missing: #{PATCH_JSX}") unless PATCH_JSX.file?

def read_json(path)
  JSON.parse(path.read)
end

def write_json(path, payload)
  FileUtils.mkdir_p(path.dirname)
  path.write(JSON.pretty_generate(payload) + "\n")
end

def sha256(path)
  Digest::SHA256.file(path).hexdigest
end

def manifest_entries(manifest)
  manifest.fetch("files").merge(manifest.fetch("sidecarFiles", {}))
end

source_manifest_path = source_dir.join("manifest.json")
abort("source manifest is missing") unless source_manifest_path.file?
source_manifest = read_json(source_manifest_path)
unless source_manifest["version"] == Normal03VisualFixes::SOURCE_VERSION
  abort("unexpected source version: #{source_manifest['version']}")
end

patch_config_path = candidate_dir.join("visual-fix.config.json")
unless options[:resume_existing]
  source_entries = manifest_entries(source_manifest)
  source_entries.each do |relative_path, expected_sha256|
    next unless Normal03VisualFixes.source_asset_path?(relative_path)

    source_path = source_dir.join(relative_path)
    abort("source file is missing: #{source_path}") unless source_path.file?
    abort("source SHA mismatch: #{relative_path}") unless sha256(source_path) == expected_sha256

    destination_path = candidate_dir.join(relative_path)
    FileUtils.mkdir_p(destination_path.dirname)
    FileUtils.cp(source_path, destination_path, preserve: true)
  end

  policy_path = candidate_dir.join("text_layout_policy.config.json")
  write_json(policy_path, Normal03VisualFixes.center_walking_time(read_json(policy_path)))

  quality_patch_path = candidate_dir.join("quality-patch.config.json")
  if quality_patch_path.file?
    quality_patch = read_json(quality_patch_path)
    quality_patch["priceFont"] = Normal03VisualFixes::PRICE_POSTSCRIPT_NAME
    write_json(quality_patch_path, quality_patch)
  end

  write_json(
    patch_config_path,
    Normal03VisualFixes.illustrator_patch_config(
      input_ai: "base_templete.ai",
      output_ai: "base_templete.ai",
      report_json: "evidence/visual-fix-report.json",
    ),
  )

  release_notes_path = candidate_dir.join("release-notes.md")
  release_notes_path.write(<<~MARKDOWN)
    # normal-03-v1 #{Normal03VisualFixes::CANDIDATE_VERSION}

    - 価格を周囲の数値と同じ `#{Normal03VisualFixes::PRICE_POSTSCRIPT_NAME}` へ統一し、
      横比率を#{Normal03VisualFixes::PRICE_HORIZONTAL_SCALE_PERCENT}%として論理枠内へ収める。
    - `life_information_distance` の論理枠右端を
      #{Normal03VisualFixes::LIFE_INFORMATION_DISTANCE_RIGHT_EXPANSION_PT}pt 広げ、リーダー点を増やす。
    - 同論理枠の左端も
      #{Normal03VisualFixes::LIFE_INFORMATION_DISTANCE_LEFT_EXPANSION_PT}pt 広げ、
      各行の名前幅に応じてリーダー点数を変えられるようにする。
    - `walking_time.verticalAlign` を `MIDDLE` に戻し、2桁の徒歩分数を枠中央へ配置する。
    - `walking_time` の論理枠を
      #{Normal03VisualFixes::WALKING_TIME_DOWNWARD_OFFSET_PT}pt下げ、表示位置を補正する。
    - `2026.07.20.1` の4写真枠 `preserveFullSource` は維持する。
    - Blob upload、DB参照変更、DEV/PROD有効化はこのcandidate準備に含めない。
  MARKDOWN
end

if options[:execute_illustrator]
  escaped_jsx = ResidentialFlyerLocal.escape_apple_script_string(PATCH_JSX)
  escaped_config = ResidentialFlyerLocal.escape_apple_script_string(patch_config_path)
  apple_script = <<~APPLESCRIPT
    with timeout of #{Integer(options[:timeout])} seconds
      tell application id "com.adobe.illustrator" to do javascript \
        (POSIX file "#{escaped_jsx}") with arguments {"#{escaped_config}"}
    end timeout
  APPLESCRIPT
  stdout, stderr, status = Open3.capture3("osascript", "-e", apple_script)
  abort([stdout, stderr].reject(&:empty?).join("\n")) unless status.success?
  report_path = candidate_dir.join("evidence/visual-fix-report.json")
  abort("Illustrator report is missing") unless report_path.file?
  abort("Illustrator patch failed") unless read_json(report_path)["status"] == "pass"
elsif !options[:resume_existing]
  puts "ILLUSTRATOR_READY"
end

core_names = %w[
  base_templete.ai
  text_layout_policy.config.json
  image_replace.config.json
  thumbnail.jpg
]
sidecar_names = Dir.children(candidate_dir).sort.select do |name|
  path = candidate_dir.join(name)
  path.file? && !core_names.include?(name) && name != "manifest.json"
end

manifest = {
  "templateId" => "normal-03-v1",
  "version" => Normal03VisualFixes::CANDIDATE_VERSION,
  "sourceVersion" => Normal03VisualFixes::SOURCE_VERSION,
  "sourceCommit" => "PENDING_CLEAN_ASSET_COMMIT",
  "schemaVersion" => 2,
  "files" => core_names.to_h { |name| [name, sha256(candidate_dir.join(name))] },
  "sidecarFiles" => sidecar_names.to_h { |name| [name, sha256(candidate_dir.join(name))] },
  "sourceAssetProvenance" => {
    "templateId" => source_manifest.fetch("templateId"),
    "version" => source_manifest.fetch("version"),
    "bundlePath" =>
      "residential-flyer/storage/blob-assets/templates/#{source_dir.basename}",
    "bundleManifestSha256" => sha256(source_manifest_path),
    "canonicalRole" => "residential_immutable_predecessor",
    "copyMode" => "verified-copy-then-template-specific-illustrator-and-sidecar-patch",
    "changedFilePaths" => %w[
      base_templete.ai
      text_layout_policy.config.json
      quality-patch.config.json
      visual-fix.config.json
      release-notes.md
      manifest.json
      evidence/**
    ],
  },
  "releaseEligibility" => false,
  "releaseReady" => false,
  "releaseState" => "candidate_pending_regenerated_sidecars_and_quality_gates",
  "knownGateFailures" => [
    "generated text bounds and metadata have not been refreshed",
    "normal-03 strict visual and VM gates have not been completed",
  ],
  "evidence" => {
    "visualFix" => "evidence/visual-fix-report.json",
  },
  "allowedNextStep" => "regenerate sidecars and run local/VM quality gates only",
}
write_json(candidate_dir.join("manifest.json"), manifest)

puts "candidate prepared: #{candidate_dir}"
puts "base AI SHA-256: #{sha256(candidate_dir.join('base_templete.ai'))}"
