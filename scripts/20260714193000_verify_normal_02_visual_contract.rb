#!/usr/bin/env ruby
# frozen_string_literal: true

require_relative "../lib/normal_02_visual_contract"

artifact = ARGV.fetch(0) do
  warn "使い方: ruby #{File.basename($PROGRAM_NAME)} base_text_bounds.json [visual_source_text_bounds.json]"
  exit 2
end
source_artifact = ARGV[1] || artifact

issues = Normal02VisualContract.errors(
  File.expand_path(artifact),
  source_path: File.expand_path(source_artifact)
)
if issues.empty?
  puts "OK: normal_02 の視覚契約を満たしています"
  exit 0
end

warn "NG: normal_02 の視覚契約違反"
issues.each { |issue| warn "- #{issue}" }
exit 1
