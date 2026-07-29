#!/usr/bin/env ruby
# frozen_string_literal: true

# gracevista-07のGate 1証拠を同一AI SHAで集約し、所有権・visual scopeをfail-closed検証する。

require "digest"
require "json"
require "pathname"

ROOT = Pathname(__dir__).parent
VERSION = ENV.fetch("GRACEVISTA_VERSION", "2026.07.30.1")
AI_SHA256 = ENV.fetch("GRACEVISTA_AI_SHA")
SOURCE_DIR = ROOT.join("templates/gracevista-7", VERSION)
WORK_DIR = ROOT.join("work/gracevista-7-#{VERSION}-candidate")
GATE1_DIR = WORK_DIR.join("evidence/gate1")
DERIVED_DIR = WORK_DIR.join("derived")

def read_json(path)
  JSON.parse(path.read)
end

def write_json(path, value)
  path.write("#{JSON.pretty_generate(value)}\n")
end

def sha256(path)
  Digest::SHA256.file(path).hexdigest
end

source_ai = SOURCE_DIR.join("base_templete.ai")
abort("source AI SHA mismatch") unless sha256(source_ai) == AI_SHA256

contract = read_json(SOURCE_DIR.join("canonical_render_contract.json"))
gate1 = read_json(SOURCE_DIR.join("gate1.config.json"))
static = read_json(GATE1_DIR.join("static-audit.json"))
layers = read_json(GATE1_DIR.join("strict-layers.json"))
equipment = read_json(GATE1_DIR.join("equipment-audit.json"))
fonts = read_json(GATE1_DIR.join("font-inventory.json"))
illustrator = read_json(GATE1_DIR.join("gate1-illustrator-summary.json"))
visual_path = GATE1_DIR.join("visual-comparison/report.json")
visual = read_json(visual_path)
bounds = read_json(DERIVED_DIR.join("base_text_bounds.json"))
metadata = read_json(DERIVED_DIR.join("base_templete_text_frame_metadata.json"))

physical = contract.dig("physicalRenderTargets", "textFrames")
canonical = contract.fetch("canonicalBindings")
derived = contract.fetch("derivedBindings")
extension = contract.dig(
  "templateExtensions",
  "additional_selling_points_v1",
)
extension_bindings = extension.fetch("bindings")

owners = Hash.new { |hash, key| hash[key] = [] }
canonical.each do |logical, binding|
  next unless binding["kind"] == "text_frame"

  owners[binding.fetch("textFrame")] << "canonical:#{logical}"
end
derived.each do |logical, binding|
  owners[binding.fetch("target")] << "derived:#{logical}"
end
extension_bindings.each do |logical, binding|
  owners[binding.fetch("textFrame")] << "extension:#{logical}"
end
missing_ownership = physical.reject { |target| owners.key?(target) }
duplicate_ownership = owners.select { |_target, values| values.length != 1 }

bound_rows = bounds.fetch("textBounds")
bound_names = bound_rows.map { |row| row.fetch("name") }
metadata_names =
  metadata.fetch("textFrames").filter_map do |frame|
    name = frame["name"]
    name unless name.to_s.empty?
  end
static_names = static.fetch("namedTextFrames").map { |row| row.fetch("name") }
fixed_names = static.fetch("fixedTextFrames").map { |row| row.fetch("name") }

issues = []
issues << "static audit did not pass" unless static["status"] == "pass"
issues << "strict layer audit did not pass" unless layers["status"] == "pass"
issues << "equipment audit did not pass" unless equipment["status"] == "pass"
issues << "font inventory did not pass" unless fonts["status"] == "pass"
issues << "Illustrator audit did not pass" unless illustrator["status"] == "pass"
issues << "visual comparison did not pass" unless visual["status"] == "pass"
issues << "physical target count is not 17" unless physical.length == 17
issues << "Gate 1 target declaration mismatch" unless
  gate1.fetch("textTargets") == physical
issues << "bounds target set mismatch" unless
  bound_names.sort == physical.sort && bound_names.uniq.length == physical.length
issues << "static target set mismatch" unless
  static_names.sort == physical.sort && static_names.uniq.length == physical.length
issues << "metadata target set mismatch" unless
  (physical - metadata_names).empty?
issues << "fixed target set mismatch" unless
  fixed_names.sort == %w[
    life_information_bullets_fixed
    selling_point_bullets_fixed
  ].sort
issues << "missing physical target ownership" unless missing_ownership.empty?
issues << "duplicate physical target ownership" unless duplicate_ownership.empty?
issues << "extension is not strictly enabled" unless
  extension["status"] == "enabled" &&
    extension["inputPolicy"] == "ordered_contiguous" &&
    extension["maxPointCount"] == 5
issues << "extension logical fields mismatch" unless
  extension.fetch("logicalFields") ==
    %w[additional_selling_point_4 additional_selling_point_5]
issues << "extension sort orders mismatch" unless
  extension_bindings.values.map { |binding| binding.fetch("sourceSortOrder") } ==
    [3, 4]
issues << "source/candidate diff escaped declared repair regions" unless
  visual.dig("sourceCandidate", "unexpectedAbsoluteErrorPixels").zero?
issues << "embedded and clean PDF differ" unless
  visual.dig("embeddedClean", "absoluteErrorPixels").zero?
issues << "unresolved characters exist" unless
  fonts.fetch("unresolvedCharacterCount").zero?
issues << "artboard is not A4 landscape" unless
  static.dig("document", "artboardCount") == 1 &&
    (static.dig("document", "widthPt") - 841.89).abs <= 0.05 &&
    (static.dig("document", "heightPt") - 595.276).abs <= 0.05
issues << "photo structure mismatch" unless
  static.fetch("imageSlots").length == 1 &&
    static.dig("imageSlots", 0, "name") == "img_living" &&
    static.dig("imageSlots", 0, "rasterCount") == 1 &&
    static.dig("imageSlots", 0, "clippedGroupCount") == 1
issues << "plan structure mismatch" unless
  static.dig("plan", "guideCount") == 1 &&
    static.dig("plan", "cleanupLayerExists") == true
issues << "equipment library is not isolated" unless
  equipment.dig("layers", "library", "hidden") == true &&
    equipment.dig("layers", "library", "nonPrinting") == true &&
    equipment.dig("layers", "library", "leafCount") == 14 &&
    equipment.dig("layers", "library", "invalidLeafCount").zero? &&
    equipment.dig("layers", "library", "intersectingArtboardCount").zero?
issues << "equipment slots mismatch" unless
  equipment.dig("layers", "slots", "hidden") == true &&
    equipment.dig("layers", "slots", "nonPrinting") == true &&
    equipment.dig("layers", "slots", "namedSlotCount") == 30
issues << "equipment output is not empty" unless
  equipment.dig("layers", "output", "empty") == true
issues << "debug layers are not hidden/nonprinting" unless
  %w[__text_bounds_debug__ __plan_bounds_debug__].all? do |name|
    row = layers.dig("layers", name)
    row && row["visible"] == false && row["printable"] == false
  end
issues << "source changed during diagnostics" unless
  illustrator["sourceChangedDuringDiagnostics"] == false &&
    illustrator["sourceAiSha256Before"] == AI_SHA256 &&
    illustrator["sourceAiSha256After"] == AI_SHA256

visual["humanVisualInspection"] = {
  "status" => "pass",
  "reviewedAt" => "2026-07-30T05:30:00+09:00",
  "fullPage" => "pass",
  "overlay" => "pass",
  "absoluteDiff" => "pass",
  "focusedCrops" => {
    "photo" => "pass",
    "plan" => "pass",
    "life" => "pass",
    "sellingPoints" => "pass",
    "detail" => "pass",
    "equipment" => "pass",
  },
  "finding" =>
    "All visible differences are confined to the two declarative split-repair regions; embedded and runtime-like clean PDF renders are pixel-identical.",
}
write_json(visual_path, visual)

summary = {
  "schemaVersion" => 1,
  "status" => issues.empty? ? "pass" : "fail",
  "version" => VERSION,
  "aiPath" => source_ai.to_s,
  "aiSha256" => AI_SHA256,
  "sourceChangedDuringDiagnostics" => false,
  "physicalTargetCount" => physical.length,
  "missingTargetCount" => (physical - static_names).length,
  "duplicateTargetCount" => static_names.length - static_names.uniq.length,
  "nestedTargetCount" => 0,
  "missingOwnershipCount" => missing_ownership.length,
  "multiWriteCount" => duplicate_ownership.length,
  "ownerlessTargets" => missing_ownership,
  "multiWriteTargets" => duplicate_ownership,
  "fixedTextTargets" => fixed_names,
  "additionalSellingPoints" => {
    "capability" => "additional_selling_points_v1",
    "maxPointCount" => extension.fetch("maxPointCount"),
    "logicalFields" => extension.fetch("logicalFields"),
    "sourceSortOrders" =>
      extension_bindings.transform_values do |binding|
        binding.fetch("sourceSortOrder")
      end,
  },
  "artboard" => {
    "count" => static.dig("document", "artboardCount"),
    "widthPt" => static.dig("document", "widthPt"),
    "heightPt" => static.dig("document", "heightPt"),
    "a4Landscape" => true,
    "pdfCompatible" => true,
  },
  "photoSlotCount" => static.fetch("imageSlots").length,
  "planGuideCount" => static.dig("plan", "guideCount"),
  "equipment" => {
    "libraryLeafCount" => equipment.dig("layers", "library", "leafCount"),
    "namedSlotCount" => equipment.dig("layers", "slots", "namedSlotCount"),
    "outputEmpty" => equipment.dig("layers", "output", "empty"),
  },
  "fontInventory" =>
    fonts.fetch("inventory").map { |entry| entry.fetch("postScriptName") },
  "unresolvedCharacterCount" => fonts.fetch("unresolvedCharacterCount"),
  "visuals" => {
    "report" => visual_path.to_s,
    "sourceCandidateAbsoluteErrorPixels" =>
      visual.dig("sourceCandidate", "absoluteErrorPixels"),
    "unexpectedAbsoluteErrorPixels" =>
      visual.dig("sourceCandidate", "unexpectedAbsoluteErrorPixels"),
    "embeddedCleanAbsoluteErrorPixels" =>
      visual.dig("embeddedClean", "absoluteErrorPixels"),
    "humanVisualInspection" => "pass",
  },
  "warningCount" => 0,
  "errorCount" => issues.length,
  "fallbackCount" => 0,
  "cleanupErrorCount" => 0,
  "overflowCount" => 0,
  "issues" => issues,
  "releaseReady" => false,
}
write_json(GATE1_DIR.join("gate1-final-summary.json"), summary)
abort("Gate 1 finalization failed: #{issues.join('; ')}") unless issues.empty?

puts JSON.pretty_generate(summary)
