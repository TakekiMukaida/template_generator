#!/usr/bin/env ruby
# frozen_string_literal: true

# 14.16 Gate 1を、整数2の設備契約を必須にして14.17へ適用する。

require "json"
require "pathname"

root = Pathname(__dir__).parent
contract = JSON.parse(
  root.join(
    "templates/gracevista-3/2026.08.14.17/equipment_slot_contract.json",
  ).read,
)
raise "equipment contract version must be integer 2" unless
  contract.fetch("version") == 2

source = File.read(
  File.expand_path("20260814190500_run_gracevista_03_v2026081416_gate1.rb", __dir__),
)
source = source.gsub("2026.08.14.16", "2026.08.14.17")
eval(source, binding, __FILE__, 1)
