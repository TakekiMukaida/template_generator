# frozen_string_literal: true

require "digest"
require "json"
require "open3"
require "pathname"

# Validates the single provenance record that binds an immutable source bundle,
# residential-flyer build/runtime inputs, and the exact VM smoke fixture.
module VmProvenanceReport
  SHA256_PATTERN = /\A[0-9a-f]{64}\z/
  COMMIT_PATTERN = /\A[0-9a-f]{40}\z/

  module_function

  def validate_structure(report)
    failures = []
    unless report.is_a?(Hash)
      return {
        "status" => "fail",
        "failures" => ["invalid_report"],
        "verificationPerformed" => false,
      }
    end
    failures << "invalid_report_schema_version" unless report["schemaVersion"] == 1
    validate_source(report["source"], failures)
    validate_residential_flyer(report["residentialFlyer"], failures)
    validate_smoke(report["smoke"], failures)
    validate_source_smoke_identity(report["source"], report["smoke"], failures)
    {
      "status" => failures.empty? ? "pass" : "fail",
      "failures" => failures,
      "verificationPerformed" => false,
    }
  end

  def verify(
    report,
    generator_repository_root:,
    residential_repository_root:,
    source_bundle_dir:
  )
    structure = validate_structure(report)
    failures = structure.fetch("failures").dup
    return verification_result(failures) unless report.is_a?(Hash)

    source = report["source"]
    residential = report["residentialFlyer"]
    smoke = report["smoke"]
    verify_commit(
      source.is_a?(Hash) ? source["sourceCommit"] : nil,
      generator_repository_root,
      "source_commit",
      failures,
    )
    verify_commit(
      source.is_a?(Hash) ? source["intakeCommit"] : nil,
      generator_repository_root,
      "source_intake_commit",
      failures,
    )
    verify_commit(
      residential.is_a?(Hash) ? residential["commit"] : nil,
      residential_repository_root,
      "residential_flyer_commit",
      failures,
    )
    verify_commit(
      residential.is_a?(Hash) ? residential["rollbackCommit"] : nil,
      residential_repository_root,
      "residential_flyer_rollback_commit",
      failures,
    )
    verify_source_manifest(
      source,
      source_bundle_dir,
      generator_repository_root,
      failures,
    )
    if residential.is_a?(Hash)
      verify_artifact(
        residential["builderArtifact"],
        residential_repository_root,
        "builder_artifact",
        failures,
      )
      verify_artifact(
        residential["runtimeDeployArtifact"],
        residential_repository_root,
        "runtime_deploy_artifact",
        failures,
      )
    end
    if smoke.is_a?(Hash)
      verify_artifact(
        smoke["canonicalFixture"],
        residential_repository_root,
        "canonical_fixture",
        failures,
      )
    end
    verification_result(failures)
  end

  def validate_source(source, failures)
    unless source.is_a?(Hash)
      failures << "invalid_source_provenance"
      return
    end
    failures << "invalid_source_manifest_schema_version" unless source["manifestSchemaVersion"].is_a?(Integer)
    failures << "invalid_source_template_id" unless present?(source["templateId"])
    failures << "invalid_source_version" unless present?(source["version"])
    failures << "invalid_source_commit" unless commit?(source["sourceCommit"])
    failures << "invalid_source_intake_commit" unless commit?(source["intakeCommit"])
    assets = source["assets"]
    unless assets.is_a?(Array) && !assets.empty?
      failures << "invalid_source_assets"
      return
    end
    assets.each_with_index do |asset, index|
      unless asset.is_a?(Hash) && present?(asset["path"]) && present?(asset["role"]) && sha256?(asset["sha256"])
        failures << "invalid_source_asset:#{index}"
      end
    end
  end
  private_class_method :validate_source

  def validate_residential_flyer(provenance, failures)
    unless provenance.is_a?(Hash)
      failures << "invalid_residential_flyer_provenance"
      return
    end
    failures << "invalid_residential_flyer_commit" unless commit?(provenance["commit"])
    failures << "invalid_residential_flyer_rollback_commit" unless commit?(provenance["rollbackCommit"])
    validate_artifact(
      provenance["builderArtifact"],
      "builder_artifact",
      failures,
    )
    validate_artifact(
      provenance["runtimeDeployArtifact"],
      "runtime_deploy_artifact",
      failures,
    )
  end
  private_class_method :validate_residential_flyer

  def validate_artifact(artifact, label, failures)
    unless artifact.is_a?(Hash)
      failures << "invalid_#{label}"
      return
    end
    failures << "invalid_#{label}_path" unless present?(artifact["path"])
    failures << "invalid_#{label}_sha256" unless sha256?(artifact["sha256"])
  end
  private_class_method :validate_artifact

  def validate_smoke(smoke, failures)
    unless smoke.is_a?(Hash)
      failures << "invalid_smoke_provenance"
      return
    end
    failures << "invalid_smoke_template_id" unless present?(smoke["templateId"])
    failures << "invalid_smoke_version" unless present?(smoke["version"])
    fixture = smoke["canonicalFixture"]
    unless fixture.is_a?(Hash) && present?(fixture["path"]) && sha256?(fixture["sha256"])
      failures << "invalid_canonical_fixture"
    end
  end
  private_class_method :validate_smoke

  def validate_source_smoke_identity(source, smoke, failures)
    return unless source.is_a?(Hash) && smoke.is_a?(Hash)

    if present?(source["templateId"]) && present?(smoke["templateId"])
      failures << "smoke_template_id_mismatch" unless source["templateId"] == smoke["templateId"]
    end
    if present?(source["version"]) && present?(smoke["version"])
      failures << "smoke_version_mismatch" unless source["version"] == smoke["version"]
    end
  end
  private_class_method :validate_source_smoke_identity

  def verify_commit(commit, repository_root, label, failures)
    unless commit?(commit) && git_commit_exists?(repository_root, commit)
      failures << "#{label}_not_found"
    end
  end
  private_class_method :verify_commit

  def git_commit_exists?(repository_root, commit)
    return false unless repository_root.is_a?(String) && Dir.exist?(repository_root)

    _stdout, _stderr, status = Open3.capture3(
      "git",
      "cat-file",
      "-e",
      "#{commit}^{commit}",
      chdir: repository_root,
    )
    status.success?
  rescue Errno::ENOENT
    false
  end
  private_class_method :git_commit_exists?

  def verify_source_manifest(source, source_bundle_dir, generator_repository_root, failures)
    manifest_path = File.join(source_bundle_dir.to_s, "manifest.json")
    unless File.file?(manifest_path)
      failures << "source_manifest_not_found"
      return
    end
    manifest = JSON.parse(File.read(manifest_path))
    unless source.is_a?(Hash)
      failures << "source_manifest_report_mismatch"
      return
    end
    expected_identity = {
      "manifestSchemaVersion" => manifest["schemaVersion"],
      "templateId" => manifest["templateId"],
      "version" => manifest["version"],
      "sourceCommit" => manifest["sourceCommit"],
      "assets" => manifest["assets"],
    }
    actual_identity = expected_identity.keys.to_h { |key| [key, source[key]] }
    failures << "source_manifest_report_mismatch" unless actual_identity == expected_identity
    relative_bundle_path = Pathname.new(File.expand_path(source_bundle_dir)).relative_path_from(
      Pathname.new(File.expand_path(generator_repository_root)),
    ).to_s
    committed_manifest = git_show_file(
      generator_repository_root,
      source["intakeCommit"],
      File.join(relative_bundle_path, "manifest.json"),
    )
    if committed_manifest.nil?
      failures << "source_manifest_missing_from_intake_commit"
    elsif committed_manifest != File.binread(manifest_path)
      failures << "source_manifest_differs_from_intake_commit"
    end
    assets = manifest["assets"]
    return failures << "source_manifest_assets_invalid" unless assets.is_a?(Array)

    assets.each do |asset|
      next unless asset.is_a?(Hash) && present?(asset["path"])

      path = File.join(source_bundle_dir, asset["path"])
      unless File.file?(path)
        failures << "source_asset_not_found:#{asset['path']}"
        next
      end
      actual_sha256 = Digest::SHA256.file(path).hexdigest
      failures << "source_asset_sha256_mismatch:#{asset['path']}" unless actual_sha256 == asset["sha256"]
      committed_asset = git_show_file(
        generator_repository_root,
        source["sourceCommit"],
        File.join(relative_bundle_path, asset["path"]),
      )
      committed_sha256 = lfs_oid(committed_asset) || Digest::SHA256.hexdigest(committed_asset.to_s)
      if committed_asset.nil?
        failures << "source_asset_missing_from_source_commit:#{asset['path']}"
      elsif committed_sha256 != asset["sha256"]
        failures << "source_asset_differs_from_source_commit:#{asset['path']}"
      end
    end
  rescue JSON::ParserError
    failures << "source_manifest_invalid_json"
  rescue ArgumentError
    failures << "source_bundle_outside_generator_repository"
  end
  private_class_method :verify_source_manifest

  def git_show_file(repository_root, commit, relative_path)
    return nil unless commit?(commit) && Dir.exist?(repository_root)

    stdout, _stderr, status = Open3.capture3(
      "git",
      "show",
      "#{commit}:#{relative_path}",
      chdir: repository_root,
      binmode: true,
    )
    status.success? ? stdout : nil
  rescue Errno::ENOENT
    nil
  end
  private_class_method :git_show_file

  def lfs_oid(contents)
    return nil unless contents.is_a?(String)

    match = contents.match(/\Aversion https:\/\/git-lfs\.github\.com\/spec\/v1\noid sha256:([0-9a-f]{64})\n/)
    match && match[1]
  end
  private_class_method :lfs_oid

  def verify_artifact(artifact, repository_root, label, failures)
    unless artifact.is_a?(Hash) && present?(artifact["path"])
      failures << "#{label}_not_found"
      return
    end
    path = artifact["path"]
    absolute_path = if File.absolute_path(path) == path
                      path
                    else
                      File.expand_path(path, repository_root)
                    end
    unless File.file?(absolute_path)
      failures << "#{label}_not_found"
      return
    end
    actual_sha256 = Digest::SHA256.file(absolute_path).hexdigest
    failures << "#{label}_sha256_mismatch" unless actual_sha256 == artifact["sha256"]
  end
  private_class_method :verify_artifact

  def verification_result(failures)
    unique_failures = failures.uniq
    {
      "status" => unique_failures.empty? ? "pass" : "fail",
      "failures" => unique_failures,
      "verificationPerformed" => true,
    }
  end
  private_class_method :verification_result

  def present?(value)
    value.is_a?(String) && !value.empty?
  end
  private_class_method :present?

  def sha256?(value)
    value.is_a?(String) && SHA256_PATTERN.match?(value)
  end
  private_class_method :sha256?

  def commit?(value)
    value.is_a?(String) && COMMIT_PATTERN.match?(value)
  end
  private_class_method :commit?
end
