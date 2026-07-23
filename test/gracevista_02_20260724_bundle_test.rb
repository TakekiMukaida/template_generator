# frozen_string_literal: true

require "digest"
require "json"
require "minitest/autorun"
require "open3"
require "pathname"

class Gracevista0220260724BundleTest < Minitest::Test
  ROOT = Pathname.new(__dir__).join("..").realpath
  BUNDLE = ROOT.join("templates/gracevista-2/2026.07.24.1")
  STRICT_AUDIT = ROOT.join("work/gracevista-2-2026.07.24.1/strict-layer-audit.json")
  SOURCE_FILES = %w[
    base_templete.ai
    canonical_render_contract.json
    equipment_slot_contract.json
    fixed_equipment_layer_contract.json
    image_layer_contract.json
    image_replace.config.json
    provenance.json
    release-notes.md
    text_layout_policy.config.json
    thumbnail.jpg
  ].freeze
  DERIVED_FILES = %w[
    adjusted_text_bounds.json
    base_templete_text_frame_metadata.json
    base_text_bounds.json
    inspection.json
  ].freeze

  def sha256(path)
    Digest::SHA256.file(path).hexdigest
  end

  def test_bundle_hashes_contract_and_strict_layer_audit
    manifest = JSON.parse(BUNDLE.join("manifest.json").read)

    assert_equal "gracevista-2", manifest.fetch("templateId")
    assert_equal "2026.07.24.1", manifest.fetch("version")
    assert_match(/\A[0-9a-f]{40}\z/, manifest.fetch("sourceCommit"))
    assert_equal false, manifest.dig("contract", "debugBoundsVisible")
    assert_equal false, manifest.fetch("releaseReady")
    assert_equal "pending", manifest.fetch("vmValidationStatus")

    SOURCE_FILES.each do |name|
      path = BUNDLE.join(name)
      assert path.file?, "missing source file: #{name}"
      expected = manifest.fetch("files").merge(manifest.fetch("sidecarFiles")).fetch(name)
      assert_equal expected, sha256(path), "SHA-256 mismatch: #{name}"
    end

    DERIVED_FILES.each do |name|
      refute BUNDLE.join(name).exist?, "derived file must not be in source bundle: #{name}"
    end

    audit = JSON.parse(STRICT_AUDIT.read)
    assert_equal "pass", audit.fetch("status")
    assert_empty audit.fetch("issues")
    assert_equal sha256(BUNDLE.join("base_templete.ai")), audit.fetch("inputSha256")
    assert_equal false, audit.dig("layers", "__text_bounds_debug__", "visible")
    assert_equal false, audit.dig("layers", "__text_bounds_debug__", "printable")
    assert_equal false, audit.dig("layers", "__plan_bounds_debug__", "visible")
    assert_equal false, audit.dig("layers", "__plan_bounds_debug__", "printable")

    validator = ROOT.join("scripts/validate_template_bundles.rb")
    stdout, stderr, status = Open3.capture3(
      "ruby",
      validator.to_s,
      BUNDLE.join("manifest.json").to_s,
      chdir: ROOT.to_s,
    )
    assert status.success?, "#{stdout}\n#{stderr}"
  end
end
