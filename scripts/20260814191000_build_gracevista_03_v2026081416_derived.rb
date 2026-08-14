#!/usr/bin/env ruby
# frozen_string_literal: true

# 14.11 derived builderを14.16の同一SHA bundle生成として再利用する。

source = File.read(
  File.expand_path("20260814162000_build_gracevista_03_v2026081411_derived.rb", __dir__),
)
source = source.gsub("2026.08.14.11", "2026.08.14.16")
source = source.gsub(
  "f52434c566e618ca7eda9634b06efe8cff14658b084622fb07845ccb6e88a1b2",
  "ec63bc4335927b9188cdd5875204483dafd0abd135457a2d1b4a0144bbaa3955",
)
eval(source, binding, __FILE__, 1)
