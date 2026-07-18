# frozen_string_literal: true

require "digest"
require "fileutils"
require "json"
require "minitest/autorun"
require "tmpdir"
require_relative "../scripts/lib/template_source_bundle_preflight"

class TemplateSourceBundlePreflightTest < Minitest::Test
  TEMPLATE_ID = "normal-02"
  VERSION = "2026.07.18.1"
  SOURCE_COMMIT = "a" * 40
  BASE_ASSETS = {
    "base_templete.ai" => "illustratorSource",
    "text_layout_policy.config.json" => "textLayoutPolicy",
    "image_replace.config.json" => "imageReplacementPolicy",
    "thumbnail.jpg" => "thumbnail",
  }.freeze

  def setup
    @tmpdir = Dir.mktmpdir
    @bundle_dir = File.join(@tmpdir, "templates", TEMPLATE_ID, VERSION)
    FileUtils.mkdir_p(@bundle_dir)
    File.binwrite(File.join(@bundle_dir, "base_templete.ai"), "ai source")
    write_json(
      "text_layout_policy.config.json",
      {
        "templateDisplayRules" => [
          {
            "type" => "joinDisplayText",
            "target" => "railway",
            "sources" => %w[railway line],
            "separator" => "",
            "clearConsumedSources" => true,
          },
        ],
        "items" => {
          "railway" => {},
          "line" => {},
        },
      },
    )
    write_json("image_replace.config.json", { "rules" => [] })
    File.binwrite(File.join(@bundle_dir, "thumbnail.jpg"), "jpeg source")
    write_manifest
  end

  def teardown
    FileUtils.remove_entry(@tmpdir)
  end

  def test_valid_disabled_bundle_is_closed_and_machine_decidable
    result = validate

    assert_equal "pass", result.fetch("status")
    assert_empty result.fetch("failures")
    assert_equal BASE_ASSETS.keys.sort, result.dig("evidence", "assetPaths")
    assert_equal false, result.dig("evidence", "equipmentIconsEnabled")
    assert_equal "text_layout_policy.config.json",
      result.dig("evidence", "templateDisplayRulesSource")
  end

  def test_fails_when_manifested_asset_is_missing
    FileUtils.rm(File.join(@bundle_dir, "thumbnail.jpg"))

    assert_failure "missing_asset:thumbnail.jpg"
  end

  def test_fails_when_bundle_contains_unlisted_sidecar
    write_json("template_specific_rules.json", { "rules" => [] })

    assert_failure "unlisted_asset:template_specific_rules.json"
  end

  def test_fails_when_asset_sha_does_not_match
    File.binwrite(File.join(@bundle_dir, "thumbnail.jpg"), "changed")

    assert_failure "sha256_mismatch:thumbnail.jpg"
  end

  def test_fails_for_unknown_asset_role
    manifest = read_manifest
    manifest.fetch("assets").first["role"] = "normal02SpecialFile"
    write_manifest(manifest)

    assert_failure "unknown_asset_role:normal02SpecialFile"
  end

  def test_fails_when_equipment_is_disabled_but_profile_is_manifested
    add_equipment_profile({ "version" => 2 })
    manifest = read_manifest
    manifest.dig("capabilities", "equipmentIcons")["enabled"] = false
    write_manifest(manifest)

    assert_failure "equipment_profile_present_while_disabled"
  end

  def test_fails_when_disabled_bundle_has_db_rows_or_runtime_request
    result = validate(
      deployment_state: {
        "equipmentPlacementRows" => [{ "groupId" => "new_exchange" }],
        "runtimeEquipmentRequest" => true,
      },
    )

    assert_includes result.fetch("failures"), "equipment_db_rows_present_while_disabled"
    assert_includes result.fetch("failures"), "equipment_runtime_request_present_while_disabled"
  end

  def test_fails_when_equipment_is_enabled_without_profile
    manifest = read_manifest
    manifest.dig("capabilities", "equipmentIcons")["enabled"] = true
    write_manifest(manifest)

    assert_failure "equipment_enabled_contract_not_supported"
  end

  def test_does_not_define_a_competing_enabled_equipment_profile_schema
    add_equipment_profile(
      {
        "version" => 2,
        "coordinateSystem" => "artboard_top_left",
        "region" => { "leftPt" => 0, "topPt" => 0, "widthPt" => 100, "heightPt" => 50 },
        "validation" => { "artboardWidthPt" => 842, "artboardHeightPt" => 595 },
        "dbPlacementRows" => [],
        "groups" => [],
      },
    )

    result = validate

    assert_includes result.fetch("failures"), "equipment_enabled_contract_not_supported"
    refute result.fetch("failures").any? { |failure| failure.start_with?("invalid_equipment_profile_") }
  end

  def test_fails_closed_for_unknown_display_rule_type
    policy = read_json("text_layout_policy.config.json")
    policy.fetch("templateDisplayRules").first["type"] = "joinDisplayTexts"
    write_json("text_layout_policy.config.json", policy)
    refresh_asset_sha("text_layout_policy.config.json")

    result = validate

    assert_includes result.fetch("failures"), "unknown_template_display_rule_type:0:joinDisplayTexts"
  end

  def test_fails_closed_for_typoed_display_rule_field
    policy = read_json("text_layout_policy.config.json")
    policy.fetch("templateDisplayRules").first["omitEmptySource"] = true
    write_json("text_layout_policy.config.json", policy)
    refresh_asset_sha("text_layout_policy.config.json")

    result = validate

    assert_includes result.fetch("failures"), "unknown_template_display_rule_field:0:omitEmptySource"
  end

  def test_fails_closed_when_join_rule_references_undeclared_items_or_has_invalid_types
    policy = read_json("text_layout_policy.config.json")
    rule = policy.fetch("templateDisplayRules").first
    rule["target"] = "missing_target"
    rule["sources"] = ["railway", "missing_source"]
    rule["separator"] = 7
    rule["clearConsumedSources"] = "true"
    rule["omitEmptySources"] = "true"
    write_json("text_layout_policy.config.json", policy)
    refresh_asset_sha("text_layout_policy.config.json")

    result = validate

    assert_includes result.fetch("failures"), "undeclared_template_display_rule_target:0:missing_target"
    assert_includes result.fetch("failures"), "undeclared_template_display_rule_source:0:missing_source"
    assert_includes result.fetch("failures"), "invalid_template_display_rule_separator:0"
    assert_includes result.fetch("failures"), "invalid_template_display_rule_clear_consumed_sources:0"
    assert_includes result.fetch("failures"), "invalid_template_display_rule_omit_empty_sources:0"
  end

  def test_fails_closed_for_duplicate_display_rule_targets
    policy = read_json("text_layout_policy.config.json")
    policy.fetch("templateDisplayRules") << policy.fetch("templateDisplayRules").first.dup
    write_json("text_layout_policy.config.json", policy)
    refresh_asset_sha("text_layout_policy.config.json")

    assert_failure "duplicate_template_display_rule_target:railway"
  end

  def test_accepts_actual_normal01_derived_item_target_in_v2_policy
    normal01_policy_path = File.expand_path(
      "../templates/normal-01/2026.07.18.2/text_layout_policy.config.json",
      __dir__,
    )
    write_json(
      "text_layout_policy.config.json",
      JSON.parse(File.read(normal01_policy_path)),
    )
    refresh_asset_sha("text_layout_policy.config.json")

    result = validate

    assert_equal "pass", result.fetch("status"), result.fetch("failures").join("\n")
    assert_empty result.fetch("failures")
  end

  def test_fails_closed_for_invalid_or_colliding_derived_items
    policy = read_json("text_layout_policy.config.json")
    policy["derivedItems"] = {
      "" => {},
      "railway" => {},
      "invalid_shape" => [],
    }
    write_json("text_layout_policy.config.json", policy)
    refresh_asset_sha("text_layout_policy.config.json")

    result = validate

    assert_includes result.fetch("failures"), "invalid_text_layout_policy_derived_item_name"
    assert_includes result.fetch("failures"), "duplicate_text_layout_policy_item:railway"
    assert_includes result.fetch("failures"), "invalid_text_layout_policy_derived_item:invalid_shape"
  end

  private

  def validate(deployment_state: default_deployment_state)
    TemplateSourceBundlePreflight.validate(
      bundle_dir: @bundle_dir,
      expected_template_id: TEMPLATE_ID,
      expected_version: VERSION,
      repository_root: @tmpdir,
      deployment_state:,
      verify_source_commit: false,
    )
  end

  def default_deployment_state
    {
      "equipmentPlacementRows" => [],
      "runtimeEquipmentRequest" => false,
    }
  end

  def assert_failure(code)
    result = validate
    assert_equal "fail", result.fetch("status")
    assert_includes result.fetch("failures"), code
  end

  def add_equipment_profile(profile)
    write_json("equipment_profile.json", profile)
    manifest = read_manifest
    manifest.fetch("assets") << asset_entry("equipment_profile.json", "equipmentProfile")
    manifest.dig("capabilities", "equipmentIcons")["enabled"] = true
    write_manifest(manifest)
  end

  def read_json(path)
    JSON.parse(File.read(File.join(@bundle_dir, path)))
  end

  def refresh_asset_sha(path)
    manifest = read_manifest
    asset = manifest.fetch("assets").find { |entry| entry["path"] == path }
    asset["sha256"] = Digest::SHA256.file(File.join(@bundle_dir, path)).hexdigest
    write_manifest(manifest)
  end

  def write_manifest(manifest = nil)
    manifest ||= {
      "schemaVersion" => 2,
      "templateId" => TEMPLATE_ID,
      "version" => VERSION,
      "sourceCommit" => SOURCE_COMMIT,
      "assets" => BASE_ASSETS.map { |path, role| asset_entry(path, role) },
      "capabilities" => {
        "equipmentIcons" => {
          "enabled" => false,
          "disabledReason" => "No authoritative placement profile exists for this source version.",
        },
      },
    }
    write_json("manifest.json", manifest)
  end

  def read_manifest
    JSON.parse(File.read(File.join(@bundle_dir, "manifest.json")))
  end

  def asset_entry(path, role)
    {
      "path" => path,
      "role" => role,
      "sha256" => Digest::SHA256.file(File.join(@bundle_dir, path)).hexdigest,
    }
  end

  def write_json(path, payload)
    File.write(
      File.join(@bundle_dir, path),
      "#{JSON.pretty_generate(payload)}\n",
    )
  end
end
