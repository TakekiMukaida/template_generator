#!/usr/bin/env ruby
# frozen_string_literal: true

# 14.8の実物5物件描画を14.11の同一SHAで再実行する。

source = File.read(File.expand_path("20260814033000_run_gracevista_03_v202608148_five_property_visual.rb", __dir__))
source = source.gsub('VERSION = "2026.08.14.8"', 'VERSION = "2026.08.14.11"')
source = source.gsub(
  'AI_SHA = "057f318781e07532e978e2f415305c72d35c274123163dd6bff3ec6be3a7bbf1"',
  'AI_SHA = "f52434c566e618ca7eda9634b06efe8cff14658b084622fb07845ccb6e88a1b2"',
)
source = source.sub(
  "ROOT = Pathname(__dir__).parent",
  "ROOT = Pathname(#{File.expand_path('..', __dir__).inspect})",
)
eval(source, binding, __FILE__, 1)
