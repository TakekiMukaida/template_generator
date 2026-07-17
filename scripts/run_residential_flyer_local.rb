#!/usr/bin/env ruby
# frozen_string_literal: true

require "optparse"
require "pathname"
require_relative "../lib/residential_flyer_local"

root = Pathname.new(__dir__).parent.expand_path
options = {
  job_dir: root.join("local_illustrator/jobs/standard-1"),
  runtime_dir: root.join("local_illustrator/runtime"),
  property_json: nil,
  required_fonts_json: nil,
  timeout_seconds: 600,
  check_fonts: true,
  prepare_only: false
}

parser = OptionParser.new do |command|
  command.banner = "Usage: ruby scripts/run_residential_flyer_local.rb [options]"
  command.separator ""
  command.separator "Mac版 Illustrator 2026で本番JSXを実行し、Worker互換の最終出力を作ります。"
  command.on("--job DIR", "Worker互換ジョブディレクトリ") do |value|
    options[:job_dir] = Pathname.new(value).expand_path
  end
  command.on("--runtime DIR", "本番JSX/configのスナップショットディレクトリ") do |value|
    options[:runtime_dir] = Pathname.new(value).expand_path
  end
  command.on("--property-json FILE", "物件情報payloadまたはdisplayTextMap overlay") do |value|
    options[:property_json] = Pathname.new(value).expand_path
  end
  command.on("--required-fonts FILE", "必要PostScript名を持つJSON") do |value|
    options[:required_fonts_json] = Pathname.new(value).expand_path
  end
  command.on("--timeout SECONDS", Integer, "Illustratorタイムアウト（既定: 600）") do |value|
    options[:timeout_seconds] = value
  end
  command.on("--skip-font-check", "Illustratorによるフォント検査を省略") do
    options[:check_fonts] = false
  end
  command.on("--prepare-only", "ジョブを構築するがIllustratorは呼ばない") do
    options[:prepare_only] = true
  end
  command.on("-h", "--help", "このヘルプを表示") do
    puts command
    exit
  end
end

begin
  parser.parse!
  runner = ResidentialFlyerLocal::Runner.new(
    job_dir: options[:job_dir],
    runtime_dir: options[:runtime_dir],
    property_json: options[:property_json],
    required_fonts_json: options[:required_fonts_json],
    timeout_seconds: options[:timeout_seconds],
    check_fonts: options[:check_fonts]
  )

  if options[:prepare_only]
    runner.prepare!
    puts "準備完了: #{runner.job_dir}"
    puts "Illustratorは実行していません。"
  else
    outputs = runner.run!
    puts "生成完了: #{runner.job_dir}"
    outputs.each_value { |path| puts "- #{path}" }
  end
rescue OptionParser::ParseError, ResidentialFlyerLocal::Error => error
  warn "[error] #{error.message}"
  exit 1
end
