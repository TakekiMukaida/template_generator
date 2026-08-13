#!/usr/bin/env ruby
# frozen_string_literal: true

# 14.11を追加実例込みのprocess-fresh matrixで直列実行する。

source = File.read(File.expand_path("20260814032500_run_gracevista_03_v202608148_gate3.rb", __dir__))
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
  "  equipment-unknown\n",
  "  room-name-long\n  selling-points-long\n  equipment-unknown\n",
)
eval(source, binding, __FILE__, 1)
