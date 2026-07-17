#!/usr/bin/env ruby
# frozen_string_literal: true

# Finalize the already Illustrator-generated normal-03-v1 2026.07.18.2 bundle.
# This stages a versioned candidate only; it never registers, activates, pushes,
# or promotes the template.  It writes new QA reports and never edits derived
# worker JSON such as adjusted_text_bounds.json.

require "digest"
require "fileutils"
require "json"
require "open3"
require "optparse"
require "pathname"
require_relative "20260718_prepare_normal_03_equipment_release"

module Normal03EquipmentReleaseFinalizer
  ROOT = Normal03EquipmentRelease::ROOT
  TEMPLATE_ID = Normal03EquipmentRelease::TEMPLATE_ID
  VERSION = Normal03EquipmentRelease::TARGET_VERSION
  REQUIRED_NAMES = Normal03EquipmentRelease::REQUIRED_TEXT_FRAMES
  REQUIRED_ASSET_NAMES = %w[
    base_templete.ai
    text_layout_policy.config.json
    image_replace.config.json
    thumbnail.jpg
  ].freeze

  class Error < StandardError; end

  module_function

  def sha256(path)
    Digest::SHA256.file(path).hexdigest
  end

  def read_json(path)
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

  def current_commit
    stdout, stderr, status = Open3.capture3("git", "-C", ROOT.to_s, "rev-parse", "HEAD")
    raise Error, "cannot resolve source commit: #{stderr}" unless status.success?

    stdout.strip
  end

  def build_manifest(source_commit:, files:, sidecar_files:)
    {
      "templateId" => TEMPLATE_ID,
      "version" => VERSION,
      "sourceCommit" => source_commit,
      "schemaVersion" => 1,
      "files" => files,
      "sidecarFiles" => sidecar_files,
      "releaseEligibility" => false,
      "releaseState" => "candidate_staged_gate1_asset_alignment_fail"
    }
  end

  def validate_exporter_contract!(bounds_document)
    names = bounds_document.fetch("textBounds").map { |entry| entry.fetch("name") }
    assert!(names.sort == REQUIRED_NAMES.sort, "fresh bounds must contain exactly the canonical 18 names")
    assert!(names.uniq.length == names.length, "fresh bounds contains duplicate canonical names")
    contract = Normal03EquipmentRelease.load_style_source_contract
    contract.fetch("items").each do |expected|
      entry = bounds_document.fetch("textBounds").find { |candidate| candidate.fetch("name") == expected.fetch("key") }
      source = entry.fetch("sourceTextFrame")
      assert!(source.fetch("name") == expected.fetch("sourceTextFrame"), "wrong sourceTextFrame for #{expected.fetch('key')}")
      assert!(source.dig("match", "method") == contract.fetch("requiredExporterMatchMethod"), "wrong source match method for #{expected.fetch('key')}")
      assert!(source.fetch("name") != "room_name", "room_name cannot be style source for #{expected.fetch('key')}")
      assert!(entry.fetch("postScriptName") == expected.fetch("postScriptName"), "wrong font for #{expected.fetch('key')}")
      actual_size = Float(entry.fetch("baseFontSize"))
      expected_size = Float(expected.fetch("fontSizePt"))
      tolerance = Float(contract.fetch("fontSizeTolerancePt"))
      assert!((actual_size - expected_size).abs <= tolerance, "wrong font size for #{expected.fetch('key')}")
    end
    {
      "status" => "pass",
      "canonicalTextFrameCount" => names.length,
      "styleSourceContract" => contract.fetch("items").map do |entry|
        {"key" => entry.fetch("key"), "sourceTextFrame" => entry.fetch("sourceTextFrame"), "postScriptName" => entry.fetch("postScriptName"), "fontSizePt" => entry.fetch("fontSizePt")}
      end
    }
  end

  def validate_inputs!(build_dir)
    qa = build_dir.join("qa")
    patch = read_json(qa.join("illustrator-patch-report.json"))
    audit = read_json(qa.join("gate1-ai-audit.json"))
    bounds = read_json(qa.join("base_text_bounds.json"))
    assert!(patch.fetch("status") == "pass", "Illustrator patch did not pass")
    assert!(patch.dig("anchor", "destinationLayer") == Normal03EquipmentRelease::DESTINATION_LAYER, "destination anchor mismatch")
    assert!(patch.dig("anchor", "legacyFixedLayer") == Normal03EquipmentRelease::LEGACY_FIXED_LAYER, "legacy cleanup anchor mismatch")
    assert!(patch.dig("anchor", "cleanupTargetIdentifiable"), "legacy cleanup target is not identifiable")
    assert!(audit.fetch("status") == "pass", "AI static audit did not pass")
    assert!(audit.dig("canonicalTextFrames", "exactlyOneEach"), "canonical TextFrames are not one-to-one")
    assert!(audit.dig("logicalBounds", "exactlyOneEach"), "logical bounds are not one-to-one")
    assert!(audit.dig("photos", "missing").empty?, "photo frame regression")
    assert!(audit.dig("plan", "itemCount").positive?, "plan regression")
    [patch, audit, bounds, validate_exporter_contract!(bounds)]
  end

  def stage!(build_dir:, target_dir:)
    build_dir = Pathname.new(build_dir).expand_path
    target_dir = Pathname.new(target_dir).expand_path
    assert!(!target_dir.exist?, "refusing to overwrite versioned bundle: #{target_dir}")
    patch, audit, bounds, exporter_contract = validate_inputs!(build_dir)
    staging = build_dir.join("release-staging", TEMPLATE_ID, VERSION)
    output_ai = build_dir.join("output", "base_templete.ai")
    source_files = {
      "base_templete.ai" => output_ai,
      "text_layout_policy.config.json" => staging.join("text_layout_policy.config.json"),
      "image_replace.config.json" => staging.join("image_replace.config.json"),
      "thumbnail.jpg" => staging.join("thumbnail.jpg")
    }
    source_files.each do |name, path|
      assert!(path.file? && path.size.positive?, "release asset missing: #{name}")
    end
    sidecar = Normal03EquipmentRelease::CONFIG_DIR.join("equipment_icon_layout.config.json")
    assert!(sidecar.file?, "equipment profile sidecar missing")

    target_dir.mkpath
    source_files.each { |name, source| FileUtils.cp(source, target_dir.join(name)) }
    FileUtils.cp(sidecar, target_dir.join(sidecar.basename))
    file_hashes = REQUIRED_ASSET_NAMES.to_h { |name| [name, sha256(target_dir.join(name))] }
    sidecar_hashes = {sidecar.basename.to_s => sha256(target_dir.join(sidecar.basename))}
    manifest = build_manifest(source_commit: current_commit, files: file_hashes, sidecar_files: sidecar_hashes)
    write_json(target_dir.join("manifest.json"), manifest)

    inventory = Normal03EquipmentRelease.common_asset_inventory
    report = {
      "schemaVersion" => 1,
      "templateId" => TEMPLATE_ID,
      "version" => VERSION,
      "status" => "fail",
      "pass" => false,
      "promotionAllowed" => false,
      "gate" => "gate1_static_bundle_final",
      "coreStaticContract" => {
        "status" => "pass",
        "illustratorPatch" => patch,
        "aiAudit" => audit,
        "exporterContract" => exporter_contract,
        "freshTextBoundsSha256" => sha256(build_dir.join("qa", "base_text_bounds.json")),
        "generatedJsonDirectEdit" => false,
        "runtimeTemplateNameBranchAdded" => false
      },
      "equipmentContract" => {
        "anchorStatus" => "pass",
        "destinationLayer" => Normal03EquipmentRelease::DESTINATION_LAYER,
        "cleanupLayer" => Normal03EquipmentRelease::LEGACY_FIXED_LAYER,
        "placementProfileSha256" => sidecar_hashes.fetch(sidecar.basename.to_s),
        "assetAlignment" => inventory.fetch("alignment")
      },
      "bundle" => {
        "path" => target_dir.to_s,
        "manifest" => manifest,
        "manifestSha256" => sha256(target_dir.join("manifest.json")),
        "files" => file_hashes.merge("manifest.json" => sha256(target_dir.join("manifest.json"))),
        "sidecarFiles" => sidecar_hashes
      },
      "unresolved" => inventory.dig("alignment", "reasons"),
      "releaseState" => "candidate_staged_not_eligible",
      "devRegistered" => false,
      "prodAction" => false,
      "pushPerformed" => false
    }
    write_json(build_dir.join("qa", "gate1-final.json"), report)
    report
  end
end

if $PROGRAM_NAME == __FILE__
  options = {
    build_dir: Normal03EquipmentRelease::ROOT.join("output/residential_validation/normal-03-v1-2026.07.18.2-equipment-r3"),
    target_dir: Normal03EquipmentRelease::ROOT.join("templates/normal-03-v1/2026.07.18.2")
  }
  OptionParser.new do |parser|
    parser.on("--build-dir PATH") { |value| options[:build_dir] = Pathname.new(value) }
    parser.on("--target-dir PATH") { |value| options[:target_dir] = Pathname.new(value) }
  end.parse!

  begin
    puts JSON.pretty_generate(Normal03EquipmentReleaseFinalizer.stage!(**options))
  rescue Normal03EquipmentReleaseFinalizer::Error => error
    warn "normal-03 equipment finalization failed: #{error.message}"
    exit 1
  end
end
