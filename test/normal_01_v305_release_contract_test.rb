# frozen_string_literal: true

require "digest"
require "json"
require "minitest/autorun"

class Normal01V305ReleaseContractTest < Minitest::Test
  ROOT = File.expand_path("..", __dir__)
  VERSION = "2026.07.30.5"
  PREDECESSOR_VERSION = "2026.07.30.4"
  SOURCE_OUTLINE_VERSION = "2026.07.30.1"
  BUNDLE_DIR = File.join(ROOT, "templates", "normal-01", VERSION)
  PREDECESSOR_DIR = File.join(ROOT, "templates", "normal-01", PREDECESSOR_VERSION)
  SOURCE_OUTLINE_DIR = File.join(ROOT, "templates", "normal-01", SOURCE_OUTLINE_VERSION)
  RUNTIME_COMMIT = "05eb8fbd07c93f6ed065a64f48a86d00daadef5b"
  SOURCE_COMMIT = "d1691b0ef94bd566b6cdb3b4152b823e03a39b61"

  def test_release_identity_and_runtime_are_pinned
    manifest = read_json("manifest.json")

    assert_equal "normal-01", manifest.fetch("templateId")
    assert_equal "normal-01", manifest.fetch("runtimeTemplateKey")
    assert_equal VERSION, manifest.fetch("version")
    assert_equal RUNTIME_COMMIT, manifest.fetch("runtimeCommit")
    assert_equal SOURCE_COMMIT, manifest.fetch("sourceCommit")
    assert_equal false, manifest.fetch("sourceCommitPending")
    assert_equal false, manifest.fetch("releaseReady")
    assert_equal false, manifest.fetch("releaseApproved")
    assert_equal false, manifest.fetch("activationPerformed")
    assert_equal false, manifest.fetch("uploaded")
    assert_equal false, manifest.fetch("sharedRuntimeChanged")
  end

  def test_property_type_is_live_text_with_source_outline_visual_gate
    manifest = read_json("manifest.json")
    contract = read_json("property_type_typography_contract.json")
    current_ai = File.join(BUNDLE_DIR, "base_templete.ai")
    predecessor_ai = File.join(PREDECESSOR_DIR, "base_templete.ai")
    source_outline_ai = File.join(SOURCE_OUTLINE_DIR, "base_templete.ai")
    current_sha256 = Digest::SHA256.file(current_ai).hexdigest

    refute_equal Digest::SHA256.file(predecessor_ai).hexdigest, current_sha256
    assert_equal current_sha256, manifest.fetch("sourceAiSha256")
    assert_equal current_sha256, manifest.dig("files", "base_templete.ai")
    assert_equal(
      Digest::SHA256.file(source_outline_ai).hexdigest,
      contract.dig("sourceOutline", "aiSha256"),
    )
    assert_equal "property_type", contract.fetch("targetTextFrame")
    assert_equal "新規リノベーション物件", contract.fetch("referenceText")
    assert_equal true, contract.fetch("requireLiveText")
    assert_equal "GenWanMin2JP-SB", contract.dig("font", "postScriptName")
    assert_equal "pass", contract.dig("sourceOutlineWhiteDifference", "status")
    assert_operator(
      contract.dig("sourceOutlineWhiteDifference", "intersectionOverUnionPercent"),
      :>=,
      50,
    )
    assert_operator(
      contract.dig("sourceOutlineWhiteDifference", "heightDeltaPx").abs,
      :<=,
      2,
    )
    assert_operator(
      contract.dig("sourceOutlineWhiteDifference", "widthDeltaPx").abs,
      :<=,
      4,
    )
    assert_in_delta(
      100,
      contract.dig("sourceOutlineWhiteDifference", "whitePixelRatioPercent"),
      10,
    )
  end

  def test_property_type_collapses_api_line_break_without_inserting_a_space
    policy = read_json("text_layout_policy.config.json")
    property_type_policy = policy.dig("items", "property_type")

    assert_equal true, property_type_policy.fetch("collapseInputLineBreaks")
    assert_equal "", property_type_policy.fetch("lineBreakJoiner")
    assert_equal true, property_type_policy.fetch("preserveSourceTextRuns")
    assert_equal true, property_type_policy.fetch("preserveSourceCharacterTransforms")
  end

  def test_manifest_hashes_match_source_authored_files
    manifest = read_json("manifest.json")
    declared_files = manifest.fetch("files").merge(manifest.fetch("sidecarFiles"))

    declared_files.each do |relative_path, expected_sha256|
      actual_sha256 = Digest::SHA256.file(File.join(BUNDLE_DIR, relative_path)).hexdigest
      assert_equal expected_sha256, actual_sha256, relative_path
    end
  end

  def test_source_bundle_does_not_contain_vm_derived_files
    forbidden_files = %w[
      adjusted_text_bounds.json
      base_templete_text_frame_metadata.json
      base_text_bounds.json
      inspection.json
    ]

    forbidden_files.each do |filename|
      refute File.exist?(File.join(BUNDLE_DIR, filename)), filename
    end
  end

  private

  def read_json(filename)
    JSON.parse(File.read(File.join(BUNDLE_DIR, filename)))
  end
end
