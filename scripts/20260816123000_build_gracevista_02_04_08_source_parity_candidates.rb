#!/usr/bin/env ruby
# frozen_string_literal: true

require "json"
require "pathname"
require_relative "../lib/gracevista_source_parity"

ROOT = Pathname(__dir__).parent.expand_path
SOURCE_ROOT = ROOT.join(
  "work/gracevista-02-04-08-source-parity-fixes-20260816/templates",
)
DESTINATION_ROOT = ROOT.join("templates")
VERSION = "2026.08.16.1"
SOURCE_VERSIONS = {
  2 => "2026.07.25.2",
  4 => "2026.07.23.1",
  5 => "2026.07.22.1",
  6 => "2026.07.22.1",
  7 => "2026.07.23.1",
  8 => "2026.07.22.1",
}.freeze
REPAIRS = {
  2 => [
    "元TextFrameの最終表示を再正規化せず同一内容で検証",
    "生活情報の中黒リーダーを元TextFrameから保持",
  ],
  4 => [
    "station_nameとprimary_access_timeを重なり削除から保護",
  ],
  5 => [
    "station_nameとprimary_access_timeを重なり削除から保護",
    "room_sizeの元表記へ㎡を復元",
    "生活情報の中黒リーダーを元TextFrameから保持",
  ],
  6 => [
    "station_nameとwalking_timeを重なり削除から保護",
    "room_sizeの元表記へ㎡を復元",
  ],
  7 => [
    "walking_timeとlife_information_fullを重なり削除から保護",
    "life_information_fullを元の10行まで許可",
  ],
  8 => [
    "walking_timeを重なり削除から保護",
    "room_sizeの元表記へ㎡を復元",
    "生活情報を元の8行・右揃えで保持",
    "生活情報の中黒リーダーを元TextFrameから保持",
  ],
}.freeze

destinations = SOURCE_VERSIONS.keys.to_h do |number|
  [number, DESTINATION_ROOT.join("gracevista-#{number}", VERSION)]
end
existing = destinations.values.select(&:exist?)
abort("refusing to overwrite successors: #{existing}") unless existing.empty?

results = SOURCE_VERSIONS.map do |number, source_version|
  source = SOURCE_ROOT.join("gracevista-#{number}", source_version)
  destination = destinations.fetch(number)
  GracevistaSourceParity.build_successor_bundle(
    source_directory: source,
    destination_directory: destination,
    version: VERSION,
    repairs: REPAIRS.fetch(number),
  )
  manifest = JSON.parse(destination.join("manifest.json").read)
  {
    "templateId" => "gracevista-#{number}",
    "version" => VERSION,
    "destination" => destination.to_s,
    "baseAiSha256" => manifest.dig("files", "base_templete.ai"),
  }
end

puts JSON.pretty_generate(
  "schemaVersion" => 1,
  "status" => "local_candidate",
  "releaseReady" => false,
  "vmValidationStatus" => "pending",
  "templates" => results,
)
