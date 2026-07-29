# frozen_string_literal: true

require "digest"
require "json"
require "minitest/autorun"
require "pathname"

class Gracevista06V303SourceCandidateTest < Minitest::Test
  ROOT = Pathname(__dir__).parent
  VERSION = "2026.07.30.3"
  CANDIDATE = ROOT.join("templates/gracevista-6", VERSION)
  AI_SHA =
    "4b3a97221cea9cf79367aa03a4a23d13a3e5552863cc852af5fce2046034135f"
  PREDECESSOR_SHA =
    "6c5df513d34bf0273f75c3e69886a1f8592099fc8f1806de1f05ce311e44d2fd"
  RUNTIME_COMMIT = "1de6fa2cf5ca0d801dbcd871ead2a0d577bc1d38"
  RUNTIME_JSX_SHA =
    "1afd50468e99c7c37ebd49a49753227c98bb3e5bb2b39aa034bec60a728004f5"
  EXPECTED_OVERLAP_PAIRS = [%w[all_wallpaper flooring]].freeze

  def test_immutable_v303とruntime_pin
    manifest = read_json(CANDIDATE.join("manifest.json"))
    provenance = read_json(CANDIDATE.join("provenance.json"))

    assert_equal VERSION, manifest.fetch("version")
    assert_equal AI_SHA, sha256(CANDIDATE.join("base_templete.ai"))
    assert_equal PREDECESSOR_SHA,
      manifest.dig("sourceAssetProvenance", "sourceAiSha256")
    assert_equal RUNTIME_COMMIT, manifest.fetch("runtimeCommit")
    assert_equal RUNTIME_JSX_SHA, manifest.fetch("runtimeJsxSha256")
    assert_equal "STATIC_PASS_VM_PROHIBITED", manifest.fetch("releaseState")
    assert_equal false, manifest.fetch("releaseReady")
    assert_equal false, manifest.fetch("releaseEligibility")
    assert_equal false, manifest.fetch("activationPerformed")
    assert_equal false, provenance.dig("scope", "windowsVmUsed")
    assert_equal false, provenance.dig("scope", "uploadPerformed")
    assert_equal false, provenance.dig("scope", "pushPerformed")
  end

  def test_source_bundle_hashとsource_derived分離
    manifest = read_json(CANDIDATE.join("manifest.json"))
    manifest.fetch("files").merge(manifest.fetch("sidecarFiles")).each do |name, expected|
      path = CANDIDATE.join(name)
      assert path.file?, name
      assert_equal expected, sha256(path), name
    end
    assert_equal manifest.fetch("sourceBundleHashSha256"), source_bundle_hash
    %w[
      adjusted_text_bounds.json
      base_templete_text_frame_metadata.json
      base_text_bounds.json
      exporter-provenance.json
      inspection.json
      required_fonts.json
      evidence
    ].each { |name| refute CANDIDATE.join(name).exist?, name }
  end

  def test_canonical_ownershipとstrict_template_only_capabilities
    contract = read_json(CANDIDATE.join("canonical_render_contract.json"))
    equipment = read_json(CANDIDATE.join("equipment_slot_contract.json"))
    manifest = read_json(CANDIDATE.join("manifest.json"))

    assert_equal 18, contract.fetch("canonicalLogicalFields").length
    assert_equal 16, contract.dig("physicalRenderTargets", "textFrames").length
    assert_equal ["additional_selling_point_4"],
      contract.dig(
        "templateExtensions",
        "additional_selling_points_v1",
        "logicalFields",
      )
    contract.fetch("derivedBindings").each_value do |binding|
      assert_equal "join_nonempty", binding.fetch("operation")
    end
    refute contract.to_json.include?("gracevista_point3_secondary_v1")
    assert_equal EXPECTED_OVERLAP_PAIRS,
      equipment.dig("rules", "allowedOverlapComponentPairs")
    assert_equal EXPECTED_OVERLAP_PAIRS,
      manifest.dig("contract", "equipmentAllowedOverlapComponentPairs")
    assert_equal false, manifest.dig("contract", "spatialFallback")
  end

  def test_source_commit_pinはmanifestとprovenanceで一致する
    manifest = read_json(CANDIDATE.join("manifest.json"))
    provenance = read_json(CANDIDATE.join("provenance.json"))
    source_commit = manifest["sourceCommit"]

    if source_commit.nil?
      assert_nil provenance.dig("generator", "sourceCommit")
    else
      assert_equal source_commit, provenance.dig("generator", "sourceCommit")
      assert_match(/\A[0-9a-f]{40}\z/, source_commit)
    end
  end

  private

  def read_json(path)
    JSON.parse(path.read)
  end

  def sha256(path)
    Digest::SHA256.file(path).hexdigest
  end

  def source_bundle_hash
    records = CANDIDATE.children.select(&:file?).reject do |path|
      path.basename.to_s == "manifest.json"
    end.sort_by { |path| path.basename.to_s }.map do |path|
      "#{path.basename}\u0000#{sha256(path)}\n"
    end
    Digest::SHA256.hexdigest(records.join)
  end
end
