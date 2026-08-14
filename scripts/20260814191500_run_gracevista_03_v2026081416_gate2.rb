#!/usr/bin/env ruby
# frozen_string_literal: true

# 14.8 Gate 2へ14.16の物件名・おすすめポイント結合ケースを追加する。

source = File.read(
  File.expand_path("20260814031500_run_gracevista_03_v202608148_gate2.rb", __dir__),
)
source = source.gsub('VERSION = "2026.08.14.8"', 'VERSION = "2026.08.14.16"')
source = source.gsub(
  "057f318781e07532e978e2f415305c72d35c274123163dd6bff3ec6be3a7bbf1",
  "ec63bc4335927b9188cdd5875204483dafd0abd135457a2d1b4a0144bbaa3955",
)
source = source.gsub(
  "cdda47442f9076e38bb553db4513c5b2523a7db55526ac752e8112865cbaac02",
  "cbdd38c7540c89aa6c42f157bfba67080f69357bdd5cadbd9572fee8ff8a4847",
)
source = source.sub(
  "ROOT = Pathname(__dir__).parent",
  "ROOT = Pathname(#{File.expand_path('..', __dir__).inspect})",
)
source = source.sub(
  "cases += [\n",
  <<~'RUBY'
    %w[
      アドリーム石切山手
      エクレール小松島
      チサンマンション一乗寺
      保谷ハウス
      高品ハイツ１号棟
    ].each do |room_name|
      cases << {
        "id" => "room-name-single-column-#{room_name}",
        "displayTextMap" => base.merge("room_name" => "#{room_name}\n307号室"),
        "expected" => "pass",
      }
    end
    cases += [
  RUBY
)
source = source.sub(
  <<~'RUBY'.chomp,
    group_for = equipment.fetch("groups").each_with_object({}) do |(group, config), result|
      config.fetch("orderedItemComponentIds").each { |id| result[id] = group }
    end
  RUBY
  <<~'RUBY'.chomp,
    group_for = equipment.fetch("groups").each_with_object({}) do |group, result|
      group.fetch("orderedItemComponentIds").each do |component_id|
        result[component_id] = group.fetch("key")
      end
    end
  RUBY
)
source = source.sub(
  'source_result&.dig("displayTextMap", "room_number") == "四○六号室" &&',
  <<~'RUBY'.strip,
    source_result&.dig("displayTextMap", "room_number") == "四○六号室" &&
      source_result&.dig("displayTextMap", "room_name") == "コープ行徳" &&
      source_result&.dig("displayTextMap", "point1") ==
        "南東向き　・開放的な対面キッチン採用　・スーパー・薬局徒歩10分圏内" &&
      !source_result&.dig("displayTextMap")&.key?("point2") &&
      !source_result&.dig("displayTextMap")&.key?("point3") &&
      text_results.select { |entry| entry.fetch("id").start_with?("room-name-single-column-") }.all? do |entry|
        value = entry.dig("displayTextMap", "room_name")
        entry.fetch("status") == "pass" && !value.include?("\n")
      end &&
  RUBY
)
eval(source, binding, __FILE__, 1)
