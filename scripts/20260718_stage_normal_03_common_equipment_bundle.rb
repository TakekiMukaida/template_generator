#!/usr/bin/env ruby
# frozen_string_literal: true

# Stage an immutable normal-03-v1 2026.07.18.4 bundle that uses the existing
# shared equipment icon master.  It does not upload a component override and
# it does not modify an existing template version, runtime, or derived JSON.

require "digest"
require "fileutils"
require "json"
require "open3"
require "pathname"

module Normal03CommonEquipmentBundle
  ROOT = Pathname.new(__dir__).parent.expand_path.freeze
  TEMPLATE_ID = "normal-03-v1"
  SOURCE_VERSION = "2026.07.18.2"
  TARGET_VERSION = ENV.fetch("NORMAL03_TARGET_VERSION", "2026.07.18.4")
  SOURCE_BUNDLE = ROOT.join("templates", TEMPLATE_ID, SOURCE_VERSION).freeze
  TARGET_BUNDLE = ROOT.join("templates", TEMPLATE_ID, TARGET_VERSION).freeze
  SOURCE_PROFILE = ROOT.join("config", TEMPLATE_ID, SOURCE_VERSION, "equipment_icon_layout.config.json").freeze
  TARGET_PROFILE = ROOT.join("config", TEMPLATE_ID, TARGET_VERSION, "equipment_icon_layout.config.json").freeze
  SOURCE_STATIC_AUDIT = ROOT.join("output/residential_validation/normal-03-v1-2026.07.18.2-equipment-r3/qa/gate1-ai-audit.json").freeze
  REQUIRED_FILES = %w[
    base_templete.ai
    text_layout_policy.config.json
    image_replace.config.json
    thumbnail.jpg
  ].freeze
  # The current DEV shared master has three label assets and these nine item
  # assets.  Do not reference a template-specific or absent shared asset.
  SHARED_MASTER_ITEM_COMPONENTS = %w[
    system_kitchen unit_bath washstand toilet fittings dishwasher
    all_wallpaper flooring house_cleaning
  ].freeze

  class Error < StandardError; end

  module_function

  def assert!(condition, message)
    raise Error, message unless condition
  end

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

  def current_commit
    stdout, stderr, status = Open3.capture3("git", "-C", ROOT.to_s, "rev-parse", "HEAD")
    raise Error, "cannot resolve generator commit: #{stderr}" unless status.success?

    stdout.strip
  end

  def inherited_static_contract!
    audit = read_json(SOURCE_STATIC_AUDIT)
    assert!(audit.fetch("status") == "pass", "source static audit did not pass")
    assert!(audit.dig("canonicalTextFrames", "exactlyOneEach"), "canonical TextFrames are not one-to-one")
    assert!(audit.dig("logicalBounds", "exactlyOneEach"), "logical bounds are not one-to-one")
    assert!(audit.dig("photos", "missing").empty?, "photo frame regression")
    assert!(audit.dig("plan", "itemCount").positive?, "plan regression")
    assert!(audit.dig("fonts", "installed", "missing").empty?, "font regression")
    audit
  end

  def shared_master_profile(profile)
    sanitized = JSON.parse(JSON.generate(profile))
    sanitized.fetch("groups").each do |group|
      requested = group.fetch("orderedItemComponentIds")
      retained = requested.select { |component| SHARED_MASTER_ITEM_COMPONENTS.include?(component) }
      omitted = requested - retained
      assert!(omitted.all? { |component| component == "pipe_update" }, "unavailable shared component: #{omitted.join(', ')}")
      group["orderedItemComponentIds"] = retained
    end
    configured = sanitized.fetch("groups").flat_map { |group| group.fetch("orderedItemComponentIds") }.sort
    assert!(configured == SHARED_MASTER_ITEM_COMPONENTS.sort, "profile does not exactly match the DEV shared item master")
    sanitized
  end

  def stage!
    assert!(!TARGET_BUNDLE.exist?, "refusing to overwrite versioned bundle: #{TARGET_BUNDLE}")
    assert!(!TARGET_PROFILE.exist?, "refusing to overwrite versioned profile: #{TARGET_PROFILE}")
    inherited_static_contract!
    profile = shared_master_profile(read_json(SOURCE_PROFILE))
    assert!(!profile.key?("componentAssets"), "shared-icon release must not override common component blobs")
    assert!(profile.fetch("destinationLayer") == "リフォームコンテンツ/__renovated_facilities_dynamic__", "equipment anchor mismatch")
    assert!(profile.fetch("cleanupLayers") == ["リフォームコンテンツ/__renovated_facilities_dynamic__/__legacy_fixed_equipment__"], "equipment cleanup mismatch")

    TARGET_BUNDLE.mkpath
    REQUIRED_FILES.each do |name|
      source = SOURCE_BUNDLE.join(name)
      assert!(source.file? && source.size.positive?, "source bundle asset missing: #{source}")
      FileUtils.cp(source, TARGET_BUNDLE.join(name))
    end
    write_json(TARGET_PROFILE, profile)
    write_json(TARGET_BUNDLE.join("equipment_icon_layout.config.json"), profile)
    files = REQUIRED_FILES.to_h { |name| [name, sha256(TARGET_BUNDLE.join(name))] }
    manifest = {
      "templateId" => TEMPLATE_ID,
      "version" => TARGET_VERSION,
      "sourceCommit" => current_commit,
      "schemaVersion" => 1,
      "files" => files,
      "sidecarFiles" => {"equipment_icon_layout.config.json" => sha256(TARGET_BUNDLE.join("equipment_icon_layout.config.json"))},
      "equipmentIcons" => {"source" => "shared_master", "assetCount" => 12, "componentAssetsOverride" => false},
      "releaseEligibility" => false,
      "releaseState" => "candidate_staged_shared_equipment_gate3_pending"
    }
    write_json(TARGET_BUNDLE.join("manifest.json"), manifest)
    report = {
      "schemaVersion" => 1,
      "templateId" => TEMPLATE_ID,
      "version" => TARGET_VERSION,
      "gate1" => {"status" => "pass", "inheritedStaticAudit" => SOURCE_STATIC_AUDIT.to_s, "manifestSha256" => sha256(TARGET_BUNDLE.join("manifest.json"))},
      "gate2" => {"status" => "inherited", "reason" => "base AI and text policy are byte-identical to 2026.07.18.2; only version and equipment profile are staged"},
      "equipmentIcons" => {
        "source" => "shared_master",
        "assetCount" => 12,
        "unavailableSourceProfileComponents" => ["pipe_update"],
        "uploadRequired" => false,
        "componentAssetsOverride" => false
      },
      "generatedJsonDirectEdit" => false,
      "runtimeTemplateNameBranchAdded" => false,
      "devRegistered" => false,
      "prodAction" => false,
      "pushPerformed" => false,
      "unresolved" => ["DEV import must regenerate the derived text bounds from this new base AI.", "Gate 3/4 remain required before user visual review."]
    }
    qa = ROOT.join("output/residential_validation/normal-03-v1-2026.07.18.4-common-equipment-r1/qa")
    write_json(qa.join("runtime-validation.json"), report)
    report
  end
end

if $PROGRAM_NAME == __FILE__
  begin
    puts JSON.pretty_generate(Normal03CommonEquipmentBundle.stage!)
  rescue Normal03CommonEquipmentBundle::Error => error
    warn "normal-03 common equipment bundle staging failed: #{error.message}"
    exit 1
  end
end
