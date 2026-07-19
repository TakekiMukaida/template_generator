# frozen_string_literal: true

require "digest"
require "json"
require "pathname"

root = Pathname.new(__dir__).parent.expand_path
bundle_dir = Pathname.new(
  ARGV.fetch(0, root.join("templates/normal-01/2026.07.19.1").to_s),
).expand_path
evidence_dir = bundle_dir.join("evidence")

def read_json(path)
  JSON.parse(path.read)
end

gate = read_json(evidence_dir.join("gate1-static-illustrator-audit.json"))
bounds = read_json(evidence_dir.join("gate1-base-text-bounds.json"))
visual = read_json(evidence_dir.join("visual-comparison.json"))
command_files = %w[gate1-command.json export-text-bounds-command.json].map do |name|
  read_json(evidence_dir.join(name)).merge("name" => name.delete_suffix("-command.json"))
end

text_bounds = bounds.fetch("textBounds")
matching_methods = text_bounds.map { |entry| entry.dig("sourceTextFrame", "match", "method") }.uniq
source_names_match = text_bounds.all? do |entry|
  entry.fetch("name") == entry.dig("sourceTextFrame", "name")
end

warning_records = []
%w[gate1.stderr.log export-text-bounds.stderr.log export-text-bounds.log].each do |name|
  path = evidence_dir.join(name)
  next unless path.file?

  content = path.read.strip
  next if content.empty?
  next unless content.match?(/warn|error|fallback|missing|unresolved/i)

  warning_records << { "source" => name, "text" => content }
end
warning_records.concat(visual.fetch("rasterWarnings"))

checks = {
  "gate1" => gate.fetch("status") == "pass" && gate.fetch("issues").empty?,
  "exactNameFirstDeclared" => bounds.dig("styleSourceRule", "matchingOrder")&.first == "exactName",
  "allSourceNamesMatch" => source_names_match,
  "allMatchMethodsExactName" => matching_methods == ["exact_name_then_overlap"],
  "visualDifferenceZero" => visual.fetch("status") == "pass",
  "warningsEmpty" => warning_records.empty?,
  "commandsSucceeded" => command_files.all? { |command| command.fetch("exitStatus").zero? },
}

report = {
  "schemaVersion" => 1,
  "templateId" => "normal-01",
  "version" => "2026.07.19.1",
  "sourceVersion" => "2026.07.18.2",
  "canonicalAi" => {
    "path" => "../base_templete.ai",
    "sha256" => Digest::SHA256.file(bundle_dir.join("base_templete.ai")).hexdigest,
  },
  "configurationSha256" => {
    "text_layout_policy.config.json" => Digest::SHA256.file(bundle_dir.join("text_layout_policy.config.json")).hexdigest,
    "image_replace.config.json" => Digest::SHA256.file(bundle_dir.join("image_replace.config.json")).hexdigest,
    "template_contract.json" => Digest::SHA256.file(bundle_dir.join("template_contract.json")).hexdigest,
  },
  "gate1" => {
    "status" => gate.fetch("status"),
    "issues" => gate.fetch("issues"),
    "canonicalTextFrames" => gate.dig("textContract", "canonicalCount"),
    "derivedTextFrames" => gate.dig("textContract", "derivedCount"),
    "logicalFrames" => gate.dig("textContract", "expectedCount"),
    "namedBounds" => gate.dig("textContract", "namedBoundsCount"),
    "photoTargets" => gate.dig("photoContract", "expectedCount"),
    "replaceableRasters" => gate.dig("rasterContract", "replaceable").length,
    "fixedRasters" => gate.dig("rasterContract", "fixed").length,
    "plan" => gate.dig("planContract", "records", 0),
    "fontInventory" => gate.fetch("fontInventory"),
    "librarySlot" => gate.fetch("librarySlotContract"),
    "partialNameCollisions" => gate.dig("textContract", "partialNameCollisions"),
    "report" => "gate1-static-illustrator-audit.json",
  },
  "exporter" => {
    "matchingOrder" => bounds.dig("styleSourceRule", "matchingOrder"),
    "summary" => bounds.fetch("summary"),
    "sourceNamesMatch" => source_names_match,
    "matchMethods" => matching_methods,
    "report" => "gate1-base-text-bounds.json",
  },
  "visualComparison" => visual,
  "warnings" => warning_records,
  "checks" => checks,
  "commands" => command_files,
  "localResidentialE2E" => {
    "status" => "pending",
    "reason" => "source assets must be committed before versioned residential-flyer intake",
  },
  "status" => checks.values.all? ? "pass" : "fail",
  "releaseReady" => false,
}

evidence_dir.join("index.json").write(JSON.pretty_generate(report) + "\n")
puts JSON.generate("status" => report.fetch("status"), "checks" => checks, "warnings" => warning_records.length)
exit(report.fetch("status") == "pass" ? 0 : 1)
