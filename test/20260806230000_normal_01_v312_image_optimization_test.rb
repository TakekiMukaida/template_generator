# frozen_string_literal: true

require "digest"
require "json"
require "minitest/autorun"
require "open3"

class Normal01V312ImageOptimizationTest < Minitest::Test
  ROOT = File.expand_path("..", __dir__)
  VERSION = "2026.08.06.1"
  PREDECESSOR_VERSION = "2026.08.05.3"
  BUNDLE_DIR = File.join(ROOT, "templates", "normal-01", VERSION)
  MAX_AI_BYTES = 20 * 1024 * 1024
  MAX_RASTER_PPI = 305.0
  PHOTO_SLOT_NAMES = %w[
    img_living
    img_bathroom
    img_powderroom
    img_kitchen
  ].freeze

  def test_candidate_reduces_ai_size_and_embedded_raster_resolution
    ai_path = File.join(BUNDLE_DIR, "base_templete.ai")

    assert File.file?(ai_path), ai_path
    assert_operator File.size(ai_path), :<=, MAX_AI_BYTES

    raster_rows = pdf_image_rows(ai_path)
    refute_empty raster_rows
    raster_rows.each do |row|
      assert_operator row.fetch(:x_ppi), :<=, MAX_RASTER_PPI, row.inspect
      assert_operator row.fetch(:y_ppi), :<=, MAX_RASTER_PPI, row.inspect
    end
  end

  def test_candidate_keeps_the_four_named_photo_slots_and_runtime_contract
    manifest = read_json("manifest.json")
    strict_audit = read_json("strict-audit.config.json")
    image_replace = read_json("image_replace.config.json")

    assert_equal "normal-01", manifest.fetch("templateId")
    assert_equal VERSION, manifest.fetch("version")
    assert_equal PREDECESSOR_VERSION,
                 read_json("provenance.json").fetch("predecessorVersion")
    assert_equal 4, manifest.dig("capabilities", "photoSlots")
    assert_equal PHOTO_SLOT_NAMES, strict_audit.fetch("photoSlots")
    assert_equal 4, image_replace.fetch("rules").length
    image_replace.fetch("rules").each do |rule|
      preprocess = rule.fetch("preprocess")
      assert_equal false, preprocess.fetch("preserveFullSource")
      refute preprocess.key?("fullSourcePlacement")
    end
    PHOTO_SLOT_NAMES.each do |slot_name|
      assert image_replace.fetch("rules").any? do |rule|
        rule.fetch("match").include?(slot_name)
      end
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
        page: Integer(columns[0]),
        number: Integer(columns[1]),
        type: columns[2],
        width: Integer(columns[3]),
        height: Integer(columns[4]),
        x_ppi: Float(columns[12]),
        y_ppi: Float(columns[13]),
      }
    end
  end
end
