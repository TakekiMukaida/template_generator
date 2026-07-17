#!/usr/bin/env ruby
# frozen_string_literal: true

# Stages a candidate from the immutable, true normal-03 original.  This is
# deliberately separate from the older d281-derived candidate: no versioned
# template asset or previous Gate 3 result is overwritten.

require "digest"
require "fileutils"
require "json"
require "optparse"
require "pathname"

ROOT = Pathname.new(__dir__).parent.expand_path.freeze
TEMPLATE_ID = "normal-03-v1"
VERSION = "2026.07.18.1"
TRUE_SOURCE = Pathname.new("/Users/takekimukaida/Documents/Internship/AITech/auto-flyer/templete_generator/テンプレート/通常/【通常】作成イメージ③.ai").freeze
TRUE_SOURCE_SHA256 = "b991ebabafd7789020f4a5db5b96806db26a51832f14dbb93268b9f3b01d0b12"

def sha256(path)
  Digest::SHA256.file(path).hexdigest
end

def write_json(path, value)
  path.dirname.mkpath
  path.write(JSON.pretty_generate(value) + "\n")
end

def escape_apple_script(value)
  value.to_s.gsub("\\", "\\\\").gsub('"', '\\"')
end

options = {
  build_dir: ROOT.join("output/residential_validation/normal-03-v1-2026.07.18.1-true-source-candidate-r1"),
  true_source_audit: ROOT.join("output/residential_validation/normal-03-v1-2026.07.18.1-true-source-r3/qa/true-source/true-source-ai-audit.json")
}
OptionParser.new do |parser|
  parser.on("--build-dir PATH") { |value| options[:build_dir] = Pathname.new(value).expand_path }
  parser.on("--true-source-audit PATH") { |value| options[:true_source_audit] = Pathname.new(value).expand_path }
end.parse!

build_dir = options.fetch(:build_dir).expand_path
abort "refusing to overwrite isolated candidate: #{build_dir}" if build_dir.exist?
abort "true source missing: #{TRUE_SOURCE}" unless TRUE_SOURCE.file?
abort "true source SHA-256 mismatch" unless sha256(TRUE_SOURCE) == TRUE_SOURCE_SHA256
abort "true source audit missing: #{options.fetch(:true_source_audit)}" unless options.fetch(:true_source_audit).file?

input = build_dir.join("input")
output = build_dir.join("output")
qa = build_dir.join("qa")
runtime = build_dir.join("runtime")
stage = build_dir.join("release-staging", TEMPLATE_ID, VERSION)
[input, output, qa, runtime, stage].each(&:mkpath)

FileUtils.cp(TRUE_SOURCE, input.join("base_templete.ai"), preserve: true)
abort "staged source SHA-256 mismatch" unless sha256(input.join("base_templete.ai")) == TRUE_SOURCE_SHA256

config = JSON.parse(ROOT.join("config", TEMPLATE_ID, VERSION, "illustrator_patch.config.json").read)
config["sourceVersion"] = "true-source-b991ebab"
config["sourceAiSha256"] = TRUE_SOURCE_SHA256
config["inputAi"] = "./base_templete.ai"
config["outputAi"] = "../output/base_templete.ai"
config["reportJson"] = "../qa/illustrator-patch-report.json"
config.fetch("propertyType")["styleSourceExpectedContents"] = "札幌市営地下鉄南北線"
config.fetch("propertyVersion")["styleSourceExpectedContents"] = "札幌市営地下鉄南北線"
config.fetch("routeSplit")["leftTranslateX"] = 0
config.fetch("routeSplit")["leftTranslateY"] = 0
config.fetch("station")["contents"] = "「澄川」"
config.fetch("walkingTime")["translateX"] = 0
config.fetch("walkingTime")["translateY"] = 0
config.fetch("walkingTime").delete("numericCharacterStyle")
config.fetch("lifeInformation")["expectedContents"] = JSON.parse(options.fetch(:true_source_audit).read).dig("document", "textFrames").find { |frame| frame.fetch("contents").start_with?("札幌市立澄川小学校") }.fetch("contents")
config.fetch("renames").each do |entry|
  entry["expectedContents"] = {
    "room_name_two_lines" => "クリオ澄川壱番館\r101号室",
    "point2_dot" => "● オートロック・宅配ボックス付き",
    "point3_dot" => "● トランクルーム付き"
  }.fetch(entry.fetch("from"))
end
config["renames"].concat([
  {"from" => "price_source", "to" => "price", "expectedContents" => "0,000"},
  {"from" => "room_size_source", "to" => "room_size", "expectedContents" => "77.51㎡"},
  {"from" => "detail_source", "to" => "detail", "expectedContents" => "●所在地／北海道札幌市南区澄川五条3-8-13●構造／RC造10階建1階部分●総戸数／22戸●築年月／平成11年5月●土地権利／所有権●用途地域／第二種住居地域、第二種中高層住居専用地域●専有面積／77.51㎡●テラス面積／17.95㎡●管理費／月額10,850円●修繕積立金／月額16,590円●管理会社／明和地所コミュニティ㈱●管理方式／巡回（全部委託）●エレベーター／有●ペット飼育／不可●駐車場／有（平面：月額13,000円）※空き状況は管理会社へ要確認●分譲会社／明和地所㈱●施工会社／佐藤工業㈱●現況／空室●引渡／即時"},
  {"from" => "point1_source", "to" => "point1", "expectedContents" => "南東向き・陽当り良好"}
])
config["sourceFrameTranslations"] = []
# The original recommendation frames intentionally use smaller bullet/space
# character transforms.  Preserve those authored runs; the shared runtime now
# carries them structurally for changed text as well.
config["recommendationPointStyle"] = nil
config.fetch("roomType")["preserveWholeFrame"] = true

# These are source-artwork coordinates, not hand-edited worker output.  Point
# text has a baseline above its visible bottom; the logical boxes retain the
# original artwork's measured placement while leaving generic fit headroom.
bounds_by_name = config.fetch("bounds").to_h { |entry| [entry.fetch("name"), entry] }
{
  "walking_time" => {"left" => 542.407, "top" => -162.183, "right" => 606.394, "bottom" => -194.272},
  "station_name" => {"left" => 542.407, "top" => -148.314, "right" => 599.040, "bottom" => -163.122},
  "room_name" => {"left" => 555.621, "top" => -37.596, "right" => 833.000, "bottom" => -120.596},
  "detail" => {"left" => 38.523, "top" => -440.888, "right" => 516.691, "bottom" => -479.957},
  "point1" => {"left" => 375.806, "top" => -376.812, "right" => 528.806, "bottom" => -399.812},
  "point2" => {"left" => 375.921, "top" => -401.622, "right" => 513.921, "bottom" => -416.722},
  "point3" => {"left" => 375.921, "top" => -412.932, "right" => 513.921, "bottom" => -429.932},
  "room_type" => {"left" => 705.000, "top" => -218.727, "right" => 805.000, "bottom" => -252.000},
  "life_information_name" => {"left" => 623.618, "top" => -142.931, "right" => 725.963, "bottom" => -209.931},
  "life_information_distance" => {"left" => 643.449, "top" => -142.931, "right" => 800.281, "bottom" => -209.931}
}.each do |name, values|
  bounds_by_name.fetch(name).merge!(values)
end
config["photoFrames"] = [
  {"name" => "img_living", "sourceBounds" => {"left" => -4.50733411867259, "top" => -22.4630239024782, "right" => 372.717109627988, "bottom" => -273.945986400252}},
  {"name" => "img_bathroom", "sourceBounds" => {"left" => 36.8628219038983, "top" => -340.319674837201, "right" => 164.878519361588, "bottom" => -436.331447930468}},
  {"name" => "img_powderroom", "sourceBounds" => {"left" => 136.113672612182, "top" => -350.178826588713, "right" => 270.537393220891, "bottom" => -439.759634150611}},
  {"name" => "img_kitchen", "sourceBounds" => {"left" => 242.118572750699, "top" => -336.057738463738, "right" => 392.112256272669, "bottom" => -436.053527478385}}
]
config_path = input.join("illustrator_patch.config.json")
write_json(config_path, config)
FileUtils.cp(ROOT.join("scripts/20260718_patch_normal_03_release_v2.jsx"), runtime)
policy = JSON.parse(ROOT.join("templates", TEMPLATE_ID, VERSION, "text_layout_policy.config.json").read)
policy.fetch("items").fetch("room_type").delete("linkedSuffix")
policy.fetch("items").fetch("room_type").merge!(
  "fitToLogicalBounds" => true,
  "preserveSourceFramePlacement" => false,
  "validateToLogicalBounds" => true,
  "minSize" => 12.0,
  "sizeStep" => 0.25
)
write_json(stage.join("text_layout_policy.config.json"), policy)
FileUtils.cp(ROOT.join("templates", TEMPLATE_ID, VERSION, "image_replace.config.json"), stage)
FileUtils.cp(ROOT.join("templates", TEMPLATE_ID, VERSION, "thumbnail.jpg"), stage)
FileUtils.cp_r(ROOT.join("test/fixtures", TEMPLATE_ID, VERSION), qa.join("fixtures"))

apple_script = <<~APPLESCRIPT
  with timeout of 600 seconds
    tell application id "com.adobe.illustrator" to do javascript (POSIX file "#{escape_apple_script(runtime.join("20260718_patch_normal_03_release_v2.jsx"))}") with arguments {"#{escape_apple_script(config_path)}"}
  end timeout
APPLESCRIPT
build_dir.join("run-illustrator.applescript").write(apple_script)
write_json(
  qa.join("true-source-candidate-preparation.json"),
  {
    "schemaVersion" => 1,
    "templateId" => TEMPLATE_ID,
    "version" => VERSION,
    "status" => "ILLUSTRATOR_READY",
    "source" => {"path" => TRUE_SOURCE.to_s, "sha256" => TRUE_SOURCE_SHA256, "writePolicy" => "copied to isolated input before Illustrator; original is never saved"},
    "inputCopy" => {"path" => input.join("base_templete.ai").to_s, "sha256" => sha256(input.join("base_templete.ai"))},
    "patch" => {"path" => runtime.join("20260718_patch_normal_03_release_v2.jsx").to_s, "sha256" => sha256(runtime.join("20260718_patch_normal_03_release_v2.jsx"))},
    "config" => {"path" => config_path.to_s, "sha256" => sha256(config_path)},
    "generatedJsonDirectEdit" => false,
    "previousCanonicalRuntimePassesPreserved" => ROOT.join("output/residential_validation/normal-03-v1-2026.07.18.1-build-r6/qa/gate3-runtime-validation.json").to_s
  }
)
puts JSON.pretty_generate({"status" => "ILLUSTRATOR_READY", "buildDir" => build_dir.to_s, "command" => "osascript #{build_dir.join("run-illustrator.applescript")}", "expectedDurationMinutes" => "2-4"})
