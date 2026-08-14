#!/usr/bin/env ruby
# frozen_string_literal: true

# 14.16 Gate 3入力matrixを整数2の14.17設備契約で作る。

source = File.read(
  File.expand_path(
    "20260814192000_prepare_gracevista_03_v2026081416_gate3_jobs.rb",
    __dir__,
  ),
)
source = source.gsub("2026.08.14.16", "2026.08.14.17")
eval(source, binding, __FILE__, 1)
