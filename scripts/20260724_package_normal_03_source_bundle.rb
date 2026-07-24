#!/usr/bin/env ruby
# frozen_string_literal: true

# normal-03-v1 2026.07.24.1 のローカル検証済み候補から、
# 派生 JSON を含まない source-authored bundle を作る。
#
# manifest は source commit 確定前なので manifest.draft.json とし、
# canonical templates/ 配下へ移すときに sourceCommit を固定して manifest.json にする。

require "digest"
require "fileutils"
require "json"

ROOT = File.expand_path("..", __dir__)
WORK_ROOT = File.join(ROOT, "work/normal-03-2026.07.24.1-dev-candidate")
SOURCE_DIR = File.join(WORK_ROOT, "bundle-v4-source-faithful")
OUTPUT_DIR = File.expand_path(
  ENV.fetch(
    "NORMAL03_SOURCE_BUNDLE_OUTPUT_DIR",
    File.join(WORK_ROOT, "source-bundle-v4"),
  ),
  ROOT,
)
AUDIT_SOURCE_DIR = File.join(ROOT, "templates/normal-03/2026.07.22.3")

CORE_FILES = %w[
  base_templete.ai
  text_layout_policy.config.json
  image_replace.config.json
  thumbnail.jpg
].freeze

CONTRACT_FILES = %w[
  canonical_render_contract.json
  property_version_slot_contract.json
  equipment_slot_contract.json
  image_layer_contract.json
  fixed_raster_contract.json
].freeze

AUDIT_FILES = %w[
  property-version-audit.config.json
  equipment-audit.config.json
  equipment-color-audit.config.json
  equipment-fixtures.config.json
  export-clean-pdf.config.json
].freeze

DOCUMENTATION_FILES = %w[
  provenance.json
  release-notes.md
].freeze

FORBIDDEN_DERIVED_FILES = %w[
  adjusted_text_bounds.json
  base_text_bounds.json
  base_templete_text_frame_metadata.json
  exporter-provenance.json
  inspection.json
].freeze

def sha256(path)
  Digest::SHA256.file(path).hexdigest
end

def write_json(path, payload)
  File.write(path, JSON.pretty_generate(payload) + "\n")
end

abort("source bundle already exists: #{OUTPUT_DIR}") if File.exist?(OUTPUT_DIR)

(CORE_FILES + CONTRACT_FILES + DOCUMENTATION_FILES).each do |filename|
  source_path = File.join(SOURCE_DIR, filename)
  abort("missing source-authored file: #{source_path}") unless File.file?(source_path)
end

AUDIT_FILES.each do |filename|
  source_path = File.join(AUDIT_SOURCE_DIR, filename)
  abort("missing audit config: #{source_path}") unless File.file?(source_path)
end

FileUtils.mkdir_p(OUTPUT_DIR)
(CORE_FILES + CONTRACT_FILES + DOCUMENTATION_FILES).each do |filename|
  FileUtils.cp(File.join(SOURCE_DIR, filename), File.join(OUTPUT_DIR, filename))
end
AUDIT_FILES.each do |filename|
  FileUtils.cp(File.join(AUDIT_SOURCE_DIR, filename), File.join(OUTPUT_DIR, filename))
end

audit_output_paths = {
  "property-version-audit.config.json" => [
    "outputJson",
    "../evidence/source-bundle-v4/property-version-library-audit.json",
  ],
  "equipment-audit.config.json" => [
    "outputJson",
    "../evidence/source-bundle-v4/equipment-contract-audit.json",
  ],
  "equipment-color-audit.config.json" => [
    "outputJson",
    "../evidence/source-bundle-v4/equipment-color-audit.json",
  ],
  "equipment-fixtures.config.json" => [
    "reportJson",
    "../evidence/source-bundle-v4/equipment-fixtures/run-report.json",
  ],
  "export-clean-pdf.config.json" => [
    "outputPdf",
    "../evidence/source-bundle-v4/runtime-clean.pdf",
  ],
}
audit_output_paths.each do |filename, (key, output_path)|
  path = File.join(OUTPUT_DIR, filename)
  config = JSON.parse(File.read(path))
  config[key] = output_path
  if filename == "equipment-fixtures.config.json"
    config.fetch("cases").each do |case_spec|
      next unless case_spec["outputs"].is_a?(Hash)

      case_spec["outputs"].transform_values! do |relative_path|
        relative_path.sub(
          %r{\Aevidence/equipment-fixtures/},
          "../evidence/source-bundle-v4/equipment-fixtures/",
        )
      end
    end
  end
  write_json(path, config)
end

physical_text_fields = %w[
  property_type
  completion_date_and_is_it_done
  price
  room_size
  room_type
  life_information_distance
  life_information_name
  walking_time
  station_name
  route_display
  detail
  point1
  point2_point3_display
  room_name
].freeze

canonical_fields = ["property_version", *physical_text_fields].freeze
photo_slots = %w[
  img_living
  img_bathroom
  img_powderroom
  img_kitchen
].freeze

write_json(
  File.join(OUTPUT_DIR, "strict-audit.config.json"),
  {
    "inputAi" => "base_templete.ai",
    "outputJson" => "../evidence/source-bundle-v4/strict-illustrator-audit.json",
    "canonicalFields" => canonical_fields,
    "textFrameFields" => physical_text_fields,
    "vectorField" => "property_version",
    "photoSlots" => photo_slots,
    "layers" => {
      "text" => "テキスト",
      "textBounds" => "__text_bounds_debug__",
      "planBounds" => "__plan_bounds_debug__",
    },
    "imageManagement" => {
      "layer" => "画像",
      "captionLayer" => "画像キャプション",
      "backgroundLayer" => "背景",
      "fixedCaptions" => %w[
        img_living__caption_ja
        img_living__caption_en
        img_powderroom__caption
        img_bathroom__caption
        img_kitchen__caption
      ],
      "clipNameSuffix" => "__clip",
      "placeholderNameSuffix" => "__placeholder",
    },
    "plan" => {
      "name" => "plan",
      "cleanupLayer" => "図面",
    },
    "capabilityLayers" => %w[
      __property_version_library__
      __property_version_slots__
      __property_version_output__
      __equipment_library__
      __equipment_slots__
      __equipment_output__
    ],
    "propertyVersion" => { "enabled" => true },
    "equipment" => { "enabled" => true },
  },
)

write_json(
  File.join(OUTPUT_DIR, "gate1.config.json"),
  {
    "inputAi" => "base_templete.ai",
    "outputJson" => "../evidence/source-bundle-v4/gate1-static-illustrator-audit.json",
    "textBoundsLayer" => "__text_bounds_debug__",
    "planBoundsLayer" => "__plan_bounds_debug__",
    "planSlotName" => "plan",
    "expectedTextKeys" => physical_text_fields,
    "forbiddenTextKeys" => %w[
      completion_date
      is_it_done
      line
      railway
      point2
      point3
      station_name_with_brackets
      station_name_quoted
      line_and_railway
      walk_route
      life_information_full
    ],
    "vectorContracts" => [
      {
        "key" => "property_version",
        "libraryLayer" => "__property_version_library__",
        "slotsLayer" => "__property_version_slots__",
        "outputLayer" => "__property_version_output__",
      },
    ],
    "expectedVectorBounds" => ["property_version"],
    "expectedPhotoTargets" => photo_slots,
    "equipmentLayers" => {
      "library" => "__equipment_library__",
      "slots" => "__equipment_slots__",
      "output" => "__equipment_output__",
    },
  },
)

all_source_files = (
  CORE_FILES +
  CONTRACT_FILES +
  AUDIT_FILES +
  DOCUMENTATION_FILES +
  %w[gate1.config.json strict-audit.config.json]
).sort

files = CORE_FILES.to_h do |filename|
  [filename, sha256(File.join(OUTPUT_DIR, filename))]
end
sidecar_files = (all_source_files - CORE_FILES).to_h do |filename|
  [filename, sha256(File.join(OUTPUT_DIR, filename))]
end

write_json(
  File.join(OUTPUT_DIR, "manifest.draft.json"),
  {
    "templateId" => "normal-03",
    "runtimeTemplateKey" => "normal-03-v1",
    "version" => "2026.07.24.1",
    "schemaVersion" => 1,
    "sourceCommit" => nil,
    "files" => files,
    "sidecarFiles" => sidecar_files,
    "capabilities" => {
      "canonicalLogicalFields" => canonical_fields.length,
      "physicalTextFrames" => physical_text_fields.length,
      "photoSlots" => photo_slots.length,
      "optionalPoint3" => true,
      "point3EmptyBehavior" => "join_nonempty_without_separator",
      "propertyVersion" => true,
      "dynamicEquipment" => true,
      "pipeUpdate" => true,
      "imageLayerManagement" => true,
      "fixedRasterClassification" => true,
      "runtimeProfile" => "strict-named-contract-v1",
    },
    "releaseEligibility" => false,
    "releaseReady" => false,
    "releaseApproved" => false,
    "activationPerformed" => false,
    "localIllustratorValidation" => "pass",
    "devVmIllustratorValidation" => "pass",
    "runtimeCommit" => "0590e96b09eb2d1c2a19dfafe838183f9765e239",
    "runtimeSha256" =>
      "3d99275f9e39c02b8fb9bf59ec03c8146e7453146feda97f4dcee8236235126b",
    "devValidationStatus" => "blob_db_api_e2e_pending",
    "releaseState" => "VM_TEMPLATE_RUNTIME_PASS_DEV_INTAKE_PENDING",
    "knownGateFailures" => [
      "sourceCommit has not yet been frozen",
      "DEV Blob/DB/API E2E and activation have not been completed",
      "same-version user visual approval has not yet been recorded",
    ],
  },
)

present_files = Dir.children(OUTPUT_DIR).sort
unexpected_derived = present_files & FORBIDDEN_DERIVED_FILES
abort("derived files leaked into source bundle: #{unexpected_derived.join(', ')}") unless
  unexpected_derived.empty?

expected_files = (all_source_files + ["manifest.draft.json"]).sort
unexpected_files = present_files - expected_files
missing_files = expected_files - present_files
abort("unexpected source bundle files: #{unexpected_files.join(', ')}") unless
  unexpected_files.empty?
abort("missing source bundle files: #{missing_files.join(', ')}") unless missing_files.empty?

puts "normal-03 source bundle prepared: #{OUTPUT_DIR}"
puts "source files: #{all_source_files.length}"
puts "base AI SHA-256: #{sha256(File.join(OUTPUT_DIR, 'base_templete.ai'))}"
puts "derived files: 0"
