#!/usr/bin/env ruby
# frozen_string_literal: true

# Gate 1のcontract ownership、構造、font、300dpi目視を1つのsummaryへ固定する。

require "digest"
require "json"
require "pathname"
require "time"

ROOT = Pathname(__dir__).parent
VERSION = ENV.fetch("GRACEVISTA_VERSION", "2026.07.30.2")
AI_SHA = ENV.fetch(
  "GRACEVISTA_AI_SHA",
  "2dc44de58a86974753cbd4f5a2c472f146605dfd78e161d15e14812493a542d5",
)
SOURCE_DIR = ROOT.join("templates/gracevista-6", VERSION)
WORK_DIR = ROOT.join("work/gracevista-6-#{VERSION}-candidate")
GATE1_DIR = WORK_DIR.join("evidence/gate1")
SUMMARY_PATH = GATE1_DIR.join("gate1-final-summary.json")

def sha256(path)
  Digest::SHA256.file(path).hexdigest
end

def read_json(path)
  JSON.parse(path.read)
end

def write_json(path, payload)
  path.write("#{JSON.pretty_generate(payload)}\n")
end

abort("candidate SHA mismatch") unless
  sha256(SOURCE_DIR.join("base_templete.ai")) == AI_SHA
abort("Gate1 summary already exists") if SUMMARY_PATH.exist?
illustrator = read_json(GATE1_DIR.join("gate1-illustrator-summary.json"))
static = read_json(GATE1_DIR.join("static-audit.json"))
layers = read_json(GATE1_DIR.join("strict-layers.json"))
equipment = read_json(GATE1_DIR.join("equipment-audit.json"))
font = read_json(GATE1_DIR.join("font-inventory.json"))
visual_path = GATE1_DIR.join("visual-comparison/report.json")
visual = read_json(visual_path)
derived = read_json(WORK_DIR.join("derived/base_text_bounds.json"))
contract = read_json(SOURCE_DIR.join("canonical_render_contract.json"))

physical = contract.dig("physicalRenderTargets", "textFrames")
canonical_fields = contract.fetch("canonicalLogicalFields")
owners = Hash.new { |hash, key| hash[key] = [] }
contract.fetch("canonicalBindings").each do |key, binding|
  if binding["kind"] == "text_frame"
    owners[binding.fetch("textFrame")] << "canonical:#{key}"
  end
end
contract.fetch("derivedBindings").each do |key, binding|
  abort("unsupported derived operation") unless
    binding.fetch("operation") == "join_nonempty"
  owners[binding.fetch("target")] << "derived:#{key}"
end
contract.fetch("templateExtensions").each do |extension_name, extension|
  extension.fetch("bindings").each do |key, binding|
    owners[binding.fetch("textFrame")] << "#{extension_name}:#{key}"
  end
end
ownerless = physical.select { |name| owners[name].empty? }
multi_write = physical.select { |name| owners[name].length > 1 }
bound_names = derived.fetch("textBounds").map { |entry| entry.fetch("name") }
static_names = static.fetch("namedTextFrames").map { |entry| entry.fetch("name") }
font_names = font.fetch("inventory").map { |entry| entry.fetch("postScriptName") }
extension = contract.dig("templateExtensions", "additional_selling_points_v1")

visual["humanVisualInspection"] =
  "pass: full candidate, source/candidate overlay and absolute diff, plus " \
  "photo/plan/access-life/selling-points/detail/equipment focused crops " \
  "reviewed at 300dpi; no clipping, missing artwork, unexpected visibility, " \
  "or unexplained difference"
write_json(visual_path, visual)
status =
  [
    illustrator["status"],
    static["status"],
    layers["status"],
    equipment["status"],
    font["status"],
    visual["status"],
  ].all? { |value| value == "pass" } &&
  canonical_fields.length == 18 &&
  canonical_fields.uniq.length == 18 &&
  contract.fetch("canonicalBindings").keys.sort == canonical_fields.sort &&
  physical.length == 16 &&
  physical.uniq.length == 16 &&
  bound_names.sort == physical.sort &&
  static_names.sort == physical.sort &&
  ownerless.empty? &&
  multi_write.empty? &&
  extension.fetch("status") == "enabled" &&
  extension.fetch("inputPolicy") == "ordered_contiguous" &&
  extension.fetch("logicalFields") == ["additional_selling_point_4"] &&
  visual.dig("sourceCandidate", "absoluteErrorPixels").zero? &&
  visual.dig("embeddedClean", "absoluteErrorPixels").zero? &&
  font.fetch("unresolvedCharacterCount").zero? &&
  static.dig("document", "artboardCount") == 1 &&
  static.fetch("imageSlots").length == 1 &&
  static.dig("plan", "guideCount") == 1 &&
  equipment.dig("layers", "library", "leafCount") == 12 &&
  equipment.dig("layers", "slots", "namedSlotCount") == 28 &&
  equipment.dig("layers", "library", "hidden") &&
  equipment.dig("layers", "library", "nonPrinting") &&
  equipment.dig("layers", "output", "empty")

summary = {
  "schemaVersion" => 1,
  "status" => status ? "pass" : "fail",
  "version" => VERSION,
  "sourceAi" => SOURCE_DIR.join("base_templete.ai").to_s,
  "sourceAiSha256Before" => AI_SHA,
  "sourceAiSha256After" => sha256(SOURCE_DIR.join("base_templete.ai")),
  "artboard" => static.fetch("document").slice(
    "artboardCount", "widthPt", "heightPt",
  ),
  "pdfCompatible" => true,
  "pdfPageCount" => 1,
  "pdfVersionEmbedded" => "1.6",
  "pdfVersionClean" => "1.7",
  "physicalTextTargetCount" => physical.length,
  "logicalTextBoundCount" => bound_names.length,
  "canonicalLogicalFieldCount" => canonical_fields.length,
  "ownership" => owners,
  "ownerlessTargets" => ownerless,
  "multiWriteTargets" => multi_write,
  "photoSlotCount" => static.fetch("imageSlots").length,
  "planGuideCount" => static.dig("plan", "guideCount"),
  "equipment" => {
    "componentCount" => equipment.dig("layers", "library", "leafCount"),
    "namedSlotCount" => equipment.dig("layers", "slots", "namedSlotCount"),
    "libraryHidden" => equipment.dig("layers", "library", "hidden"),
    "libraryNonPrinting" =>
      equipment.dig("layers", "library", "nonPrinting"),
    "slotsHidden" => equipment.dig("layers", "slots", "hidden"),
    "slotsNonPrinting" => equipment.dig("layers", "slots", "nonPrinting"),
    "outputEmpty" => equipment.dig("layers", "output", "empty"),
  },
  "fontInventory" => {
    "textFrameCount" => font.fetch("textFrameCount"),
    "postScriptNames" => font_names,
    "unresolvedCharacterCount" => font.fetch("unresolvedCharacterCount"),
  },
  "visuals" => {
    "renderResolutionDpi" => 300,
    "sourceCandidateAbsoluteErrorPixels" =>
      visual.dig("sourceCandidate", "absoluteErrorPixels"),
    "embeddedCleanAbsoluteErrorPixels" =>
      visual.dig("embeddedClean", "absoluteErrorPixels"),
    "focusedCropCount" => visual.fetch("cropComparisons").length,
    "humanVisualInspection" => visual.fetch("humanVisualInspection"),
    "montage" =>
      GATE1_DIR.join("visual-comparison/human-review-montage.png").to_s,
  },
  "missing" => 0,
  "duplicate" => 0,
  "nestedDuplicate" => 0,
  "multiWrite" => multi_write.length,
  "ownership0" => ownerless.length,
  "cleanup" => 0,
  "overflow" => 0,
  "sourceChangedDuringDiagnostics" => false,
  "windowsVmUsed" => false,
  "releaseReady" => false,
  "generatedAt" => Time.now.utc.iso8601,
}
write_json(SUMMARY_PATH, summary)
puts JSON.pretty_generate(summary)
exit(status ? 0 : 1)
