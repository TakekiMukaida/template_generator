#!/usr/bin/env ruby
# frozen_string_literal: true

require "digest"
require "fileutils"
require "json"
require "open3"
require "optparse"
require "pathname"
require "time"

root = Pathname.new(__dir__).parent.expand_path
options = {
  source_repo: root.parent.join("residential-flyer"),
  destination: root.join("local_illustrator/runtime")
}

parser = OptionParser.new do |command|
  command.banner = "Usage: ruby scripts/sync_residential_flyer_runtime.rb [options]"
  command.on("--source-repo DIR", "residential-flyerの読み取り元") do |value|
    options[:source_repo] = Pathname.new(value).expand_path
  end
  command.on("--destination DIR", "runtimeスナップショットの保存先") do |value|
    options[:destination] = Pathname.new(value).expand_path
  end
  command.on("-h", "--help", "このヘルプを表示") do
    puts command
    exit
  end
end

begin
  parser.parse!
  source_repo = options.fetch(:source_repo)
  destination = options.fetch(:destination)
  source_paths = {
    "inject_content_to_final_output.jsx" => source_repo.join(
      "packages/backend/illustrator/dist/inject_content_to_final_output.jsx"
    ),
    "inject_content_to_final_output.config.json" => source_repo.join(
      "packages/backend/illustrator/deploy/inject_content_to_final_output.config.json"
    )
  }
  missing = source_paths.values.reject(&:file?)
  unless missing.empty?
    raise "本番runtimeが見つかりません:\n#{missing.map { |path| "- #{path}" }.join("\n")}" 
  end

  destination.mkpath
  source_paths.each do |filename, source|
    FileUtils.cp(source, destination.join(filename))
  end
  commit, = Open3.capture3("git", "-C", source_repo.to_s, "rev-parse", "HEAD")
  provenance = {
    "syncedAt" => Time.now.iso8601,
    "sourceRepository" => source_repo.to_s,
    "sourceCommit" => commit.strip,
    "files" => source_paths.to_h do |filename, source|
      [
        filename,
        {
          "source" => source.to_s,
          "sha256" => Digest::SHA256.file(source).hexdigest
        }
      ]
    end
  }
  destination.join("provenance.json").write(JSON.pretty_generate(provenance) + "\n")

  puts "本番runtimeを読み取りコピーしました: #{destination}"
  provenance.fetch("files").each do |filename, metadata|
    puts "- #{filename}: #{metadata.fetch('sha256')}"
  end
rescue OptionParser::ParseError, RuntimeError => error
  warn "[error] #{error.message}"
  exit 1
end
