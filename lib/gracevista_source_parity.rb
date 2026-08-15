# frozen_string_literal: true

require "digest"
require "fileutils"
require "json"
require "pathname"

module GracevistaSourceParity
  STRICT_NAMED_RUNTIME_PROFILE = "strict-named-contract-v1"

  module_function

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
