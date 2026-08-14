#!/usr/bin/env ruby
# frozen_string_literal: true

# 14.8の実物5物件描画を14.16の同一SHAで再実行する。

source = File.read(
  File.expand_path("20260814033000_run_gracevista_03_v202608148_five_property_visual.rb", __dir__),
)
source = source.gsub('VERSION = "2026.08.14.8"', 'VERSION = "2026.08.14.16"')
source = source.gsub(
  'AI_SHA = "057f318781e07532e978e2f415305c72d35c274123163dd6bff3ec6be3a7bbf1"',
  'AI_SHA = "ec63bc4335927b9188cdd5875204483dafd0abd135457a2d1b4a0144bbaa3955"',
)
source = source.sub(
  "ROOT = Pathname(__dir__).parent",
  "ROOT = Pathname(#{File.expand_path('..', __dir__).inspect})",
)
source = source.sub(
  <<~'RUBY'.chomp,
      FileUtils.cp(
        REFERENCE_JOB.join("input/image_replace.config.json"),
        input_directory.join("image_replace.config.json"),
        preserve: true,
      )
  RUBY
  <<~'RUBY'.chomp,
      FileUtils.cp(
        REFERENCE_JOB.join("input/image_replace.config.json"),
        input_directory.join("image_replace.config.json"),
        preserve: true,
      )
      FileUtils.cp_r(
        REFERENCE_JOB.join("input/equipmentIcons"),
        input_directory.join("equipmentIcons"),
      )
  RUBY
)
source = source.sub(
  '  adapted = adapt_payload(contract_path, payload_directory.join("request_payload.json"))',
  <<~'RUBY'.chomp
      equipment_source = REFERENCE_JOB.join("input/equipmentIcons")
      equipment_destination = input_directory.join("equipmentIcons")
      FileUtils.cp_r(equipment_source, equipment_destination) unless
        equipment_destination.directory?
      raise "equipment components were not copied" unless
        equipment_destination.children.count(&:file?) == 13

      adapted = adapt_payload(contract_path, payload_directory.join("request_payload.json"))
  RUBY
)
eval(source, binding, __FILE__, 1)
