#!/usr/bin/env ruby
# frozen_string_literal: true

# 14.8 derived builderを14.11の同一SHA bundle生成として再利用する。

source = File.read(File.expand_path("20260814031000_build_gracevista_03_v202608148_derived.rb", __dir__))
source = source.gsub('VERSION = "2026.08.14.8"', 'VERSION = "2026.08.14.11"')
source = source.gsub(
  'AI_SHA256 = "057f318781e07532e978e2f415305c72d35c274123163dd6bff3ec6be3a7bbf1"',
  'AI_SHA256 = "f52434c566e618ca7eda9634b06efe8cff14658b084622fb07845ccb6e88a1b2"',
)
source = source.gsub(
  'expected 16 unique exported text bounds',
  'expected 14 unique exported text bounds',
)
source = source.gsub('names.length == 16', 'names.length == 14')
source = source.gsub('names.uniq.length == 16', 'names.uniq.length == 14')
source = source.sub(
  'ROOT = File.expand_path("..", __dir__)',
  "ROOT = #{File.expand_path('..', __dir__).inspect}",
)
eval(source, binding, __FILE__, 1)
