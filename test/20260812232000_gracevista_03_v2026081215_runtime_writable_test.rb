# frozen_string_literal: true

require "digest"
require "json"
require "minitest/autorun"
require "pathname"

class Gracevista03V2026081218RuntimeWritableTest < Minitest::Test
  ROOT = Pathname(__dir__).parent
  PREDECESSOR = ROOT.join("templates/gracevista-3/2026.08.12.14")
  CANDIDATE = ROOT.join("templates/gracevista-3/2026.08.12.18")

  def test_successor_keeps_layout_and_makes_runtime_targets_writable
    manifest = read_json("manifest.json")
    contract = read_json("runtime_writable_contract.json")

    assert_equal "2026.08.12.18", manifest.fetch("version")
    assert_equal "2026.08.12.14", manifest.fetch("sourceVersion")
    assert_equal false, manifest.fetch("releaseReady")
    assert_equal false, manifest.fetch("activationPerformed")
    assert_equal false, manifest.dig("conversion", "databaseSchemaChanged")
    assert_equal false, manifest.dig("conversion", "sharedRuntimeChanged")
    assert_equal "img_living", contract.dig("photoSlot", "name")
    assert_equal false, contract.dig("photoSlot", "locked")
    assert_equal false, contract.dig("photoSlot", "placeholderLocked")
    assert_equal false, contract.dig("photoSlot", "clipLocked")
    assert_equal "図面", contract.dig("planDestination", "layer")
    assert_equal false, contract.dig("planDestination", "locked")
    assert_equal true, contract.dig("planDestination", "visible")
    assert_equal true, contract.dig("planDestination", "printable")
    assert_equal "__runtime_placement__", contract.fetch("activeLayer")
    assert_equal false, contract.fetch("contractSourceRefreshRequired")
    read_json("text_layout_policy.config.json").fetch("items").each do |name, item|
      assert_equal false, item.fetch("recoverSourceFrameByContract"), name
    end
  end

  def test_predecessor_is_not_modified
    predecessor_manifest = JSON.parse(PREDECESSOR.join("manifest.json").read)

    assert_equal predecessor_manifest.dig("files", "base_templete.ai"),
      Digest::SHA256.file(PREDECESSOR.join("base_templete.ai")).hexdigest
  end

  def test_bundle_hashes_match_candidate_files
    manifest = read_json("manifest.json")

    manifest.fetch("files").merge(manifest.fetch("sidecarFiles")).each do |name, digest|
      assert_equal digest, Digest::SHA256.file(CANDIDATE.join(name)).hexdigest, name
    end
  end

  def test_recovered_source_layout_contract_is_unchanged
    predecessor = JSON.parse(PREDECESSOR.join("source_reference_contract.json").read)
    candidate = read_json("source_reference_contract.json")

    assert_equal predecessor.fetch("items"), candidate.fetch("items")
    assert_equal predecessor.fetch("sourceAiSha256"),
      candidate.fetch("sourceAiSha256")
  end

  private

  def read_json(name)
    JSON.parse(CANDIDATE.join(name).read)
  end
end
