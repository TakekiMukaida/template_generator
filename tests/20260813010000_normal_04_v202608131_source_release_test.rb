# frozen_string_literal: true

require "minitest/autorun"
require "digest"
require "fileutils"
require "json"
require "tmpdir"
require_relative "../scripts/lib/20260813010000_normal_04_v202608131_source_release"

class Normal04V202608131SourceReleaseTest < Minitest::Test
  def test_configはimmutableな新versionを指す
    config = Normal04V202608131SourceRelease.config

    assert_equal "normal-04", config.fetch("templateId")
    assert_equal "2026.08.13.1", config.fetch("version")
    assert_equal "2026.07.20.4", config.fetch("sourceVersion")
    assert_equal "strict-named-contract-v1", config.fetch("runtimeProfile")
    assert_equal "named-contract-v2", config.fetch("exporterProfile")
  end

  def test_manifestは18項目と写真4枠をstrict_runtimeへ固定する
    file_hashes = Normal04V202608131SourceRelease.source_filenames.to_h do |filename|
      [filename, "a" * 64]
    end

    manifest = Normal04V202608131SourceRelease.build_manifest(file_hashes:)

    assert_nil manifest.fetch("sourceCommit")
    assert_equal true, manifest.fetch("sourceCommitPending")
    assert_equal "strict-named-contract-v1",
      manifest.dig("capabilities", "runtimeProfile")
    assert_equal 18, manifest.dig("canonicalContract", "logicalFields")
    assert_equal 4, manifest.dig("imageContract", "expectedSlotCount")
    assert_equal 4.5,
      manifest.dig("templateSpecificFitPolicy", "point2Point3DisplayMinSizePt")
    assert_equal false, manifest.fetch("releaseReady")
    assert_equal "STATIC_AUDIT_PENDING", manifest.fetch("releaseState")
  end

  def test_source_bundleへVM派生fileを混入させない
    result = Normal04V202608131SourceRelease.evaluate_source_filenames(
      Normal04V202608131SourceRelease.source_filenames +
        ["adjusted_text_bounds.json"],
    )

    assert_equal "fail", result.fetch("status")
    assert_includes result.fetch("failures"),
      "derived source file: adjusted_text_bounds.json"
  end

  def test_source_bundleは必須fileの欠落を拒否する
    filenames = Normal04V202608131SourceRelease.source_filenames -
      ["equipment_slot_contract.json"]

    result = Normal04V202608131SourceRelease.evaluate_source_filenames(filenames)

    assert_equal "fail", result.fetch("status")
    assert_includes result.fetch("failures"),
      "missing source file: equipment_slot_contract.json"
  end

  def test_prepareはAIをbyte_identicalで複製し派生fileを含めない
    Dir.mktmpdir do |directory|
      source_directory = File.join(directory, "source")
      target_directory = File.join(directory, "target")
      FileUtils.mkdir_p(source_directory)
      copied_filenames.each do |filename|
        content = filename == "equipment_slot_contract.json" ?
          JSON.generate("version" => "2026.07.20.3", "status" => "old") :
          "source:#{filename}"
        File.binwrite(File.join(source_directory, filename), content)
      end
      source_ai_sha256 = Digest::SHA256.file(
        File.join(source_directory, "base_templete.ai"),
      ).hexdigest

      result = Normal04V202608131SourceRelease.prepare_source_bundle(
        source_directory:,
        target_directory:,
        expected_source_ai_sha256: source_ai_sha256,
        source_commit: "1" * 40,
        source_commit_time: "2026-07-20T00:00:00+09:00",
      )

      assert_equal "pass", result.fetch("status")
      assert_equal source_ai_sha256,
        Digest::SHA256.file(File.join(target_directory, "base_templete.ai")).hexdigest
      assert_equal(
        (Normal04V202608131SourceRelease.source_filenames + ["manifest.json"]).sort,
        Dir.children(target_directory).sort
      )
      equipment = JSON.parse(
        File.read(File.join(target_directory, "equipment_slot_contract.json")),
      )
      assert_equal "2026.08.13.1", equipment.fetch("version")
      assert_equal "static_audit_pending", equipment.fetch("status")
    end
  end

  def test_static_audit_configはnormal04固有のstrict契約を固定する
    configs = Normal04V202608131SourceRelease.static_audit_configs
    strict = configs.fetch("strict-audit.config.json")
    equipment = configs.fetch("equipment-audit.config.json")
    property_version = configs.fetch("property-version-audit.config.json")

    assert_equal 15, strict.fetch("canonicalFields").length
    assert_equal strict.fetch("canonicalFields"), strict.fetch("textFrameFields")
    assert_equal %w[
      img_living
      img_kitchen
      img_bathroom
      img_powderroom
    ], strict.fetch("photoSlots")
    assert_equal 35,
      equipment.fetch("slotsByGroup").values.flatten.length
    assert_equal 20,
      equipment.fetch("componentsByGroup").values.flatten.length
    assert_equal({ "RENOVATION" => 14, "REFORM" => 9 },
      property_version.fetch("expectedDirectCompoundPathCounts"))
    assert_equal 14,
      property_version.fetch("expectedSourceReferenceDirectCompoundPathCount")
  end

  def test_長文point2_point3はtemplate固有の4_5pt下限でfitさせる
    policy_path = File.expand_path(
      "../templates/normal-04/2026.08.13.1/text_layout_policy.config.json",
      __dir__,
    )
    policy = JSON.parse(File.read(policy_path))

    assert_equal 4.5,
      policy.dig("items", "point2_point3_display", "minSize")
  end

  def test_static_repair_policyは監査issueだけを修復対象にする
    policy = Normal04V202608131SourceRelease.static_repair_policy

    assert_equal %w[__text_bounds_debug__ __plan_bounds_debug__],
      policy.fetch("hiddenNonprintingLayers")
    assert_equal %w[
      img_living
      img_kitchen
      img_bathroom
      img_powderroom
    ], policy.fetch("unnamedRasterSlots")
    assert_equal ["img_kitchen"], policy.fetch("flattenSingleRasterSlots")
    assert_equal 1, policy.fetch("maximumCandidateSaveCount")
    assert_equal false, policy.fetch("allowGeometryChange")
  end

  def test_repair_metadataは正本identityを残し候補AIの新SHAを固定する
    Dir.mktmpdir do |directory|
      target_directory = File.join(directory, "target")
      FileUtils.mkdir_p(target_directory)
      Normal04V202608131SourceRelease.source_filenames.each do |filename|
        content = filename == "provenance.json" ?
          JSON.generate(
            "conversion" => {
              "mode" => "byte-identical-ai-and-sidecar-successor",
              "candidateSaveCountForThisVersion" => 0,
            },
          ) :
          "candidate:#{filename}"
        File.binwrite(File.join(target_directory, filename), content)
      end
      before_sha256 = Digest::SHA256.file(
        File.join(target_directory, "base_templete.ai"),
      ).hexdigest
      File.binwrite(
        File.join(target_directory, "base_templete.ai"),
        "repaired-candidate-ai",
      )
      after_sha256 = Digest::SHA256.file(
        File.join(target_directory, "base_templete.ai"),
      ).hexdigest

      result = Normal04V202608131SourceRelease.apply_static_repair_metadata(
        target_directory:,
        repair_report: {
          "beforeAiSha256" => before_sha256,
          "afterAiSha256" => after_sha256,
          "candidateSaveCount" => 1,
          "geometryChanged" => false,
        },
      )

      assert_equal "pass", result.fetch("status")
      provenance = JSON.parse(
        File.read(File.join(target_directory, "provenance.json")),
      )
      manifest = JSON.parse(
        File.read(File.join(target_directory, "manifest.json")),
      )
      assert_equal "template-specific-structure-repair-successor",
        provenance.dig("conversion", "mode")
      assert_equal 1,
        provenance.dig("conversion", "candidateSaveCountForThisVersion")
      assert_equal after_sha256,
        manifest.dig("files", "base_templete.ai")
      assert_equal false,
        manifest.dig("validation", "authoritativeAiByteIdentical")
      assert_includes(
        File.read(File.join(target_directory, "release-notes.md")),
        after_sha256,
      )
    end
  end

  def test_pin_source_commitはfresh_static_passだけを固定する
    Dir.mktmpdir do |directory|
      target_directory = File.join(directory, "target")
      FileUtils.mkdir_p(target_directory)
      Normal04V202608131SourceRelease.source_filenames.each do |filename|
        content = case filename
        when "provenance.json"
          JSON.generate("conversion" => {}, "staticRepair" => { "candidateSaveCount" => 1 })
        when "equipment_slot_contract.json"
          JSON.generate("status" => "static_audit_pending")
        else
          "candidate:#{filename}"
        end
        File.binwrite(File.join(target_directory, filename), content)
      end
      candidate_ai_sha256 = Digest::SHA256.file(
        File.join(target_directory, "base_templete.ai"),
      ).hexdigest
      summary_path = File.join(directory, "static-audit-summary.json")
      File.write(
        summary_path,
        JSON.generate(
          "status" => "pass",
          "candidateAiSha256" => candidate_ai_sha256,
          "beforeDocuments" => [],
          "afterDocuments" => [],
          "audits" => %w[strict equipment property-version].map do |audit_id|
            { "id" => audit_id, "status" => "pass", "scriptSha256" => "a" * 64 }
          end,
        ),
      )

      result = Normal04V202608131SourceRelease.pin_source_commit(
        target_directory:,
        source_commit: "1" * 40,
        static_audit_summary_path: summary_path,
      )

      assert_equal "pass", result.fetch("status")
      manifest = JSON.parse(
        File.read(File.join(target_directory, "manifest.json")),
      )
      assert_equal "1" * 40, manifest.fetch("sourceCommit")
      assert_equal false, manifest.fetch("sourceCommitPending")
      assert_equal "STATIC_PASS", manifest.fetch("releaseState")
      assert_equal "pass", manifest.dig("validation", "strictIllustratorAudit")
      assert_equal false, manifest.fetch("releaseReady")
    end
  end

  private

  def copied_filenames
    Normal04V202608131SourceRelease.source_filenames -
      %w[provenance.json release-notes.md]
  end
end
