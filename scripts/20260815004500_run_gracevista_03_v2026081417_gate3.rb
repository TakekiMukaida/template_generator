#!/usr/bin/env ruby
# frozen_string_literal: true

# 14.16 process-fresh Gate 3をAI同一の14.17へ適用する。

source = File.read(
  File.expand_path("20260814192500_run_gracevista_03_v2026081416_gate3.rb", __dir__),
)
source = source.gsub("2026.08.14.16", "2026.08.14.17")
eval(source, binding, __FILE__, 1)
