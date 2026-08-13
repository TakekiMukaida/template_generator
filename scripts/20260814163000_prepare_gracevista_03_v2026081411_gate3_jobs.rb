#!/usr/bin/env ruby
# frozen_string_literal: true

# 14.8 Gate 3 matrixへ14.11の物件名・おすすめポイント実例を追加する。

source = File.read(File.expand_path("20260814032000_prepare_gracevista_03_v202608148_gate3_jobs.rb", __dir__))
source = source.gsub('VERSION = "2026.08.14.8"', 'VERSION = "2026.08.14.11"')
source = source.gsub(
  'AI_SHA = "057f318781e07532e978e2f415305c72d35c274123163dd6bff3ec6be3a7bbf1"',
  'AI_SHA = "f52434c566e618ca7eda9634b06efe8cff14658b084622fb07845ccb6e88a1b2"',
)
source = source.sub(
  "ROOT = Pathname(__dir__).parent",
  "ROOT = Pathname(#{File.expand_path('..', __dir__).inspect})",
)
source = source.sub(
  '  "equipment-unknown" => {',
  <<~'RUBY'.chomp
      "room-name-long" => {
        text: "room-name-single-column-チサンマンション一乗寺",
        equipment: [],
        media: false,
      },
      "selling-points-long" => {
        text: "normal-renovation",
        display_overrides: {
          "point1" => "・対面キッチン　・2021年4月大規模修繕工事実施　・全居室収納有り",
        },
        equipment: [],
        media: false,
      },
      "equipment-unknown" => {
  RUBY
)
source = source.sub(
  "  life_information_name\n  route_display\n",
  "  life_information_name\n  route_display\n  point1\n",
)
eval(source, binding, __FILE__, 1)
