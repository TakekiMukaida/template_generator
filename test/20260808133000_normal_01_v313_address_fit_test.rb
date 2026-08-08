# frozen_string_literal: true

require "digest"
require "json"
require "minitest/autorun"
require "open3"

class Normal01V313AddressFitTest < Minitest::Test
  ROOT = File.expand_path("..", __dir__)
  VERSION = "2026.08.08.1"
  PREDECESSOR_VERSION = "2026.08.06.1"
  BUNDLE_DIR = File.join(ROOT, "templates", "normal-01", VERSION)
  EXPECTED_AI_SHA256 =
    "f8f7f304640714480d71f6f3ace88228ca8f67623c1eb6e0e491236e569fe215"
  MAX_AI_BYTES = 20 * 1024 * 1024
  MAX_RASTER_PPI = 305.0

  def test_address_fit_change_is_scoped_to_the_template_contract
    manifest = read_json("manifest.json")
    provenance = read_json("provenance.json")
    address_policy = read_json("text_layout_policy.config.json").fetch(
      "derivedItems",
    ).fetch("address")
    transformation = provenance.fetch("transformation")

    assert_equal VERSION, manifest.fetch("version")
    assert_equal PREDECESSOR_VERSION, provenance.fetch("predecessorVersion")
    assert_equal "widen_address_logical_bound_and_reduce_minimum_size",
                 transformation.fetch("kind")
    assert_equal 71.659, transformation.fetch("addressLogicalBoundWidthBefore")
    assert_equal 91.659, transformation.fetch("addressLogicalBoundWidthAfter")
    assert_equal 8, transformation.fetch("addressMinimumFontSizeBefore")
    assert_equal 7, transformation.fetch("addressMinimumFontSizeAfter")
    assert_equal 7, address_policy.fetch("minSize")
    assert_equal false, transformation.fetch("sharedRuntimeChanged")
    assert_equal false, manifest.fetch("sharedRuntimeChanged")
  end

  def test_candidate_keeps_the_lightweight_raster_contract
    ai_path = File.join(BUNDLE_DIR, "base_templete.ai")

    assert_equal EXPECTED_AI_SHA256, Digest::SHA256.file(ai_path).hexdigest
    assert_operator File.size(ai_path), :<=, MAX_AI_BYTES
    pdf_image_rows(ai_path).each do |row|
      assert_operator row.fetch(:x_ppi), :<=, MAX_RASTER_PPI, row.inspect
      assert_operator row.fetch(:y_ppi), :<=, MAX_RASTER_PPI, row.inspect
    end
    read_json("image_replace.config.json").fetch("rules").each do |rule|
      preprocess = rule.fetch("preprocess")
      assert_equal false, preprocess.fetch("preserveFullSource")
      refute preprocess.key?("fullSourcePlacement")
    end
  end

  def test_manifest_hashes_match_every_declared_source_file
    manifest = read_json("manifest.json")
    declared_files = manifest.fetch("files").merge(manifest.fetch("sidecarFiles"))

    declared_files.each do |relative_path, expected_sha256|
      path = File.join(BUNDLE_DIR, relative_path)
      assert File.file?(path), relative_path
      assert_equal expected_sha256, Digest::SHA256.file(path).hexdigest, relative_path
    end
  end

  def test_source_bundle_does_not_contain_vm_derived_files
    %w[
      adjusted_text_bounds.json
      base_templete_text_frame_metadata.json
      base_text_bounds.json
      inspection.json
    ].each do |filename|
      refute File.exist?(File.join(BUNDLE_DIR, filename)), filename
    end
  end

  private

  def read_json(filename)
    JSON.parse(File.read(File.join(BUNDLE_DIR, filename)))
  end

  def pdf_image_rows(ai_path)
    output, error, status = Open3.capture3("pdfimages", "-list", ai_path)
    assert status.success?, error

    output.lines.filter_map do |line|
      columns = line.split
      next unless columns.length >= 14 && columns[0].match?(/\A\d+\z/)

      {
        x_ppi: Float(columns[12]),
        y_ppi: Float(columns[13]),
      }
    end
  end
end
