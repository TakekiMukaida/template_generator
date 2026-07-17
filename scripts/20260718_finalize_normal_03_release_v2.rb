#!/usr/bin/env ruby
# frozen_string_literal: true

require "digest"
require "fileutils"
require "json"
require "open3"
require "optparse"
require "pathname"

ROOT = Pathname.new(__dir__).parent.expand_path.freeze
TEMPLATE_ID = "normal-03-v1"
VERSION = "2026.07.18.1"
REQUIRED_NAMES = %w[
  property_version property_type is_it_done completion_date price room_size room_type
  life_information_distance life_information_name walking_time station_name line railway
  detail point3 point2 point1 room_name
].freeze
REQUIRED_FONTS = %w[
  KinutaMaruMaruGCSrStdN-R KozGoPr6N-Medium KozGoPro-Regular SourceHanSansJP-Normal
].freeze
REQUIRED_PHOTOS = %w[img_living img_kitchen img_bathroom img_powderroom].freeze
REQUIRED_LAYERS = ["テキスト", "__text_bounds_debug__", "背景", "間取り"].freeze

class FinalizeError < StandardError; end

def sha256(path)
  Digest::SHA256.file(path).hexdigest
end

def read_json(path)
  JSON.parse(path.read)
rescue JSON::ParserError => error
  raise FinalizeError, "invalid JSON #{path}: #{error.message}"
end

def write_json(path, value)
  path.dirname.mkpath
  path.write(JSON.pretty_generate(value) + "\n")
end

def escape_apple_script(value)
  value.to_s.gsub("\\", "\\\\").gsub('"', '\\"')
end

def run_illustrator(jsx_path, config_path)
  script = <<~APPLESCRIPT
    with timeout of 600 seconds
      tell application id "com.adobe.illustrator" to do javascript (POSIX file "#{escape_apple_script(jsx_path)}") with arguments {"#{escape_apple_script(config_path)}"}
    end timeout
  APPLESCRIPT
  stdout, stderr, status = Open3.capture3("osascript", "-e", script)
  return stdout if status.success?

  raise FinalizeError, "Illustrator inspection failed:\n#{[stdout, stderr].reject(&:empty?).join("\n")}"
end

def assert!(condition, message)
  raise FinalizeError, message unless condition
end

def current_commit
  stdout, stderr, status = Open3.capture3("git", "-C", ROOT.to_s, "rev-parse", "HEAD")
  raise FinalizeError, "cannot resolve source commit: #{stderr}" unless status.success?

  stdout.strip
end

def build_configs(build_dir)
  qa = build_dir.join("qa")
  output_ai = build_dir.join("output/base_templete.ai")
  policy = build_dir.join("release-staging", TEMPLATE_ID, VERSION, "text_layout_policy.config.json")
  export_config = qa.join("gate1-export-text-bounds.config.json")
  audit_config = qa.join("gate1-ai-audit.config.json")
  style_config = qa.join("gate1-text-style-audit.config.json")
  write_json(
    export_config,
    {
      "inputAi" => output_ai.to_s,
      "outputJson" => qa.join("base_text_bounds.json").to_s,
      "layoutPolicyJson" => policy.to_s,
      "targetLayer" => "__text_bounds_debug__",
      "requireName" => true,
      "closeDocumentAfterExport" => true,
      "quitAppAtEnd" => false,
      "logFile" => qa.join("export_text_bounds.log").to_s
    }
  )
  write_json(
    audit_config,
    {
      "inputAi" => output_ai.to_s,
      "outputJson" => qa.join("gate1-ai-audit.json").to_s,
      "requiredCanonicalNames" => REQUIRED_NAMES,
      "requiredPostScriptNames" => REQUIRED_FONTS,
      "requiredLayers" => REQUIRED_LAYERS,
      "targetLayer" => "__text_bounds_debug__",
      "requiredPhotoNames" => REQUIRED_PHOTOS,
      "planLayer" => "間取り"
    }
  )
  write_json(
    style_config,
    {
      "documents" => [{"label" => "normal-03-v1-2026.07.18.1", "inputAi" => output_ai.to_s}],
      "names" => REQUIRED_NAMES,
      "outputJson" => qa.join("gate1-text-style-audit.json").to_s
    }
  )
  [export_config, audit_config, style_config]
end

def validate_derived_bounds!(path)
  document = read_json(path)
  names = document.fetch("textBounds").map { |entry| entry.fetch("name") }
  assert!(names.sort == REQUIRED_NAMES.sort, "derived base_text_bounds does not contain exact canonical 18")
  assert!(names.length == names.uniq.length, "derived base_text_bounds contains duplicate names")
  document
end

def stage_release!(build_dir, source_commit)
  stage = build_dir.join("release-staging", TEMPLATE_ID, VERSION)
  target = ROOT.join("templates", TEMPLATE_ID, VERSION)
  assert!(!target.exist?, "target version already exists: #{target}")
  required_inputs = {
    "base_templete.ai" => build_dir.join("output/base_templete.ai"),
    "text_layout_policy.config.json" => stage.join("text_layout_policy.config.json"),
    "image_replace.config.json" => stage.join("image_replace.config.json"),
    "thumbnail.jpg" => stage.join("thumbnail.jpg")
  }
  required_inputs.each_value { |path| assert!(path.file? && path.size.positive?, "release asset is missing: #{path}") }
  target.mkpath
  required_inputs.each { |name, source| FileUtils.cp(source, target.join(name)) }
  files = required_inputs.keys.to_h { |name| [name, sha256(target.join(name))] }
  manifest = {
    "templateId" => TEMPLATE_ID,
    "version" => VERSION,
    "sourceCommit" => source_commit,
    "schemaVersion" => 1,
    "files" => files
  }
  write_json(target.join("manifest.json"), manifest)
  {"directory" => target.to_s, "manifest" => manifest, "manifestSha256" => sha256(target.join("manifest.json"))}
end

options = {
  build_dir: ROOT.join("output/residential_validation/#{TEMPLATE_ID}-#{VERSION}-build"),
  skip_release_stage: false
}
OptionParser.new do |parser|
  parser.on("--build-dir PATH") { |value| options[:build_dir] = Pathname.new(value).expand_path }
  parser.on("--skip-release-stage") { options[:skip_release_stage] = true }
end.parse!

begin
  build_dir = Pathname.new(options.fetch(:build_dir)).expand_path
  output_ai = build_dir.join("output/base_templete.ai")
  assert!(output_ai.file? && output_ai.size.positive?, "patched AI is missing: #{output_ai}")
  export_config, audit_config, style_config = build_configs(build_dir)
  run_illustrator(ROOT.join("scripts/export_text_bounds.jsx"), export_config)
  run_illustrator(ROOT.join("scripts/20260718_audit_normal_03_release_v2.jsx"), audit_config)
  run_illustrator(ROOT.join("scripts/audit_text_character_styles.jsx"), style_config)

  bounds = validate_derived_bounds!(build_dir.join("qa/base_text_bounds.json"))
  audit = read_json(build_dir.join("qa/gate1-ai-audit.json"))
  assert!(audit.fetch("status") == "pass", "AI audit reported failure")
  release = if options.fetch(:skip_release_stage)
    {
      "directory" => build_dir.join("release-staging", TEMPLATE_ID, VERSION).to_s,
      "status" => "staged_not_published",
      "reason" => "Candidate-only Gate 1 audit; the existing versioned bundle was intentionally left untouched."
    }
  else
    stage_release!(build_dir, current_commit)
  end
  report = {
    "schemaVersion" => 1,
    "templateId" => TEMPLATE_ID,
    "version" => VERSION,
    "status" => "pass",
    "gate" => "gate1_static_bundle_final",
    "sourceGeneratedByIllustrator" => output_ai.to_s,
    "derivedBounds" => {
      "path" => build_dir.join("qa/base_text_bounds.json").to_s,
      "count" => bounds.fetch("textBounds").length,
      "sha256" => sha256(build_dir.join("qa/base_text_bounds.json"))
    },
    "aiAudit" => audit,
    "textStyleAudit" => {
      "path" => build_dir.join("qa/gate1-text-style-audit.json").to_s,
      "sha256" => sha256(build_dir.join("qa/gate1-text-style-audit.json"))
    },
    "release" => release,
    "generatedJsonDirectEdit" => false,
    "runtimeTemplateNameBranchAdded" => false,
    "releaseEligibility" => false,
    "reason" => options.fetch(:skip_release_stage) ? "Candidate-only Gate 1 audit; publication remains pending." : "Gate 3/4 and user visual approval are pending.",
    "releaseStageSkipped" => options.fetch(:skip_release_stage)
  }
  write_json(build_dir.join("qa/gate1-static-validation.json"), report)
  puts JSON.pretty_generate(report)
rescue FinalizeError => error
  warn "normal-03-v1 Gate 1 finalization failed: #{error.message}"
  exit 1
end
