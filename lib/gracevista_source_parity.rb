# frozen_string_literal: true

require "digest"
require "fileutils"
require "json"
require "pathname"

module GracevistaSourceParity
  STRICT_NAMED_RUNTIME_PROFILE = "strict-named-contract-v1"
  NAMED_CONTRACT_EXPORTER_PROFILE = "named-contract-v2"
  SUPPORTED_DERIVED_OPERATIONS = %w[
    join_nonempty
    join_parallel_lines
  ].freeze
  DISPLAY_NORMALIZATION_REQUIRED_KEYS = %w[
    rule
    source
    inputPattern
    replacement
    normalizedPattern
  ].freeze
  EXTENSION_SPECS = {
    "bus_access_v1" => {
      "status" => "enabled",
      "inputPolicy" => "all_or_none",
      "logicalFields" => %w[
        bus_ride_time_display
        bus_stop_quoted
        bus_stop_walking_time
      ],
    },
    "secondary_walk_access_v1" => {
      "status" => "enabled",
      "inputPolicy" => "exact_sort_order_optional",
      "logicalFields" => %w[
        secondary_route_display
        secondary_station_name
        secondary_walking_time
      ],
      "integerKeys" => %w[sourceSortOrder],
    },
    "access_summary_v1" => {
      "status" => "enabled",
      "inputPolicy" => "exact_sort_order_optional",
      "logicalFields" => %w[access_summary_bubble],
      "integerKeys" => %w[sourceSortOrder],
    },
    "life_information_single_frame_v1" => {
      "status" => "enabled",
      "inputPolicy" => "bounded_rows",
      "logicalFields" => %w[life_information_full],
      "integerKeys" => %w[maxRowCount],
      "enumKeys" => {"rowFormat" => %w[inline stacked]},
    },
    "point_projection_v1" => {
      "status" => "enabled",
      "inputPolicy" => "ordered_contiguous",
      "integerKeys" => %w[maxPointCount],
    },
    "detail_v2" => {
      "status" => "enabled",
      "inputPolicy" => "existing_fields",
    },
  }.freeze

  module_function

  def source_version(number:, explicit_version:, known_versions:)
    template_number = Integer(number)
    raise ArgumentError, "template number must be positive" unless template_number.positive?

    unless explicit_version.to_s.empty?
      version = explicit_version.to_s
      unless version.match?(/\A\d{4}\.\d{2}\.\d{2}\.\d+\z/)
        raise ArgumentError, "invalid explicit source version: #{version}"
      end
      return version
    end

    known_versions.fetch(template_number) do
      raise KeyError, "source version is unknown for gracevista-#{template_number}"
    end
  end

  def runtime_profile(policy:, manifest:, canonical:)
    explicit = policy["runtimeProfile"] ||
      manifest.dig("capabilities", "runtimeProfile")
    return explicit unless explicit.to_s.empty?

    resolution = canonical.fetch("resolutionRules", {})
    source_resolution = resolution["sourceTextFrameResolution"] ||
      manifest.dig("contract", "sourceTextFrameResolution")
    spatial_fallback = if resolution.key?("spatialFallback")
      resolution.fetch("spatialFallback")
    else
      manifest.dig("contract", "spatialFallback")
    end
    if source_resolution == "exact_name_and_layer_only" &&
        spatial_fallback == false
      return STRICT_NAMED_RUNTIME_PROFILE
    end

    raise ArgumentError, "runtime profile is missing and cannot be inferred safely"
  end

  def source_display_map(exported_text_bounds)
    entries = exported_text_bounds.fetch("textBounds")
    names = entries.map { |entry| entry.fetch("name") }
    duplicate = names.tally.find { |_name, count| count > 1 }&.first
    raise ArgumentError, "duplicate text target: #{duplicate}" if duplicate

    entries.to_h do |entry|
      [
        entry.fetch("name"),
        entry.fetch("sourceTextFrame").fetch("contents").to_s,
      ]
    end
  end

  def same_content_display_map(exported_text_bounds, layout_policy:)
    display_map = source_display_map(exported_text_bounds)
    policies = layout_policy.fetch("items", {})
    display_map.transform_values.with_index do |value, index|
      name = display_map.keys.fetch(index)
      item_policy = policies.fetch(name, {})
      next value unless item_policy["preserveSourceLeaderFillers"] == true

      value.gsub("\r\n", "\n").gsub("\r", "\n").lines(chomp: true)
        .map { |line| line.sub(/\A・+/, "") }
        .join("\n")
    end
  end

  def same_content_layout_policy(policy)
    adjusted = JSON.parse(JSON.generate(policy))
    adjusted.fetch("items", {}).each_value do |item|
      item.delete("displayValueNormalization") if item.is_a?(Hash)
    end
    adjusted.fetch("textBounds", []).each do |entry|
      entry.fetch("layoutPolicy", {}).delete("displayValueNormalization")
    end
    adjusted
  end

  def vm_intake_contract_issues(canonical:, layout_policy:, manifest:)
    issues = []
    unless manifest.dig("capabilities", "runtimeProfile") == STRICT_NAMED_RUNTIME_PROFILE
      issues << "manifest capabilities.runtimeProfile must be #{STRICT_NAMED_RUNTIME_PROFILE}"
    end
    unless manifest["exporterProfile"] == NAMED_CONTRACT_EXPORTER_PROFILE
      issues << "manifest exporterProfile must be #{NAMED_CONTRACT_EXPORTER_PROFILE}"
    end

    derived_bindings = canonical.fetch("derivedBindings", {})
    unless derived_bindings.is_a?(Hash)
      issues << "canonical derivedBindings must be an object"
      derived_bindings = {}
    end
    derived_bindings.each do |name, binding|
      operation = binding.is_a?(Hash) ? binding["operation"] : nil
      unless SUPPORTED_DERIVED_OPERATIONS.include?(operation)
        issues << "unsupported derived operation for #{name}: #{operation.inspect}"
      end
    end

    items = layout_policy.fetch("items", {})
    unless items.is_a?(Hash)
      issues << "layout policy items must be an object"
      items = {}
    end
    items.each do |name, item|
      next unless item.is_a?(Hash) && item.key?("displayValueNormalization")

      normalization = item["displayValueNormalization"]
      missing_keys = if normalization.is_a?(Hash)
        DISPLAY_NORMALIZATION_REQUIRED_KEYS.reject do |key|
          normalization[key].is_a?(String) && !normalization[key].empty?
        end
      else
        DISPLAY_NORMALIZATION_REQUIRED_KEYS
      end
      unless missing_keys.empty?
        issues << "incomplete displayValueNormalization for #{name}: #{missing_keys.join(', ')}"
      end
    end

    extensions = canonical.fetch("templateExtensions", {})
    unless extensions.is_a?(Hash)
      issues << "canonical templateExtensions must be an object"
      extensions = {}
    end
    extension_targets = []
    extensions.each do |extension_name, extension|
      spec = EXTENSION_SPECS[extension_name]
      unless spec
        issues << "unsupported template extension: #{extension_name}"
        next
      end
      unless extension.is_a?(Hash)
        issues << "template extension #{extension_name} must be an object"
        next
      end
      %w[status inputPolicy].each do |key|
        next if extension[key] == spec[key]

        issues << "template extension #{extension_name} #{key} must be #{spec[key].inspect}"
      end
      if spec["logicalFields"] && extension["logicalFields"] != spec["logicalFields"]
        issues << "template extension #{extension_name} logicalFields are invalid"
      end
      Array(spec["integerKeys"]).each do |key|
        value = extension[key]
        unless value.is_a?(Integer) && value >= 0
          issues << "template extension #{extension_name} #{key} must be a non-negative integer"
        end
      end
      Hash(spec["enumKeys"]).each do |key, allowed|
        unless allowed.include?(extension[key])
          issues << "template extension #{extension_name} #{key} is invalid"
        end
      end

      logical_fields = extension["logicalFields"]
      unless logical_fields.is_a?(Array) && !logical_fields.empty? &&
          logical_fields.all? { |field| field.is_a?(String) && !field.empty? }
        issues << "template extension #{extension_name} logicalFields must be a non-empty array"
        next
      end
      bindings = extension["bindings"]
      unless bindings.is_a?(Hash) && bindings.keys == logical_fields
        issues << "template extension #{extension_name} bindings must match logicalFields in order"
        next
      end
      logical_fields.each do |field|
        binding = bindings[field]
        unless binding.is_a?(Hash) &&
            binding["kind"] == "text_frame" &&
            binding["textFrame"] == field &&
            binding["bounds"] == field
          issues << "template extension #{extension_name} binding is invalid: #{field}"
        end
      end
      extension_targets.concat(logical_fields)
    end

    physical_targets = canonical.dig("physicalRenderTargets", "textFrames")
    unless physical_targets.is_a?(Array) &&
        physical_targets.all? { |name| name.is_a?(String) && !name.empty? }
      issues << "physicalRenderTargets.textFrames must be an array"
      physical_targets = []
    end
    duplicate_physical = physical_targets.tally.select { |_name, count| count > 1 }.keys
    issues << "duplicate physical text targets: #{duplicate_physical.join(', ')}" unless
      duplicate_physical.empty?

    fixed_decorations = canonical.dig("physicalRenderTargets", "fixedDecorations")
    fixed_decorations = [] unless fixed_decorations.is_a?(Array)
    dynamic_fixed_overlap = physical_targets & fixed_decorations
    unless dynamic_fixed_overlap.empty?
      issues << "physical text targets overlap fixed decorations: #{dynamic_fixed_overlap.join(', ')}"
    end

    direct_targets = canonical.fetch("canonicalBindings", {}).values.filter_map do |binding|
      next unless binding.is_a?(Hash) && binding["kind"] == "text_frame"

      binding["textFrame"]
    end
    derived_targets = derived_bindings.values.filter_map do |binding|
      binding["target"] if binding.is_a?(Hash)
    end
    owners = (direct_targets + derived_targets + extension_targets).tally
    physical_targets.each do |target|
      owner_count = owners.fetch(target, 0)
      issues << "physical text target has no runtime owner: #{target}" if owner_count.zero?
      issues << "physical text target has multiple runtime owners: #{target}" if owner_count > 1
    end
    unknown_owners = owners.keys - physical_targets
    issues << "runtime owners are not physical text targets: #{unknown_owners.join(', ')}" unless
      unknown_owners.empty?

    missing_policy = physical_targets - items.keys
    unknown_policy = items.keys - physical_targets
    issues << "layout policy is missing targets: #{missing_policy.join(', ')}" unless
      missing_policy.empty?
    issues << "layout policy has non-physical targets: #{unknown_policy.join(', ')}" unless
      unknown_policy.empty?

    manifest_physical_count = manifest.dig("capabilities", "physicalTextFrames")
    if manifest_physical_count && manifest_physical_count != physical_targets.length
      issues << "manifest physicalTextFrames does not match the canonical contract"
    end
    declared_extensions = manifest.dig("capabilities", "templateExtensions")
    if declared_extensions && declared_extensions != extensions.keys
      issues << "manifest templateExtensions do not match the canonical contract"
    end

    issues
  end

  def accumulate_exact_source_entries(accumulator, exported_text_bounds)
    accumulated = accumulator.dup
    entries = exported_text_bounds.fetch("textBounds")
    names = entries.map { |entry| entry.fetch("name") }
    entries.each do |entry|
      name = entry.fetch("name")
      next unless entry.dig("sourceTextFrame", "name") == name

      accumulated[name] = entry
    end
    [accumulated, names.uniq - accumulated.keys]
  end

  def apply_exact_source_entries(exported_text_bounds, accumulated)
    merged = JSON.parse(JSON.generate(exported_text_bounds))
    merged["textBounds"] = merged.fetch("textBounds").map do |entry|
      accumulated.fetch(entry.fetch("name"))
    end
    merged
  end

  def equipment_payload(contract)
    components = {}
    groups = {}
    contract.fetch("groups").each do |group_id, group|
      label_component_id = group.fetch("labelComponentId")
      groups[group_id] = group.merge("labelId" => label_component_id)
      components[label_component_id] = {
        "kind" => "label",
        "group" => group_id,
        "order" => 0,
      }
      group.fetch("orderedItemComponentIds").each_with_index do |component_id, index|
        components[component_id] = {
          "kind" => "item",
          "group" => group_id,
          "order" => (index + 1) * 10,
        }
      end
    end

    {
      "selection" => contract.dig("commonApi", "supportedItemIds")
        .to_h { |component_id| [component_id, false] },
      "meta" => {
        "version" => 3,
        "sourceMode" => contract.fetch("sourceMode"),
        "layoutProfile" => contract,
        "groups" => groups,
        "components" => components,
      },
    }
  end

  def build_successor_bundle(
    source_directory:,
    destination_directory:,
    version:,
    repairs:
  )
    source = Pathname(source_directory)
    destination = Pathname(destination_directory)
    raise ArgumentError, "source bundle is missing: #{source}" unless source.directory?
    raise ArgumentError, "refusing to overwrite successor: #{destination}" if destination.exist?

    manifest_path = source.join("manifest.json")
    manifest = JSON.parse(manifest_path.read)
    declared_files = manifest.fetch("files").keys
    declared_sidecars = manifest.fetch("sidecarFiles").keys
    declared = (declared_files + declared_sidecars).uniq
    missing = declared.reject { |relative_path| source.join(relative_path).file? }
    raise ArgumentError, "declared bundle files are missing: #{missing}" unless missing.empty?

    FileUtils.mkdir_p(destination)
    declared.each do |relative_path|
      source_path = source.join(relative_path)
      destination_path = destination.join(relative_path)
      FileUtils.mkdir_p(destination_path.dirname)
      FileUtils.cp(source_path, destination_path, preserve: true)
    end

    declared.grep(/\.json\z/).each do |relative_path|
      path = destination.join(relative_path)
      payload = JSON.parse(path.read)
      next unless payload.key?("version")

      payload["version"] = version
      path.write("#{JSON.pretty_generate(payload)}\n")
    end

    provenance_path = destination.join("provenance.json")
    if provenance_path.file?
      provenance = JSON.parse(provenance_path.read)
      provenance["version"] = version
      conversion = provenance["conversion"] ||= {}
      conversion["resultBaseAiSha256"] = Digest::SHA256.file(
        destination.join("base_templete.ai"),
      ).hexdigest
      conversion["repairs"] = (
        Array(conversion["repairs"]) + Array(repairs)
      ).uniq
      provenance["notes"] = (
        Array(provenance["notes"]) + [
          "Local same-content source-parity validation reached 300dpi AE=0; " \
            "VM intake and human visual approval remain pending.",
        ]
      ).uniq
      provenance_path.write("#{JSON.pretty_generate(provenance)}\n")
    end

    release_notes_path = destination.join("release-notes.md")
    if release_notes_path.file?
      template_id = manifest.fetch("templateId")
      previous_version = manifest.fetch("version")
      release_notes = <<~MARKDOWN
        # #{template_id} #{version}

        状態: LOCAL SOURCE PARITY PASS / VM PENDING / RELEASE BLOCKED

        #{Array(repairs).map { |repair| "- #{repair}" }.join("\n")}
        - 300dpiの同一内容差込で白色差分 AE=0 をローカル確認するための候補です。
        - 元候補バージョン: `#{previous_version}`
        - VM E2E、フォント証跡、ユーザー目視承認が未完了のため公開不可です。
      MARKDOWN
      release_notes_path.write(release_notes)
    end

    manifest["version"] = version
    manifest["releaseEligibility"] = false
    manifest["releaseReady"] = false
    manifest["releaseApproved"] = false
    manifest["userVisualReviewApproved"] = false
    manifest["activationPerformed"] = false
    manifest["vmValidationStatus"] = "pending"
    manifest["releaseState"] = "LOCAL_SOURCE_PARITY_PASS_VM_PENDING"
    {
      "files" => declared_files,
      "sidecarFiles" => declared_sidecars,
    }.each do |section, relative_paths|
      manifest.fetch(section).replace(
        relative_paths.to_h do |relative_path|
          [
            relative_path,
            Digest::SHA256.file(destination.join(relative_path)).hexdigest,
          ]
        end,
      )
    end
    destination.join("manifest.json").write("#{JSON.pretty_generate(manifest)}\n")
    destination
  end

  def scan_log(text)
    lines = text.to_s.gsub("\r", "\n").lines
    {
      "warnings" => lines.count { |line| line.match?(/\[(?:WARN|WARNING)\]/i) },
      "errors" => lines.count { |line| line.match?(/\[ERROR\]/i) },
      "fallbacks" => lines.count do |line|
        line.match?(/\[FALLBACK\]/i) ||
          line.match?(/(?:using|applied|selected).{0,30}fallback/i)
      end,
      "missing" => lines.count do |line|
        line.match?(/(?:required.{0,30}missing|not found)/i)
      end,
      "duplicates" => lines.count do |line|
        line.match?(/duplicate/i) &&
          !line.match?(
            /(?:via source frame duplicate|duplicated source appearance|duplicated (?:single|grouped) source item)/i,
          )
      end,
      "cleanupFailures" => lines.count do |line|
        line.match?(/cleanup.{0,30}(?:fail|error|remain)/i)
      end,
      "overflows" => lines.count do |line|
        line.match?(/overflow/i) &&
          line.match?(/(?:result=fail|\[(?:WARN|WARNING|ERROR)\])/i)
      end,
    }
  end

  def evaluate(
    absolute_error_pixels:,
    dimensions_equal:,
    warnings:,
    errors:,
    fallbacks:,
    missing:,
    duplicates:,
    cleanup_failures:,
    overflows:,
    source_sha_before:,
    source_sha_after:,
    open_documents_before:,
    open_documents_after:
  )
    failures = []
    failures << "absolute_error_pixels" unless Integer(absolute_error_pixels).zero?
    failures << "dimensions" unless dimensions_equal
    failures << "warnings" unless Integer(warnings).zero?
    failures << "errors" unless Integer(errors).zero?
    failures << "fallbacks" unless Integer(fallbacks).zero?
    failures << "missing" unless Integer(missing).zero?
    failures << "duplicates" unless Integer(duplicates).zero?
    failures << "cleanup_failures" unless Integer(cleanup_failures).zero?
    failures << "overflows" unless Integer(overflows).zero?
    failures << "source_sha" unless source_sha_before == source_sha_after
    failures << "open_documents_before" unless Integer(open_documents_before).zero?
    failures << "open_documents_after" unless Integer(open_documents_after).zero?

    {
      "status" => failures.empty? ? "pass" : "fail",
      "failures" => failures,
      "absoluteErrorPixels" => Integer(absolute_error_pixels),
      "dimensionsEqual" => dimensions_equal,
      "warnings" => Integer(warnings),
      "errors" => Integer(errors),
      "fallbacks" => Integer(fallbacks),
      "missing" => Integer(missing),
      "duplicates" => Integer(duplicates),
      "cleanupFailures" => Integer(cleanup_failures),
      "overflows" => Integer(overflows),
      "sourceSha256Before" => source_sha_before,
      "sourceSha256After" => source_sha_after,
      "openDocumentsBefore" => Integer(open_documents_before),
      "openDocumentsAfter" => Integer(open_documents_after),
    }
  end
end
