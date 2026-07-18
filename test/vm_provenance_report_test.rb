# frozen_string_literal: true

require "digest"
require "fileutils"
require "json"
require "minitest/autorun"
require "open3"
require "tmpdir"
require_relative "../scripts/lib/vm_provenance_report"

class VmProvenanceReportTest < Minitest::Test
  SHA256 = "a" * 64
  COMMIT = "b" * 40

  def test_accepts_one_report_with_source_build_runtime_and_fixture_provenance
    result = VmProvenanceReport.validate_structure(valid_report)

    assert_equal "pass", result.fetch("status")
    assert_empty result.fetch("failures")
  end

  def test_rejects_missing_or_unpinned_provenance
    report = valid_report
    report.fetch("source").delete("intakeCommit")
    report.dig("residentialFlyer", "builderArtifact")["sha256"] = "latest"
    report.fetch("smoke").delete("canonicalFixture")

    result = VmProvenanceReport.validate_structure(report)

    assert_includes result.fetch("failures"), "invalid_source_intake_commit"
    assert_includes result.fetch("failures"), "invalid_builder_artifact_sha256"
    assert_includes result.fetch("failures"), "invalid_canonical_fixture"
  end

  def test_rejects_known_dot_7_version_suffix_loss
    report = valid_report
    report.fetch("source")["version"] = "2026.07.18.7"
    report.fetch("smoke")["version"] = "2026.07.18"

    result = VmProvenanceReport.validate_structure(report)

    assert_includes result.fetch("failures"), "smoke_version_mismatch"
  end

  def test_structure_pass_does_not_claim_vm_eligibility_for_fake_commits_paths_or_hashes
    report = valid_report

    structure = VmProvenanceReport.validate_structure(report)
    verification = VmProvenanceReport.verify(
      report,
      generator_repository_root: "/missing/generator",
      residential_repository_root: "/missing/residential",
      source_bundle_dir: "/missing/source-bundle",
    )

    assert_equal "pass", structure.fetch("status")
    assert_equal false, structure.fetch("verificationPerformed")
    assert_equal "fail", verification.fetch("status")
    assert_equal true, verification.fetch("verificationPerformed")
    assert_includes verification.fetch("failures"), "source_commit_not_found"
    assert_includes verification.fetch("failures"), "residential_flyer_commit_not_found"
    assert_includes verification.fetch("failures"), "source_manifest_not_found"
    assert_includes verification.fetch("failures"), "builder_artifact_not_found"
    assert_includes verification.fetch("failures"), "runtime_deploy_artifact_not_found"
    assert_includes verification.fetch("failures"), "canonical_fixture_not_found"
  end

  def test_verify_accepts_real_commits_manifest_assets_and_read_back_artifact_hashes
    Dir.mktmpdir do |directory|
      generator_root = File.join(directory, "generator")
      residential_root = File.join(directory, "residential")
      source_bundle_dir = File.join(generator_root, "templates", "normal-02", "2026.07.18.1")
      FileUtils.mkdir_p(source_bundle_dir)
      File.binwrite(File.join(source_bundle_dir, "base_templete.ai"), "source ai")
      initialize_git_repository(generator_root)
      source_commit = commit_all(generator_root, "source")

      manifest = {
        "schemaVersion" => 2,
        "templateId" => "normal-02",
        "version" => "2026.07.18.1",
        "sourceCommit" => source_commit,
        "assets" => [
          {
            "path" => "base_templete.ai",
            "role" => "illustratorSource",
            "sha256" => Digest::SHA256.file(File.join(source_bundle_dir, "base_templete.ai")).hexdigest,
          },
        ],
      }
      File.write(File.join(source_bundle_dir, "manifest.json"), "#{JSON.pretty_generate(manifest)}\n")
      intake_commit = commit_all(generator_root, "manifest")

      FileUtils.mkdir_p(residential_root)
      File.write(File.join(residential_root, "rollback.txt"), "rollback")
      initialize_git_repository(residential_root)
      rollback_commit = commit_all(residential_root, "rollback")
      File.write(File.join(residential_root, "runtime.txt"), "runtime")
      residential_commit = commit_all(residential_root, "runtime")

      builder_path = File.join(residential_root, "dist", "adjusted_text_bounds.json")
      runtime_path = File.join(residential_root, "dist", "worker-bundle.tar.gz")
      fixture_path = File.join(residential_root, "fixtures", "normal-02.json")
      write_file(builder_path, "builder")
      write_file(runtime_path, "runtime artifact")
      write_file(fixture_path, "fixture")

      report = valid_report
      report["source"] = {
        "manifestSchemaVersion" => 2,
        "templateId" => "normal-02",
        "version" => "2026.07.18.1",
        "sourceCommit" => source_commit,
        "intakeCommit" => intake_commit,
        "assets" => manifest.fetch("assets"),
      }
      report["residentialFlyer"] = {
        "commit" => residential_commit,
        "rollbackCommit" => rollback_commit,
        "builderArtifact" => artifact(builder_path),
        "runtimeDeployArtifact" => artifact(runtime_path),
      }
      report["smoke"]["canonicalFixture"] = artifact(fixture_path)

      result = VmProvenanceReport.verify(
        report,
        generator_repository_root: generator_root,
        residential_repository_root: residential_root,
        source_bundle_dir:,
      )

      assert_equal "pass", result.fetch("status"), result.fetch("failures").inspect
      assert_equal true, result.fetch("verificationPerformed")
      assert_empty result.fetch("failures")

      actual_builder_sha256 = report.dig("residentialFlyer", "builderArtifact", "sha256")
      report.dig("residentialFlyer", "builderArtifact")["sha256"] = "f" * 64
      wrong_hash_result = VmProvenanceReport.verify(
        report,
        generator_repository_root: generator_root,
        residential_repository_root: residential_root,
        source_bundle_dir:,
      )
      assert_includes wrong_hash_result.fetch("failures"), "builder_artifact_sha256_mismatch"
      report.dig("residentialFlyer", "builderArtifact")["sha256"] = actual_builder_sha256

      File.binwrite(File.join(source_bundle_dir, "base_templete.ai"), "changed after source commit")
      changed_sha256 = Digest::SHA256.file(File.join(source_bundle_dir, "base_templete.ai")).hexdigest
      manifest.fetch("assets").first["sha256"] = changed_sha256
      File.write(File.join(source_bundle_dir, "manifest.json"), "#{JSON.pretty_generate(manifest)}\n")
      report.dig("source", "assets").first["sha256"] = changed_sha256

      changed_result = VmProvenanceReport.verify(
        report,
        generator_repository_root: generator_root,
        residential_repository_root: residential_root,
        source_bundle_dir:,
      )
      assert_includes changed_result.fetch("failures"), "source_asset_differs_from_source_commit:base_templete.ai"
    end
  end

  private

  def valid_report
    {
      "schemaVersion" => 1,
      "source" => {
        "manifestSchemaVersion" => 2,
        "templateId" => "normal-02",
        "version" => "2026.07.18.1",
        "sourceCommit" => COMMIT,
        "intakeCommit" => "c" * 40,
        "assets" => [
          {
            "path" => "base_templete.ai",
            "role" => "illustratorSource",
            "sha256" => SHA256,
          },
        ],
      },
      "residentialFlyer" => {
        "commit" => "d" * 40,
        "rollbackCommit" => "e" * 40,
        "builderArtifact" => {
          "path" => "templates/normal-02/adjusted_text_bounds.json",
          "sha256" => SHA256,
        },
        "runtimeDeployArtifact" => {
          "path" => "deploy/residential-flyer-worker.zip",
          "sha256" => SHA256,
        },
      },
      "smoke" => {
        "templateId" => "normal-02",
        "version" => "2026.07.18.1",
        "canonicalFixture" => {
          "path" => "fixtures/normal-02/source-reference.json",
          "sha256" => SHA256,
        },
      },
    }
  end

  def initialize_git_repository(repository_root)
    run_git(repository_root, "init", "-q")
  end

  def commit_all(repository_root, message)
    run_git(repository_root, "add", ".")
    run_git(
      repository_root,
      "-c", "user.name=Normal 02 Test",
      "-c", "user.email=normal02@example.invalid",
      "commit", "-q", "-m", message,
    )
    run_git(repository_root, "rev-parse", "HEAD").strip
  end

  def run_git(repository_root, *arguments)
    stdout, stderr, status = Open3.capture3("git", *arguments, chdir: repository_root)
    raise stderr unless status.success?

    stdout
  end

  def write_file(path, contents)
    FileUtils.mkdir_p(File.dirname(path))
    File.binwrite(path, contents)
  end

  def artifact(path)
    {
      "path" => path,
      "sha256" => Digest::SHA256.file(path).hexdigest,
    }
  end
end
