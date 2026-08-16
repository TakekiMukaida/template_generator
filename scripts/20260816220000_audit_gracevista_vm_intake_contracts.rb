#!/usr/bin/env ruby
# frozen_string_literal: true

require "json"
require "optparse"
require "pathname"
require_relative "../lib/gracevista_source_parity"

ROOT = Pathname(__dir__).parent.expand_path
options = {
  version: "2026.08.16.1",
  templates: [2, 4, 5, 6, 7, 8],
}
OptionParser.new do |parser|
  parser.on("--version VERSION") { |value| options[:version] = value }
  parser.on("--templates LIST") do |value|
    options[:templates] = value.split(",").map { |entry| Integer(entry) }
  end
end.parse!

results = options.fetch(:templates).map do |number|
  directory = ROOT.join(
    "templates",
    "gracevista-#{number}",
    options.fetch(:version),
  )
  issues = if directory.directory?
    GracevistaSourceParity.vm_intake_contract_issues(
      canonical: JSON.parse(directory.join("canonical_render_contract.json").read),
      layout_policy: JSON.parse(directory.join("text_layout_policy.config.json").read),
      manifest: JSON.parse(directory.join("manifest.json").read),
    )
  else
    ["bundle is missing: #{directory}"]
  end
  {
    "templateId" => "gracevista-#{number}",
    "version" => options.fetch(:version),
    "status" => issues.empty? ? "pass" : "fail",
    "issues" => issues,
  }
end

status = results.all? { |result| result.fetch("status") == "pass" } ? "pass" : "fail"
puts JSON.pretty_generate(
  "schemaVersion" => 1,
  "status" => status,
  "runtimeCommit" => "0deefed0cfe6cb0dd2308998012f1e18d146cfde",
  "templates" => results,
)
exit(status == "pass" ? 0 : 1)
