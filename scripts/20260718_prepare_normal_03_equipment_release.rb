#!/usr/bin/env ruby
# frozen_string_literal: true

# Prepare (but deliberately do not run) the isolated Illustrator build for
# normal-03-v1 2026.07.18.2.  The source AI and existing 2026.07.18.1 bundle
# are read-only inputs.  All mutable outputs live below the target QA folder.

require "digest"
require "fileutils"
require "json"
require "open3"
require "optparse"
require "pathname"

module Normal03EquipmentRelease
  ROOT = Pathname.new(__dir__).parent.expand_path.freeze
  TEMPLATE_ID = "normal-03-v1"
  SOURCE_VERSION = "2026.07.18.1"
  TARGET_VERSION = "2026.07.18.2"
  DESTINATION_LAYER = "リフォームコンテンツ/__renovated_facilities_dynamic__"
  LEGACY_FIXED_LAYER = "#{DESTINATION_LAYER}/__legacy_fixed_equipment__"
  SOURCE_BUNDLE = ROOT.join("templates", TEMPLATE_ID, SOURCE_VERSION).freeze
  CONFIG_DIR = ROOT.join("config", TEMPLATE_ID, TARGET_VERSION).freeze
  PATCH_SCRIPT = ROOT.join("scripts", "20260718_patch_normal_03_equipment_release.jsx").freeze
  FIXTURE_DIR = ROOT.join("test", "fixtures", TEMPLATE_ID, SOURCE_VERSION).freeze
  COMMON_ASSET_DIR = Pathname.new(
    "/Users/takekimukaida/Documents/Internship/AITech/auto-flyer/residential-flyer/" \
    "storage/blob-assets/equipment-icons"
  ).freeze
  REQUIRED_ASSETS = %w[
    base_templete.ai
    text_layout_policy.config.json
    image_replace.config.json
    thumbnail.jpg
    manifest.json
  ].freeze
  REQUIRED_TEXT_FRAMES = %w[
    property_version property_type is_it_done completion_date price room_size room_type
    life_information_distance life_information_name walking_time station_name line railway
    detail point3 point2 point1 room_name
  ].freeze
  LABEL_COMPONENTS = %w[new_exchange_label new_replace_label other_label].freeze
  ITEM_COMPONENTS = %w[
    system_kitchen unit_bath washstand toilet fittings dishwasher pipe_update
    all_wallpaper flooring house_cleaning
  ].freeze

  class Error < StandardError; end

  module_function

  def sha256(path)
    Digest::SHA256.file(path).hexdigest
  end

  def current_commit
    stdout, stderr, status = Open3.capture3("git", "-C", ROOT.to_s, "rev-parse", "HEAD")
    raise Error, "cannot resolve generator commit: #{stderr}" unless status.success?

    stdout.strip
  end

  def load_json(path)
    JSON.parse(Pathname.new(path).read)
  rescue JSON::ParserError => error
    raise Error, "invalid JSON #{path}: #{error.message}"
  end

  def write_json(path, value)
    path = Pathname.new(path)
    path.dirname.mkpath
    path.write(JSON.pretty_generate(value) + "\n")
  end

  def assert!(condition, message)
    raise Error, message unless condition
  end

  def load_layout_profile
    load_json(CONFIG_DIR.join("equipment_icon_layout.config.json"))
  end

  def load_style_source_contract
    load_json(CONFIG_DIR.join("style_source_contract.json"))
  end

  def load_anchor_contract
    load_json(CONFIG_DIR.join("equipment_anchor.config.json"))
  end

  def profile_component_targets(profile, selection)
    region = profile.fetch("region")
    region_left = Float(region.fetch("leftPt"))
    region_top = Float(region.fetch("topPt"))
    profile.fetch("groups").each_with_object([]) do |group, targets|
      items = group.fetch("orderedItemComponentIds")
      selected = items.select { |component| selection.fetch(component, false) }
      next if selected.empty?

      origin_x = Float(group.fetch("originXPt"))
      origin_y = Float(group.fetch("originYPt"))
      label = group.fetch("label")
      targets << {
        "component" => "#{group.fetch('key')}_label",
        "kind" => "label",
        "centerXPt" => region_left + origin_x + Float(label.fetch("centerXPt")),
        "centerYPt" => region_top + origin_y + Float(label.fetch("centerYPt"))
      }
      slots = group.fetch("itemLayout").fetch("slots")
      selected.each_with_index do |component, index|
        slot = slots.fetch(index)
        targets << {
          "component" => component,
          "kind" => "item",
          "centerXPt" => region_left + origin_x + Float(slot.fetch("centerXPt")),
          "centerYPt" => region_top + origin_y + Float(slot.fetch("centerYPt"))
        }
      end
    end
  end

  def rect_for_target(target)
    size = target.fetch("kind") == "label" ? 30.0 : 28.0
    half = size / 2.0
    {
      "component" => target.fetch("component"),
      "left" => target.fetch("centerXPt") - half,
      "top" => target.fetch("centerYPt") - half,
      "right" => target.fetch("centerXPt") + half,
      "bottom" => target.fetch("centerYPt") + half
    }
  end

  def overlap?(left, right)
    [left.fetch("right"), right.fetch("right")].min > [left.fetch("left"), right.fetch("left")].max &&
      [left.fetch("bottom"), right.fetch("bottom")].min > [left.fetch("top"), right.fetch("top")].max
  end

  def validate_profile_case!(profile, name, selection)
    validation = profile.fetch("validation")
    width = Float(validation.fetch("artboardWidthPt"))
    height = Float(validation.fetch("artboardHeightPt"))
    rectangles = profile_component_targets(profile, selection).map { |target| rect_for_target(target) }
    overlaps = []
    rectangles.each_with_index do |left, index|
      rectangles.drop(index + 1).each do |right|
        overlaps << [left.fetch("component"), right.fetch("component")] if overlap?(left, right)
      end
    end
    within_artboard = rectangles.all? do |rect|
      rect.fetch("left") >= 0 && rect.fetch("top") >= 0 &&
        rect.fetch("right") <= width && rect.fetch("bottom") <= height
    end
    {
      "case" => name,
      "componentCount" => rectangles.length,
      "rectangles" => rectangles,
      "withinArtboard" => within_artboard,
      "overlaps" => overlaps
    }
  end

  def validate_profile_cases!(profile)
    all_items = ITEM_COMPONENTS.each_with_object({}) { |key, result| result[key] = true }
    default_on = %w[system_kitchen unit_bath washstand toilet all_wallpaper flooring house_cleaning]
      .each_with_object({}) { |key, result| result[key] = true }
    group_empty = default_on.reject { |key, _| %w[all_wallpaper flooring].include?(key) }
    results = {
      "all_default_on" => validate_profile_case!(profile, "all_default_on", default_on),
      "group_empty" => validate_profile_case!(profile, "group_empty", group_empty),
      "max_selected" => validate_profile_case!(profile, "max_selected", all_items)
    }
    results.each_value do |result|
      assert!(result.fetch("withinArtboard"), "#{result.fetch('case')} exceeds artboard")
      assert!(result.fetch("overlaps").empty?, "#{result.fetch('case')} contains overlapping component slots")
    end
    results
  end

  def common_asset_inventory
    assets = Dir.glob(COMMON_ASSET_DIR.join("*.ai").to_s).sort.map do |path|
      file = Pathname.new(path)
      {"key" => file.basename(".ai").to_s, "path" => file.to_s, "sha256" => sha256(file)}
    end
    label_assets = assets.select { |asset| LABEL_COMPONENTS.include?(asset.fetch("key")) }
    {
      "sourceDirectory" => COMMON_ASSET_DIR.to_s,
      "assetCount" => assets.length,
      "assets" => assets,
      "alignment" => {
        "status" => "fail",
        "reasons" => [
          "request names 12 assets but the installed common inventory contains #{assets.length} files",
          "the three common label AI assets require a post-Illustrator visual check before they can replace the normal-03 circular group labels",
          "the common item AI assets must not be claimed equivalent to normal-03 source line art and black captions without source-reference rendering"
        ],
        "labelAssetKeys" => label_assets.map { |asset| asset.fetch("key") },
        "requiredResolution" => "Either provide normal-03-specific AI component assets keyed by the common component IDs, or approve source-reference evidence that proves the existing common assets are visually equivalent."
      }
    }
  end

  def validate_source_bundle!
    manifest_path = SOURCE_BUNDLE.join("manifest.json")
    assert!(manifest_path.file?, "source manifest missing: #{manifest_path}")
    manifest = load_json(manifest_path)
    assert!(manifest.fetch("templateId") == TEMPLATE_ID, "source template ID mismatch")
    assert!(manifest.fetch("version") == SOURCE_VERSION, "source version mismatch")
    manifest.fetch("files").each do |name, expected_sha|
      asset = SOURCE_BUNDLE.join(name)
      assert!(asset.file?, "source asset missing: #{asset}")
      assert!(sha256(asset) == expected_sha, "source asset SHA mismatch: #{name}")
    end
    manifest
  end

  def build_patch_config(build_dir)
    {
      "schemaVersion" => 1,
      "templateId" => TEMPLATE_ID,
      "sourceVersion" => SOURCE_VERSION,
      "targetVersion" => TARGET_VERSION,
      "inputAi" => "./base_templete.ai",
      "outputAi" => "../output/base_templete.ai",
      "reportJson" => "../qa/illustrator-patch-report.json",
      "mode" => "patch",
      "requiredCanonicalTextFrames" => REQUIRED_TEXT_FRAMES,
      "styleSourceContract" => load_style_source_contract,
      "equipmentAnchorContract" => load_anchor_contract,
      "equipmentLayoutProfileSha256" => sha256(CONFIG_DIR.join("equipment_icon_layout.config.json")),
      "buildDirectory" => build_dir.to_s
    }
  end

  def apple_script(jsx_path, config_path)
    escaped_jsx = jsx_path.to_s.gsub("\\", "\\\\").gsub('"', '\\"')
    escaped_config = config_path.to_s.gsub("\\", "\\\\").gsub('"', '\\"')
    <<~APPLESCRIPT
      with timeout of 600 seconds
        tell application id "com.adobe.illustrator" to do javascript (POSIX file "#{escaped_jsx}") with arguments {"#{escaped_config}"}
      end timeout
    APPLESCRIPT
  end

  def candidate_manifest(release_dir, generator_commit:)
    {
      "schemaVersion" => 1,
      "state" => "ILLUSTRATOR_READY",
      "promotionAllowed" => false,
      "templateId" => TEMPLATE_ID,
      "version" => TARGET_VERSION,
      "generatorCommit" => generator_commit,
      "requiredAssets" => REQUIRED_ASSETS,
      "files" => {
        "base_templete.ai" => "PENDING_ILLUSTRATOR",
        "text_layout_policy.config.json" => sha256(release_dir.join("text_layout_policy.config.json")),
        "image_replace.config.json" => sha256(release_dir.join("image_replace.config.json")),
        "thumbnail.jpg" => sha256(release_dir.join("thumbnail.jpg")),
        "manifest.json" => "PENDING_FINAL_SHA256"
      },
      "sidecarConfig" => {
        "equipment_icon_layout.config.json" => sha256(CONFIG_DIR.join("equipment_icon_layout.config.json")),
        "style_source_contract.json" => sha256(CONFIG_DIR.join("style_source_contract.json"))
      },
      "generatedJsonDirectEdit" => false,
      "runtimeTemplateNameBranchAdded" => false
    }
  end

  def equipment_qa(profile:, cases:, inventory:)
    {
      "schemaVersion" => 1,
      "templateId" => TEMPLATE_ID,
      "version" => TARGET_VERSION,
      "coordinateSystem" => "artboard_top_left",
      "unit" => "pt",
      "positiveXAxis" => "right",
      "positiveYAxis" => "down",
      "destinationLayer" => DESTINATION_LAYER,
      "legacyFixedCleanupLayer" => LEGACY_FIXED_LAYER,
      "placementRows" => profile.fetch("dbPlacementRows"),
      "layoutProfile" => profile,
      "selectionSafety" => cases,
      "anchorStatus" => "pending_Illustrator_patch",
      "commonAssetInventory" => inventory,
      "gate1" => {
        "status" => "fail",
        "reasons" => [
          "new 2026.07.18.2 base AI has not yet been generated from the isolated source copy",
          "the dedicated anchor and legacy cleanup target require the prepared Illustrator patch",
          *inventory.dig("alignment", "reasons")
        ]
      },
      "generatedJsonDirectEdit" => false
    }
  end

  def runtime_report(build_dir:, profile:, cases:, inventory:, manifest:, generator_commit:)
    command = "osascript #{build_dir.join('run-illustrator.applescript')}"
    {
      "schemaVersion" => 1,
      "templateId" => TEMPLATE_ID,
      "version" => TARGET_VERSION,
      "generatorCommit" => generator_commit,
      "overallStatus" => "ILLUSTRATOR_READY",
      "pass" => false,
      "promotionAllowed" => false,
      "responsibility" => "normal-03-v1 2026.07.18.2 bundle only; no common runtime, Worker, other-template, DEV, PROD, push, or activation change",
      "gates" => {
        "gate1" => {
          "name" => "static_bundle_and_equipment_contract",
          "status" => "fail",
          "pass" => false,
          "preflight" => {
            "status" => "pass",
            "canonicalTextFrameCount" => REQUIRED_TEXT_FRAMES.length,
            "layoutProfileSha256" => sha256(CONFIG_DIR.join("equipment_icon_layout.config.json")),
            "styleSourceContractSha256" => sha256(CONFIG_DIR.join("style_source_contract.json")),
            "photoRuleCount" => load_json(SOURCE_BUNDLE.join("image_replace.config.json")).fetch("rules").length,
            "planPreservationDeclared" => true,
            "equipmentPlacementCases" => cases.transform_values { |entry| entry.slice("withinArtboard", "overlaps", "componentCount") }
          },
          "requiredPostIllustratorEvidence" => [
            "one and only one リフォームコンテンツ/__renovated_facilities_dynamic__ anchor",
            "one removable __legacy_fixed_equipment__ child containing only the old fixed equipment group",
            "18 TextFrames and 18 logical bounds with no duplicate names",
            "sourceTextFrame/style/run evidence for completion_date, is_it_done, property_type, property_version",
            "four photos, plan, Life Information, bands/QR and fixed decoration preserved",
            "common equipment asset visual equivalence or normal-03-specific component assets"
          ],
          "unresolved" => [
            "Illustrator has intentionally not been executed",
            *inventory.dig("alignment", "reasons")
          ]
        },
        "gate2" => {
          "name" => "canonical_contract",
          "status" => "pass",
          "pass" => true,
          "evidence" => FIXTURE_DIR.to_s,
          "rule" => "The four existing canonical 18-key fixtures are copied, read-only evidence; no template-specific payload is accepted as a substitute."
        },
        "gate3" => {
          "name" => "generator_visual",
          "status" => "not_run",
          "pass" => false,
          "requiredEquipmentSelections" => ["all_default_on", "partial_off", "group_empty"],
          "requiredStyleSourceChecks" => load_style_source_contract.fetch("items"),
          "unresolved" => ["requires Illustrator-generated AI, fresh exporter output, and rendered PDFs"]
        },
        "gate4" => {
          "name" => "residential_e2e",
          "status" => "not_run",
          "pass" => false,
          "unresolved" => ["must use the existing common runtime and Worker without template-name branching"]
        },
        "gate5" => {
          "name" => "release_decision",
          "status" => "not_run",
          "pass" => false,
          "devRegistered" => false,
          "devIsActive" => false,
          "prodAction" => false,
          "userVisualApproval" => false
        }
      },
      "candidateManifest" => manifest,
      "illustrator" => {
        "status" => "ILLUSTRATOR_READY",
        "executed" => false,
        "command" => command,
        "expectedDurationMinutes" => "3-5",
        "stopRequired" => true
      },
      "generatedJsonDirectEdit" => false,
      "runtimeTemplateNameBranchAdded" => false
    }
  end

  def prepare!(build_dir:)
    build_dir = Pathname.new(build_dir).expand_path
    assert!(!build_dir.exist?, "refusing to overwrite isolated build directory: #{build_dir}")
    source_manifest = validate_source_bundle!
    generator_commit = current_commit
    profile = load_layout_profile
    assert!(profile.fetch("destinationLayer") == DESTINATION_LAYER, "equipment destination layer mismatch")
    assert!(profile.fetch("cleanupLayers") == [LEGACY_FIXED_LAYER], "equipment cleanup layer mismatch")
    assert!(profile.fetch("dbPlacementRows").length == 3, "exactly three DB placement rows are required")
    cases = validate_profile_cases!(profile)
    inventory = common_asset_inventory

    input_dir = build_dir.join("input")
    runtime_dir = build_dir.join("runtime")
    qa_dir = build_dir.join("qa")
    release_dir = build_dir.join("release-staging", TEMPLATE_ID, TARGET_VERSION)
    [input_dir, runtime_dir, qa_dir, release_dir].each(&:mkpath)
    FileUtils.cp(SOURCE_BUNDLE.join("base_templete.ai"), input_dir.join("base_templete.ai"), preserve: true)
    FileUtils.cp(SOURCE_BUNDLE.join("text_layout_policy.config.json"), release_dir)
    FileUtils.cp(SOURCE_BUNDLE.join("image_replace.config.json"), release_dir)
    FileUtils.cp(SOURCE_BUNDLE.join("thumbnail.jpg"), release_dir)
    FileUtils.cp(CONFIG_DIR.join("equipment_icon_layout.config.json"), release_dir)
    FileUtils.cp(CONFIG_DIR.join("style_source_contract.json"), qa_dir)
    FileUtils.cp(CONFIG_DIR.join("equipment_anchor.config.json"), qa_dir)
    FileUtils.cp(PATCH_SCRIPT, runtime_dir)
    FileUtils.cp_r(FIXTURE_DIR, qa_dir.join("canonical-fixtures-2026.07.18.1"))

    patch_config = build_patch_config(build_dir)
    patch_config_path = input_dir.join("illustrator-equipment-patch.config.json")
    write_json(patch_config_path, patch_config)
    run_path = build_dir.join("run-illustrator.applescript")
    run_path.write(apple_script(runtime_dir.join(PATCH_SCRIPT.basename), patch_config_path))

    manifest = candidate_manifest(release_dir, generator_commit:)
    write_json(build_dir.join("manifest.candidate.json"), manifest)
    write_json(release_dir.join("manifest.candidate.json"), manifest)
    write_json(qa_dir.join("equipment-placement.json"), equipment_qa(profile:, cases:, inventory:))
    write_json(
      qa_dir.join("runtime-validation.json"),
      runtime_report(build_dir:, profile:, cases:, inventory:, manifest:, generator_commit:)
    )

    assert!(sha256(SOURCE_BUNDLE.join("base_templete.ai")) == source_manifest.fetch("files").fetch("base_templete.ai"), "source AI changed during preparation")
    assert!(sha256(input_dir.join("base_templete.ai")) == source_manifest.fetch("files").fetch("base_templete.ai"), "staged input AI SHA mismatch")
    {
      "status" => "ILLUSTRATOR_READY",
      "buildDir" => build_dir.to_s,
      "runCommand" => "osascript #{run_path}",
      "expectedDurationMinutes" => "3-5",
      "equipmentQa" => qa_dir.join("equipment-placement.json").to_s,
      "runtimeValidation" => qa_dir.join("runtime-validation.json").to_s
    }
  end
end

if $PROGRAM_NAME == __FILE__
  options = {
    build_dir: Normal03EquipmentRelease::ROOT.join(
      "output/residential_validation/normal-03-v1-2026.07.18.2-equipment-r1"
    )
  }
  OptionParser.new do |parser|
    parser.on("--build-dir PATH") { |value| options[:build_dir] = Pathname.new(value) }
  end.parse!

  begin
    puts JSON.pretty_generate(Normal03EquipmentRelease.prepare!(**options))
  rescue Normal03EquipmentRelease::Error => error
    warn "normal-03 equipment preparation failed: #{error.message}"
    exit 1
  end
end
