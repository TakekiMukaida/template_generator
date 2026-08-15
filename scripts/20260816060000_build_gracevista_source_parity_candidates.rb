#!/usr/bin/env ruby
# frozen_string_literal: true

require "json"
require "pathname"
require_relative "../lib/gracevista_source_parity"

ROOT = Pathname(__dir__).parent.expand_path
SOURCE_ROOT = ROOT.join(
  "work/gracevista-09-16-source-parity-fixes-20260816/templates",
)
DESTINATION_ROOT = ROOT.join("templates")
VERSION = "2026.08.16.1"
SOURCE_VERSIONS = (9..15).to_h { |number| [number, "2026.07.22.1"] }
  .merge(16 => "2026.07.23.1")
REPAIRS = {
  9 => [
    "room_sizeの元表記へ㎡を復元",
    "station_nameとwalking_timeを重なり削除から保護",
  ],
  10 => [
    "room_sizeの元表記へ㎡を復元",
    "station_nameとwalking_timeを重なり削除から保護",
  ],
  11 => [
    "room_sizeの元表記へ㎡を復元",
    "station_nameとwalking_timeを重なり削除から保護",
    "property_typeとcompletion_date_status_inlineのfit領域を元文字境界へ拡張",
  ],
  12 => [
    "room_sizeの元表記へ㎡を復元",
    "station_nameを重なり削除から保護",
  ],
  13 => [
    "room_sizeの元表記へ㎡を復元",
    "station_name、walking_time、room_type、room_size、priceを重なり削除から保護",
    "life_information_distanceの厳密TextFrame取得を安定化",
  ],
  14 => [
    "station_name、walking_time、life_information_fullを重なり削除から保護",
    "life_information_fullを元の8行まで許可",
    "detailの元AreaText配置を保持",
  ],
  15 => [
    "room_sizeの元表記へ㎡を復元",
    "station_name、walking_time、room_type、room_size、plan_placeholder_noticeを重なり削除から保護",
    "life_information_fullを元の8行まで許可",
  ],
  16 => [
    "station_nameとwalking_timeを重なり削除から保護",
    "life_information_fullを元の10行まで許可",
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
