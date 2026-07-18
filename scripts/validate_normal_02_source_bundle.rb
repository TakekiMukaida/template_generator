#!/usr/bin/env ruby
# frozen_string_literal: true

require "json"
require_relative "lib/template_source_bundle_preflight"

ROOT = File.expand_path("..", __dir__)
TEMPLATE_ID = "normal-02"
version = ARGV[0] || "2026.07.18.1"
deployment_state_path = ARGV[1]
deployment_state = if deployment_state_path
                     JSON.parse(File.read(File.expand_path(deployment_state_path)))
                   else
                     {
                       "equipmentPlacementRows" => [],
                       "runtimeEquipmentRequest" => false,
                     }
                   end
bundle_dir = File.join(ROOT, "templates", TEMPLATE_ID, version)

report = TemplateSourceBundlePreflight.validate(
  bundle_dir:,
  expected_template_id: TEMPLATE_ID,
  expected_version: version,
  repository_root: ROOT,
  deployment_state:,
  verify_source_commit: true,
)
puts JSON.pretty_generate(report)
exit(report.fetch("status") == "pass" ? 0 : 1)
