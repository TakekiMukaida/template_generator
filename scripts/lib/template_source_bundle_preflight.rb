# frozen_string_literal: true

require "digest"
require "json"
require "open3"
require "pathname"

# Versioned template source bundles are immutable inputs. This validator treats
# manifest.json as metadata and requires every other file to be represented by
# exactly one entry in manifest.assets.
module TemplateSourceBundlePreflight
  KNOWN_ASSET_ROLES = %w[
    illustratorSource
    textLayoutPolicy
    imageReplacementPolicy
    thumbnail
    equipmentProfile
  ].freeze
  REQUIRED_ASSET_ROLES = %w[
    illustratorSource
    textLayoutPolicy
    imageReplacementPolicy
    thumbnail
  ].freeze
  MANIFEST_FILENAME = "manifest.json"
  SHA256_PATTERN = /\A[0-9a-f]{64}\z/
  COMMIT_PATTERN = /\A[0-9a-f]{40}\z/
  DISPLAY_RULE_FIELDS = {
    "joinDisplayText" => %w[
      type target sources separator clearConsumedSources omitEmptySources
    ],
    "derivedText" => %w[type target sourcePath transforms],
    "moveJapanesePeriodSuffix" => %w[type source target],
  }.freeze
  DERIVED_TEXT_TRANSFORMS = %w[japaneseAddressOverview].freeze

  module_function

  def validate(
    bundle_dir:,
    expected_template_id:,
    expected_version:,
    repository_root:,
    deployment_state:,
    verify_source_commit: true
  )
    failures = []
    evidence = {
      "bundleDir" => File.expand_path(bundle_dir),
      "assetPaths" => [],
      "equipmentIconsEnabled" => nil,
      "templateDisplayRulesSource" => nil,
    }
    manifest_path = File.join(bundle_dir, MANIFEST_FILENAME)
    manifest = read_json(manifest_path, failures, "invalid_manifest")
    return result(failures:, evidence:) unless manifest

    validate_manifest_identity(
      manifest,
      expected_template_id:,
      expected_version:,
      failures:,
    )
    validate_single_asset_registry(manifest, failures)
    asset_entries = validate_assets(
      manifest["assets"],
      bundle_dir:,
      repository_root:,
      source_commit: manifest["sourceCommit"],
      verify_source_commit:,
      failures:,
    )
    evidence["assetPaths"] = asset_entries.filter_map { |asset| asset["path"] }.sort
    validate_bundle_closure(bundle_dir, asset_entries, failures)
    validate_required_roles(asset_entries, failures)
    validate_template_display_rules(bundle_dir, asset_entries, failures, evidence)
    validate_equipment(
      manifest,
      asset_entries:,
      deployment_state:,
      failures:,
      evidence:,
    )

    result(failures: failures.uniq, evidence:)
  end

  def validate_manifest_identity(manifest, expected_template_id:, expected_version:, failures:)
    failures << "invalid_schema_version" unless manifest["schemaVersion"] == 2
    failures << "template_id_mismatch" unless manifest["templateId"] == expected_template_id
    failures << "version_mismatch" unless manifest["version"] == expected_version
    source_commit = manifest["sourceCommit"]
    failures << "invalid_source_commit" unless source_commit.is_a?(String) && COMMIT_PATTERN.match?(source_commit)
  end
  private_class_method :validate_manifest_identity

  def validate_single_asset_registry(manifest, failures)
    %w[files sidecarFiles sourceFiles].each do |legacy_key|
      failures << "duplicate_asset_registry:#{legacy_key}" if manifest.key?(legacy_key)
    end
    failures << "template_display_rules_must_not_be_defined_in_manifest" if manifest.key?("templateDisplayRules")
    failures << "invalid_assets" unless manifest["assets"].is_a?(Array)
  end
  private_class_method :validate_single_asset_registry

  def validate_assets(
    assets,
    bundle_dir:,
    repository_root:,
    source_commit:,
    verify_source_commit:,
    failures:
  )
    return [] unless assets.is_a?(Array)

    normalized = assets.filter_map.with_index do |asset, index|
      unless asset.is_a?(Hash)
        failures << "invalid_asset_entry:#{index}"
        next
      end
      path = asset["path"]
      role = asset["role"]
      sha256 = asset["sha256"]
      unless safe_relative_path?(path)
        failures << "invalid_asset_path:#{path}"
        next
      end
      failures << "unknown_asset_role:#{role}" unless KNOWN_ASSET_ROLES.include?(role)
      failures << "invalid_asset_sha256:#{path}" unless sha256.is_a?(String) && SHA256_PATTERN.match?(sha256)

      absolute_path = File.join(bundle_dir, path)
      if !File.file?(absolute_path)
        failures << "missing_asset:#{path}"
      elsif File.symlink?(absolute_path)
        failures << "symlink_asset_not_allowed:#{path}"
      elsif sha256.is_a?(String) && SHA256_PATTERN.match?(sha256)
        actual_sha256 = Digest::SHA256.file(absolute_path).hexdigest
        failures << "sha256_mismatch:#{path}" unless actual_sha256 == sha256
      end

      if verify_source_commit && source_commit.is_a?(String) && COMMIT_PATTERN.match?(source_commit)
        validate_committed_asset(
          repository_root:,
          source_commit:,
          absolute_path:,
          expected_sha256: sha256,
          failures:,
        )
      end
      { "path" => path, "role" => role, "sha256" => sha256 }
    end

    duplicate_values(normalized.filter_map { |asset| asset["path"] }).each do |path|
      failures << "duplicate_asset_path:#{path}"
    end
    normalized
  end
  private_class_method :validate_assets

  def validate_bundle_closure(bundle_dir, asset_entries, failures)
    manifested_paths = asset_entries.filter_map { |asset| asset["path"] }.sort
    actual_paths = Dir.glob(
      File.join(bundle_dir, "**", "*"),
      File::FNM_DOTMATCH,
    ).filter_map do |path|
      next unless File.file?(path) || File.symlink?(path)

      relative = path.delete_prefix("#{File.expand_path(bundle_dir)}/")
      relative unless relative == MANIFEST_FILENAME
    end.sort

    (actual_paths - manifested_paths).each { |path| failures << "unlisted_asset:#{path}" }
    (manifested_paths - actual_paths).each { |path| failures << "missing_asset:#{path}" }
  end
  private_class_method :validate_bundle_closure

  def validate_required_roles(asset_entries, failures)
    roles = asset_entries.filter_map { |asset| asset["role"] }
    REQUIRED_ASSET_ROLES.each do |role|
      count = roles.count(role)
      failures << "missing_required_asset_role:#{role}" if count.zero?
      failures << "duplicate_asset_role:#{role}" if count > 1
    end
  end
  private_class_method :validate_required_roles

  def validate_template_display_rules(bundle_dir, asset_entries, failures, evidence)
    policy_assets = asset_entries.select { |asset| asset["role"] == "textLayoutPolicy" }
    return unless policy_assets.length == 1

    policy_path = policy_assets.first["path"]
    policy = read_json(
      File.join(bundle_dir, policy_path),
      failures,
      "invalid_text_layout_policy",
    )
    return unless policy

    item_names = validate_policy_item_registry(
      policy["items"],
      failures:,
      registry: "items",
      required: true,
    )
    derived_item_names = validate_policy_item_registry(
      policy["derivedItems"],
      failures:,
      registry: "derivedItems",
      required: false,
    )
    (item_names & derived_item_names).each do |name|
      failures << "duplicate_text_layout_policy_item:#{name}"
    end
    reference_names = (item_names + derived_item_names).uniq
    return if item_names.empty?

    rules = policy["templateDisplayRules"]
    unless rules.is_a?(Array) && !rules.empty?
      failures << "missing_template_display_rules"
      return
    end
    validate_display_rules(rules, reference_names, failures)
    evidence["templateDisplayRulesSource"] = policy_path
  end
  private_class_method :validate_template_display_rules

  def validate_policy_item_registry(value, failures:, registry:, required:)
    if value.nil? && !required
      return []
    end
    unless value.is_a?(Hash) && (!required || !value.empty?)
      failure_name = registry == "items" ? "items" : "derived_items"
      failures << "invalid_text_layout_policy_#{failure_name}"
      return []
    end

    item_label = registry == "items" ? "item" : "derived_item"
    value.each_with_object([]) do |(name, config), names|
      unless name.is_a?(String) && !name.strip.empty?
        failures << "invalid_text_layout_policy_#{item_label}_name"
        next
      end
      unless config.is_a?(Hash)
        failures << "invalid_text_layout_policy_#{item_label}:#{name}"
        next
      end
      names << name
    end
  end
  private_class_method :validate_policy_item_registry

  def validate_display_rules(rules, item_names, failures)
    targets = []
    rules.each_with_index do |rule, index|
      unless rule.is_a?(Hash)
        failures << "invalid_template_display_rule:#{index}"
        next
      end
      type = rule["type"]
      known_fields = DISPLAY_RULE_FIELDS[type]
      failures << "unknown_template_display_rule_type:#{index}:#{type}" unless known_fields
      allowed_fields = known_fields || ["type"]
      (rule.keys - allowed_fields).each do |field|
        failures << "unknown_template_display_rule_field:#{index}:#{field}"
      end
      target = rule["target"]
      if target.is_a?(String) && !target.empty?
        targets << target
        failures << "undeclared_template_display_rule_target:#{index}:#{target}" unless item_names.include?(target)
      else
        failures << "invalid_template_display_rule_target:#{index}"
      end

      case type
      when "joinDisplayText"
        validate_join_display_rule(rule, index, item_names, failures)
      when "derivedText"
        validate_derived_text_rule(rule, index, failures)
      when "moveJapanesePeriodSuffix"
        source = rule["source"]
        failures << "invalid_template_display_rule_source:#{index}" unless source.is_a?(String) && !source.empty?
        if source.is_a?(String) && !item_names.include?(source)
          failures << "undeclared_template_display_rule_source:#{index}:#{source}"
        end
      end
    end
    duplicate_values(targets).each do |target|
      failures << "duplicate_template_display_rule_target:#{target}"
    end
  end
  private_class_method :validate_display_rules

  def validate_join_display_rule(rule, index, item_names, failures)
    sources = rule["sources"]
    unless sources.is_a?(Array) && !sources.empty? && sources.all? { |source| source.is_a?(String) && !source.empty? }
      failures << "invalid_template_display_rule_sources:#{index}"
      sources = []
    end
    sources.each do |source|
      failures << "undeclared_template_display_rule_source:#{index}:#{source}" unless item_names.include?(source)
    end
    failures << "invalid_template_display_rule_separator:#{index}" unless rule["separator"].is_a?(String)
    unless rule["clearConsumedSources"] == true || rule["clearConsumedSources"] == false
      failures << "invalid_template_display_rule_clear_consumed_sources:#{index}"
    end
    if rule.key?("omitEmptySources") && rule["omitEmptySources"] != true && rule["omitEmptySources"] != false
      failures << "invalid_template_display_rule_omit_empty_sources:#{index}"
    end
  end
  private_class_method :validate_join_display_rule

  def validate_derived_text_rule(rule, index, failures)
    source_path = rule["sourcePath"]
    unless source_path.is_a?(String) && source_path.match?(/\A[A-Za-z][A-Za-z0-9_]*(?:\.[A-Za-z][A-Za-z0-9_]*)*\z/)
      failures << "invalid_template_display_rule_source_path:#{index}"
    end
    transforms = rule["transforms"]
    unless transforms.is_a?(Array) && !transforms.empty? && transforms.all? { |transform| DERIVED_TEXT_TRANSFORMS.include?(transform) }
      failures << "invalid_template_display_rule_transforms:#{index}"
    end
  end
  private_class_method :validate_derived_text_rule

  def validate_equipment(
    manifest,
    asset_entries:,
    deployment_state:,
    failures:,
    evidence:
  )
    equipment = manifest.dig("capabilities", "equipmentIcons")
    unless equipment.is_a?(Hash)
      failures << "missing_equipment_capability"
      return
    end
    enabled = equipment["enabled"]
    unless enabled == true || enabled == false
      failures << "equipment_enabled_must_be_boolean"
      return
    end
    evidence["equipmentIconsEnabled"] = enabled
    profile_assets = asset_entries.select { |asset| asset["role"] == "equipmentProfile" }
    rows = deployment_state.is_a?(Hash) ? deployment_state["equipmentPlacementRows"] : nil
    runtime_request = deployment_state.is_a?(Hash) ? deployment_state["runtimeEquipmentRequest"] : nil
    unless rows.is_a?(Array)
      failures << "invalid_equipment_placement_rows"
      rows = []
    end

    if enabled == false
      reason = equipment["disabledReason"]
      failures << "missing_equipment_disabled_reason" unless reason.is_a?(String) && !reason.strip.empty?
      failures << "equipment_profile_present_while_disabled" unless profile_assets.empty?
      failures << "equipment_db_rows_present_while_disabled" unless rows.empty?
      failures << "equipment_runtime_request_present_while_disabled" unless runtime_request == false
      return
    end

    failures << "equipment_enabled_contract_not_supported"
  end
  private_class_method :validate_equipment

  def validate_committed_asset(repository_root:, source_commit:, absolute_path:, expected_sha256:, failures:)
    relative_path = Pathname.new(absolute_path).relative_path_from(
      Pathname.new(File.expand_path(repository_root)),
    ).to_s
    stdout, _stderr, status = Open3.capture3(
      "git",
      "show",
      "#{source_commit}:#{relative_path}",
      chdir: repository_root,
      binmode: true,
    )
    unless status.success?
      failures << "asset_missing_from_source_commit:#{relative_path}"
      return
    end
    committed_sha256 = lfs_oid(stdout) || Digest::SHA256.hexdigest(stdout)
    failures << "asset_differs_from_source_commit:#{relative_path}" unless committed_sha256 == expected_sha256
  rescue ArgumentError
    failures << "asset_outside_repository:#{absolute_path}"
  end
  private_class_method :validate_committed_asset

  def safe_relative_path?(path)
    return false unless path.is_a?(String) && !path.empty?
    return false if path == MANIFEST_FILENAME

    pathname = Pathname.new(path)
    !pathname.absolute? && pathname.cleanpath.to_s == path && !path.start_with?("../")
  end
  private_class_method :safe_relative_path?


  def duplicate_values(values)
    values.tally.select { |_value, count| count > 1 }.keys
  end
  private_class_method :duplicate_values

  def lfs_oid(contents)
    contents.match(/^oid sha256:([0-9a-f]{64})$/)&.[](1)
  end
  private_class_method :lfs_oid

  def read_json(path, failures, failure_code)
    JSON.parse(File.read(path))
  rescue Errno::ENOENT, JSON::ParserError
    failures << failure_code
    nil
  end
  private_class_method :read_json

  def result(failures:, evidence:)
    {
      "status" => failures.empty? ? "pass" : "fail",
      "failures" => failures,
      "evidence" => evidence,
    }
  end
  private_class_method :result
end
