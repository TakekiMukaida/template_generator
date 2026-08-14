#!/usr/bin/env ruby
# frozen_string_literal: true

# 14.16 Gate 2をAI同一の14.17へ適用する。

source = File.read(
  File.expand_path("20260814191500_run_gracevista_03_v2026081416_gate2.rb", __dir__),
)
source = source.gsub("2026.08.14.16", "2026.08.14.17")
eval(source, binding, __FILE__, 1)
