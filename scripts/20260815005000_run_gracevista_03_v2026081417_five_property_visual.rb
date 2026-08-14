#!/usr/bin/env ruby
# frozen_string_literal: true

# 14.16の実物5物件描画をAI同一の14.17で再実行する。

source = File.read(
  File.expand_path(
    "20260814193000_run_gracevista_03_v2026081416_five_property_visual.rb",
    __dir__,
  ),
)
source = source.gsub("2026.08.14.16", "2026.08.14.17")
eval(source, binding, __FILE__, 1)
