#!/usr/bin/env ruby
# frozen_string_literal: true

# Reproducibly stage normal-03-v1 2026.07.18.3 from the already-validated
# 2026.07.18.2 base bundle and freshly generated vector equipment assets.
# This script deliberately never touches a worker-derived JSON, the common
# residential equipment assets, a database, a runtime, or an existing bundle.

require "digest"
require "fileutils"
require "json"
require "open3"
require "optparse"
require "pathname"

module Normal03EquipmentColorBundle
  ROOT = Pathname.new(__dir__).parent.expand_path.freeze
  TEMPLATE_ID = "normal-03-v1"
  SOURCE_VERSION = "2026.07.18.2"
  TARGET_VERSION = "2026.07.18.3"
  SOURCE_BUNDLE = ROOT.join("templates", TEMPLATE_ID, SOURCE_VERSION).freeze
  TARGET_BUNDLE = ROOT.join("templates", TEMPLATE_ID, TARGET_VERSION).freeze
  SOURCE_PROFILE = ROOT.join("config", TEMPLATE_ID, SOURCE_VERSION, "equipment_icon_layout.config.json").freeze
  TARGET_PROFILE = ROOT.join("config", TEMPLATE_ID, TARGET_VERSION, "equipment_icon_layout.config.json").freeze
  QA_DIR = ROOT.join("output/residential_validation/normal-03-v1-2026.07.18.3-equipment-colors-r1/qa").freeze
  VARIANT_DIR = ROOT.join("output/residential_validation/normal-03-v1-2026.07.18.3-equipment-colors-r1/component-assets").freeze
  SOURCE_STATIC_AUDIT = ROOT.join("output/residential_validation/normal-03-v1-2026.07.18.2-equipment-r3/qa/gate1-ai-audit.json").freeze
  SOURCE_RUNTIME_VALIDATION = ROOT.join("output/residential_validation/normal-03-v1-2026.07.18.2-equipment-r3/qa/runtime-validation.json").freeze
  DESTINATION_LAYER = "リフォームコンテンツ/__renovated_facilities_dynamic__"
  LEGACY_FIXED_LAYER = "#{DESTINATION_LAYER}/__legacy_fixed_equipment__"
  REQUIRED_BUNDLE_ASSETS = %w[
    base_templete.ai
    text_layout_policy.config.json
    image_replace.config.json
    thumbnail.jpg
  ].freeze
  COMPONENT_KEYS = %w[
    new_exchange_label system_kitchen unit_bath washstand toilet fittings dishwasher pipe_update
    new_replace_label all_wallpaper flooring other_label house_cleaning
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

  def source_commit
    stdout, stderr, status = Open3.capture3("git", "-C", ROOT.to_s, "rev-parse", "HEAD")
    raise Error, "cannot resolve generator commit: #{stderr}" unless status.success?

    stdout.strip
  end

  def component_blob_key(key)
    "equipment-icons/#{TEMPLATE_ID}/#{TARGET_VERSION}/#{key}.ai"
  end

  def component_source(key)
    VARIANT_DIR.join("#{key}.ai")
  end

  def no_embedded_images?(path)
    stdout, stderr, status = Open3.capture3("pdfimages", "-list", path.to_s)
    raise Error, "pdfimages failed for #{path}: #{stderr}" unless status.success?

    rows = stdout.lines.drop_while { |line| !line.start_with?("---") }.drop(1).map(&:strip).reject(&:empty?)
    rows.empty?
  end

  def validate_variant_assets!
    COMPONENT_KEYS.each do |key|
      path = component_source(key)
      assert!(path.file? && path.size.positive?, "missing color variant AI: #{path}")
      header = path.open("rb") { |file| file.read(4) }
      assert!(header == "%PDF", "variant AI must be PDF-compatible: #{path}")
      assert!(no_embedded_images?(path), "variant AI contains embedded raster image: #{path}")
    end
  end

  def build_profile
    profile = read_json(SOURCE_PROFILE)
    assert!(profile.fetch("destinationLayer") == DESTINATION_LAYER, "source profile destination layer changed")
    assert!(profile.fetch("cleanupLayers") == [LEGACY_FIXED_LAYER], "source profile cleanup contract changed")
    group_keys = profile.fetch("groups").map { |group| group.fetch("key") }
    assert!(group_keys == %w[new_exchange new_replace other], "source profile group contract changed")
    profile["componentAssets"] = COMPONENT_KEYS.to_h { |key| [key, component_blob_key(key)] }
    profile["componentAssetStyle"] = {
      "itemCard" => "transparent",
      "itemPictogram" => "normal_03_cmyk_60_20_70_0",
      "itemCaption" => "black",
      "labelText" => "black",
      "variantGenerator" => "20260718_build_normal_03_equipment_color_variants.jsx"
    }
    profile
  end

  def inherited_base_static_contract!
    audit = read_json(SOURCE_STATIC_AUDIT)
    assert!(audit.fetch("status") == "pass", "source base static audit did not pass")
    assert!(audit.dig("canonicalTextFrames", "exactlyOneEach"), "source base does not have exactly one of each canonical TextFrame")
    assert!(audit.dig("logicalBounds", "exactlyOneEach"), "source base does not have exactly one logical bound per canonical key")
    assert!(audit.dig("layers", "missing").empty?, "source base is missing required layers")
    assert!(audit.dig("photos", "missing").empty?, "source base is missing a photo frame")
    assert!(Integer(audit.dig("plan", "itemCount")) > 0, "source base is missing its plan")
    assert!(audit.dig("fonts", "installed", "missing").empty?, "source base has missing fonts")
    {
      "sourceAuditPath" => SOURCE_STATIC_AUDIT.to_s,
      "sourceAuditSha256" => sha256(SOURCE_STATIC_AUDIT),
      "textFrames" => audit.fetch("canonicalTextFrames"),
      "logicalBounds" => audit.fetch("logicalBounds"),
      "layers" => audit.fetch("layers"),
      "photos" => audit.fetch("photos"),
      "plan" => audit.fetch("plan"),
      "fonts" => audit.fetch("fonts")
    }
  end

  def validate_staged_bundle!
    assert!(TARGET_BUNDLE.directory?, "staged bundle missing: #{TARGET_BUNDLE}")
    REQUIRED_BUNDLE_ASSETS.each { |name| assert!(TARGET_BUNDLE.join(name).file?, "staged required asset missing: #{name}") }
    manifest = read_json(TARGET_BUNDLE.join("manifest.json"))
    assert!(manifest.fetch("templateId") == TEMPLATE_ID && manifest.fetch("version") == TARGET_VERSION, "staged manifest identity mismatch")
    profile = read_json(TARGET_BUNDLE.join("equipment_icon_layout.config.json"))
    assert!(profile.fetch("componentAssets").keys.sort == COMPONENT_KEYS.sort, "staged component override map is incomplete")
    validate_variant_assets!
    COMPONENT_KEYS.each do |key|
      staged = TARGET_BUNDLE.join("equipment-icons", "#{key}.ai")
      assert!(staged.file?, "staged component asset missing: #{staged}")
      assert!(sha256(staged) == sha256(component_source(key)), "staged component asset checksum mismatch: #{key}")
      assert!(no_embedded_images?(staged), "staged component asset contains an image: #{key}")
    end
    [manifest, profile]
  end

  def verify!
    manifest, profile = validate_staged_bundle!
    inherited = inherited_base_static_contract!
    core_hashes = REQUIRED_BUNDLE_ASSETS.to_h { |name| [name, sha256(TARGET_BUNDLE.join(name))] }
    report = {
      "schemaVersion" => 1,
      "templateId" => TEMPLATE_ID,
      "version" => TARGET_VERSION,
      "gate" => "gate1_static_bundle_color_assets",
      "status" => "pass",
      "pass" => true,
      "inheritedBaseStaticContract" => inherited,
      "bundle" => {
        "path" => TARGET_BUNDLE.to_s,
        "manifestSha256" => sha256(TARGET_BUNDLE.join("manifest.json")),
        "fiveRequiredAssets" => core_hashes.merge("manifest.json" => sha256(TARGET_BUNDLE.join("manifest.json")))
      },
      "equipmentContract" => {
        "destinationLayer" => profile.fetch("destinationLayer"),
        "cleanupLayer" => profile.fetch("cleanupLayers").first,
        "componentAssetCount" => COMPONENT_KEYS.length,
        "componentAssets" => COMPONENT_KEYS.map do |key|
          path = TARGET_BUNDLE.join("equipment-icons", "#{key}.ai")
          {"key" => key, "bundlePath" => path.to_s, "runtimeBlobKey" => profile.fetch("componentAssets").fetch(key), "sha256" => sha256(path), "embeddedImages" => 0, "pdfCompatibleAi" => true}
        end,
        "style" => profile.fetch("componentAssetStyle")
      },
      "generatedJsonDirectEdit" => false,
      "runtimeTemplateNameBranchAdded" => false,
      "sourceBundle" => {"version" => SOURCE_VERSION, "path" => SOURCE_BUNDLE.to_s},
      "unresolved" => [
        "Gate 3/4 actual worker rendering remains required.",
        "Group label variants follow the requested white-to-black conversion; they do not reproduce the source artwork's green badge background."
      ],
      "devRegistered" => false,
      "prodAction" => false,
      "pushPerformed" => false
    }
    write_json(QA_DIR.join("gate1-color-assets.json"), report)
    source_runtime = read_json(SOURCE_RUNTIME_VALIDATION)
    gate2 = source_runtime.dig("gates", "gate2")
    assert!(gate2 && gate2["status"] == "pass", "source canonical contract evidence did not pass")
    runtime_validation = {
      "schemaVersion" => 1,
      "templateId" => TEMPLATE_ID,
      "version" => TARGET_VERSION,
      "responsibility" => "normal-03-v1 2026.07.18.3 equipment color-variant bundle only; no shared runtime/Worker, other template, DEV, PROD, push, or activation action",
      "processBaseline" => {
        "status" => "inherited",
        "sourceVersion" => SOURCE_VERSION,
        "baseAiSha256" => core_hashes.fetch("base_templete.ai"),
        "canonicalContract" => {"status" => "pass", "evidence" => gate2.fetch("evidence"), "rule" => gate2.fetch("rule")}
      },
      "qualityGate" => {
        "status" => "pending_gate3",
        "reason" => "equipment variants have static/vector evidence only; actual generic runtime rendering has not run"
      },
      "gates" => {
        "gate1" => {"status" => "pass", "evidence" => QA_DIR.join("gate1-color-assets.json").to_s},
        "gate2" => {"status" => "pass", "inheritedFrom" => SOURCE_RUNTIME_VALIDATION.to_s, "sameBaseAi" => true, "sameTextPolicy" => true, "equipmentProfileDoesNotModifyCanonicalText" => true},
        "gate3" => {"status" => "not_run", "required" => ["all_default_on", "partial_off", "group_empty", "source-reference/144DPI/sRGB diff", "four photos/plan/Life Information/fixed elements regression"]},
        "gate4" => {"status" => "not_run", "required" => "residential API to Worker to Illustrator E2E using componentAssets blob-key overrides"},
        "gate5" => {"status" => "not_run", "devRegistered" => false, "devIsActive" => false, "prodAction" => false, "pushPerformed" => false, "userVisualApproval" => false}
      },
      "unresolved" => report.fetch("unresolved"),
      "generatedJsonDirectEdit" => false,
      "runtimeTemplateNameBranchAdded" => false
    }
    write_json(QA_DIR.join("runtime-validation-color-assets.json"), runtime_validation)
    report
  end

  def stage!
    assert!(!TARGET_BUNDLE.exist?, "refusing to overwrite versioned bundle: #{TARGET_BUNDLE}")
    assert!(!TARGET_PROFILE.exist?, "refusing to overwrite versioned profile: #{TARGET_PROFILE}")
    assert!(SOURCE_BUNDLE.directory?, "source bundle missing: #{SOURCE_BUNDLE}")
    validate_variant_assets!
    profile = build_profile

    TARGET_BUNDLE.mkpath
    REQUIRED_BUNDLE_ASSETS.each do |name|
      source = SOURCE_BUNDLE.join(name)
      assert!(source.file? && source.size.positive?, "source bundle asset missing: #{source}")
      FileUtils.cp(source, TARGET_BUNDLE.join(name))
    end
    write_json(TARGET_PROFILE, profile)
    write_json(TARGET_BUNDLE.join("equipment_icon_layout.config.json"), profile)
    component_dir = TARGET_BUNDLE.join("equipment-icons")
    component_dir.mkpath
    COMPONENT_KEYS.each { |key| FileUtils.cp(component_source(key), component_dir.join("#{key}.ai")) }

    core_hashes = REQUIRED_BUNDLE_ASSETS.to_h { |name| [name, sha256(TARGET_BUNDLE.join(name))] }
    profile_hash = sha256(TARGET_BUNDLE.join("equipment_icon_layout.config.json"))
    component_hashes = COMPONENT_KEYS.to_h { |key| ["equipment-icons/#{key}.ai", sha256(component_dir.join("#{key}.ai"))] }
    manifest = {
      "templateId" => TEMPLATE_ID,
      "version" => TARGET_VERSION,
      "sourceCommit" => source_commit,
      "schemaVersion" => 1,
      "files" => core_hashes,
      "sidecarFiles" => {"equipment_icon_layout.config.json" => profile_hash},
      "componentAssets" => component_hashes,
      "releaseEligibility" => false,
      "releaseState" => "candidate_staged_color_variants_gate1_pass_gate3_pending"
    }
    write_json(TARGET_BUNDLE.join("manifest.json"), manifest)

    verify!
  end

  def refresh_manifest!
    manifest, _profile = validate_staged_bundle!
    core_hashes = REQUIRED_BUNDLE_ASSETS.to_h { |name| [name, sha256(TARGET_BUNDLE.join(name))] }
    profile_hash = sha256(TARGET_BUNDLE.join("equipment_icon_layout.config.json"))
    component_dir = TARGET_BUNDLE.join("equipment-icons")
    component_hashes = COMPONENT_KEYS.to_h { |key| ["equipment-icons/#{key}.ai", sha256(component_dir.join("#{key}.ai"))] }
    manifest["sourceCommit"] = source_commit
    manifest["files"] = core_hashes
    manifest["sidecarFiles"] = {"equipment_icon_layout.config.json" => profile_hash}
    manifest["componentAssets"] = component_hashes
    manifest["releaseEligibility"] = false
    manifest["releaseState"] = "candidate_staged_color_variants_gate1_pass_gate3_pending"
    write_json(TARGET_BUNDLE.join("manifest.json"), manifest)
    verify!
  end
end

if $PROGRAM_NAME == __FILE__
  options = {verify_only: false, refresh_manifest: false}
  OptionParser.new do |parser|
    parser.on("--verify") { options[:verify_only] = true }
    parser.on("--refresh-manifest") { options[:refresh_manifest] = true }
  end.parse!
  begin
    result = if options[:refresh_manifest]
      Normal03EquipmentColorBundle.refresh_manifest!
    elsif options[:verify_only]
      Normal03EquipmentColorBundle.verify!
    else
      Normal03EquipmentColorBundle.stage!
    end
    puts JSON.pretty_generate(result)
  rescue Normal03EquipmentColorBundle::Error => error
    warn "normal-03 color bundle staging failed: #{error.message}"
    exit 1
  end
end
