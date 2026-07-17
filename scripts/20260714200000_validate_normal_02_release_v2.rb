#!/usr/bin/env ruby
# frozen_string_literal: true

require "fileutils"
require "json"
require "open3"
require "pathname"

ROOT = Pathname.new(__dir__).parent.freeze
RELEASE = ROOT.join("output/normal_02_release_v2").freeze
QA_CASES = RELEASE.join("qa/cases").freeze
FIXTURES = ROOT.join("fixtures/normal_02").freeze
SOURCE_CASES = FIXTURES.join("cases").freeze
RUNTIME_FIXTURE = FIXTURES.join("runtime").freeze
CASE_NAMES = %w[recheck-v1-adream recheck-v1-hoya recheck-v1-chisan].freeze

def run_command(*command)
  stdout, stderr, status = Open3.capture3(*command)
  return stdout if status.success?

  warn stdout unless stdout.empty?
  warn stderr unless stderr.empty?
  raise "コマンドに失敗しました: #{command.join(' ')}"
end

def run_illustrator_script(path)
  apple_script = <<~APPLESCRIPT.strip
    with timeout of 600 seconds
      tell application id "com.adobe.illustrator" to do javascript (POSIX file "#{path}")
    end timeout
  APPLESCRIPT
  run_command("osascript", "-e", apple_script)
end

def merge_display_payload(base_bounds_path, source_adjusted_path)
  base = JSON.parse(File.read(base_bounds_path))
  source = JSON.parse(File.read(source_adjusted_path))
  passthrough_keys = %w[
    displayTextMap displayRunsMap injectTextInput outputPurpose layoutDirectives
  ]
  passthrough_keys.each { |key| base[key] = source[key] if source.key?(key) }
  base["summary"]["displayTextCount"] = base.fetch("displayTextMap", {}).length
  base["summary"]["displayRunsTargetCount"] = base.fetch("displayRunsMap", {}).length
  base
end

def validate_log(path)
  log = File.read(path).tr("\r", "\n")
  text_passes = log.scan(/^\[OK\] (?:injected |cleared empty text for )/).length
  issues = []
  issues << "テキスト成功数が18ではありません: #{text_passes}" unless text_passes == 18
  issues << "テキストの収まり失敗があります" if log.include?("result=fail")
  issues << "画像4枚の置換に失敗しました" unless log.include?("matched=4 replaced=4")
  issues << "間取りの配置に失敗しました" unless log.include?("[PLAN][OK]")
  issues << "埋め込み失敗があります" unless log.include?("failed=0")
  issues << "ログにERRORがあります" if log.match?(/\[ERROR\]|ERROR:/)
  issues
end

def validate_source_frame(path)
  document = JSON.parse(File.read(path))
  room_name = document.fetch("items").fetch("room_name")
  source_path = room_name.dig("appliedStyle", "sourceFrameMatched", "layerPath")
  requested_fill = room_name.dig("appliedStyle", "requested", "fillColor")
  issues = []
  issues << "room_nameが元TextFrameを参照していません: #{source_path}" unless source_path&.end_with?("/room_name")
  unless requested_fill&.fetch("model", nil) == "cmyk" &&
         requested_fill.fetch("cyan", nil).to_f > 40
    issues << "room_nameの青い文字色が保持されていません"
  end
  issues
end

def prepare_case(name)
  source = SOURCE_CASES.join(name)
  destination = QA_CASES.join(name)
  raise "検証元ケースが見つかりません: #{source}" unless source.directory?

  FileUtils.cp_r(source, destination)
  FileUtils.cp(
    RUNTIME_FIXTURE.join("inject_content_to_final_output.jsx"),
    destination
  )
  FileUtils.cp(
    RUNTIME_FIXTURE.join("inject_content_to_final_output.config.json"),
    destination
  )
  FileUtils.rm_rf(destination.join("output"))
  FileUtils.rm_rf(destination.join("rendered"))
  FileUtils.mkdir_p(destination.join("output"))
  FileUtils.mkdir_p(destination.join("rendered"))
  FileUtils.cp(RELEASE.join("base_templete.ai"), destination.join("input/base_templete.ai"))
  FileUtils.cp(RELEASE.join("base_templete.ai"), destination.join("input/final_templete.ai"))

  payload = merge_display_payload(
    RELEASE.join("base_text_bounds.json"),
    source.join("input/adjusted_text_bounds.json")
  )
  File.write(
    destination.join("input/adjusted_text_bounds.json"),
    JSON.pretty_generate(payload)
  )
  destination
end

def cleanup_transient_case_files(destination)
  FileUtils.rm_rf(destination.join("input"))
  FileUtils.rm_f(destination.join("inject_content_to_final_output.jsx"))
  FileUtils.rm_f(destination.join("inject_content_to_final_output.config.json"))
  FileUtils.rm_f(destination.join("output/final_output.ai"))
end

FileUtils.rm_rf(QA_CASES)
FileUtils.mkdir_p(QA_CASES)
summary = {}

CASE_NAMES.each do |name|
  destination = prepare_case(name)
  puts "Illustrator検証: #{name}"
  run_illustrator_script(destination.join("inject_content_to_final_output.jsx"))
  pdf = destination.join("output/final_output.pdf")
  rendered_prefix = destination.join("rendered/final_output")
  run_command(
    "pdftoppm", "-png", "-singlefile", "-r", "144",
    pdf.to_s, rendered_prefix.to_s
  )
  issues = validate_log(destination.join("output/inject_content_to_final_output.log"))
  issues.concat(
    validate_source_frame(destination.join("output/adjusted_text_bounds.json"))
  )
  summary[name] = {
    "status" => issues.empty? ? "pass" : "fail",
    "issues" => issues,
    "pdf" => pdf.to_s,
    "rendered" => "#{rendered_prefix}.png"
  }
  cleanup_transient_case_files(destination)
end

summary_path = RELEASE.join("qa/runtime-validation.json")
File.write(summary_path, JSON.pretty_generate(summary))
failures = summary.select { |_name, result| result["status"] == "fail" }
if failures.empty?
  puts "OK: 実データ3件が全検査を通過しました"
  exit 0
end

failures.each do |name, result|
  warn "NG: #{name}: #{result['issues'].join(', ')}"
end
exit 1
