#!/usr/bin/env ruby
# frozen_string_literal: true

require "json"
require "pathname"

unless ARGV.length == 2
  warn "Usage: ruby scripts/build_source_reference_property.rb BASE_TEXT_BOUNDS_JSON OUTPUT_JSON"
  exit 1
end

source = Pathname.new(ARGV.fetch(0)).expand_path
destination = Pathname.new(ARGV.fetch(1)).expand_path
contract = JSON.parse(source.read)
display_text_map = contract.fetch("textBounds").to_h do |entry|
  [entry.fetch("name"), entry.fetch("sourceTextFrame").fetch("contents")]
end

payload = {
  "displayTextMap" => display_text_map,
  "displayRunsMap" => {},
  "outputPurpose" => "same-content source reference"
}
destination.dirname.mkpath
destination.write(JSON.pretty_generate(payload) + "\n")
puts destination
