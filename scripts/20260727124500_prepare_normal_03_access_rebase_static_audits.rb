#!/usr/bin/env ruby
# frozen_string_literal: true

# normal-03 2026.07.26.5の正本AIへ既存6監査を同じguard条件で実行する。

require "fileutils"
require "json"

ROOT = File.expand_path("..", __dir__)
VERSION = "2026.07.26.5"
SOURCE_DIR = File.join(ROOT, "templates", "normal-03", VERSION)
PREDECESSOR_AI = File.join(
  ROOT,
  "templates",
  "normal-03",
  "2026.07.24.3",
  "base_templete.ai",
)
EVIDENCE_DIR = File.join(
  ROOT,
  "work",
  "normal-03-#{VERSION}-candidate",
  "evidence",
  "local-static",
)
AUDITS = [
  {
    "id" => "gate1-static",
    "config" => "gate1.config.json",
    "jsx" => "scripts/20260718_audit_normal_03_gate1.jsx",
    "output" => "gate1-static-illustrator-audit.json",
  },
  {
    "id" => "strict",
    "config" => "strict-audit.config.json",
    "jsx" => "scripts/20260722_audit_normal_03_strict.jsx",
    "output" => "strict-illustrator-audit.json",
  },
  {
    "id" => "equipment-contract",
    "config" => "equipment-audit.config.json",
    "jsx" => "scripts/20260718_audit_normal_03_equipment_contract.jsx",
    "output" => "equipment-contract-audit.json",
  },
  {
    "id" => "equipment-color",
    "config" => "equipment-color-audit.config.json",
    "jsx" => "scripts/20260718_audit_normal_03_equipment_colors.jsx",
    "output" => "equipment-color-audit.json",
  },
  {
    "id" => "property-version",
    "config" => "property-version-audit.config.json",
    "jsx" =>
      "scripts/20260722_audit_normal_03_source_02_property_version.jsx",
    "output" => "property-version-library-audit.json",
  },
  {
    "id" => "point-background",
    "config" => "point-background-audit.config.json",
    "jsx" => "scripts/20260724_audit_normal_03_v3_point_backgrounds.jsx",
    "output" => "point-background-audit.json",
  },
].freeze

def read_json(path)
  JSON.parse(File.read(path))
end

def write_json(path, payload)
  File.write(path, "#{JSON.pretty_generate(payload)}\n")
end

abort("candidate source is missing: #{SOURCE_DIR}") unless
  File.directory?(SOURCE_DIR)
abort("predecessor AI is missing") unless File.file?(PREDECESSOR_AI)
abort("refusing to overwrite evidence: #{EVIDENCE_DIR}") if
  File.exist?(EVIDENCE_DIR)
FileUtils.mkdir_p(EVIDENCE_DIR)

jobs = AUDITS.map do |audit|
  config = read_json(File.join(SOURCE_DIR, audit.fetch("config")))
  config["inputAi"] = File.join(SOURCE_DIR, "base_templete.ai")
  config["outputJson"] = File.join(
    EVIDENCE_DIR,
    audit.fetch("output"),
  )
  if config["contractJson"]
    config["contractJson"] = File.join(
      SOURCE_DIR,
      "fixed_text_clearance_contract.json",
    )
  end
  config_path = File.join(
    EVIDENCE_DIR,
    "#{audit.fetch("id")}.config.json",
  )
  write_json(config_path, config)
  {
    "id" => "normal-03-#{VERSION}-#{audit.fetch("id")}",
    "jsx" => audit.fetch("jsx"),
    "sourceAi" => PREDECESSOR_AI,
    "inputAi" => File.join(SOURCE_DIR, "base_templete.ai"),
    "outputAi" => config.fetch("outputJson"),
    "arguments" => [config_path],
  }
end
write_json(
  File.join(EVIDENCE_DIR, "run-static-audits.config.json"),
  {
    "jsx" => AUDITS.fetch(0).fetch("jsx"),
    "reportJson" => File.join(
      EVIDENCE_DIR,
      "guarded-run-report.json",
    ),
    "requireInputUnchanged" => true,
    "settleBetweenJobsMs" => 500,
    "jobs" => jobs,
  },
)

puts "normal-03 #{VERSION} static audit jobs prepared"
puts "audit count: #{jobs.length}"
