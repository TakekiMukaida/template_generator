# frozen_string_literal: true

require "digest"
require "json"
require "minitest/autorun"
require "pathname"

class GracevistaSchoolNamePositionTest < Minitest::Test
  ROOT = Pathname.new(__dir__).join("..").expand_path
  CANDIDATE = ROOT.join("templates/gracevista-1-v1/2026.07.22.1")
  EXPECTED_AI_SHA256 = "1230bc0a420ea219ebf1ddbad203aacf461edd1621f9e276c137938152f1b88f"
  GENERATED_FILENAMES = %w[
    adjusted_text_bounds.json
    base_templete_text_frame_metadata.json
    base_text_bounds.json
    inspection.json
    manifest.json
  ].freeze

  def test_school_name_uses_its_logical_left_edge_without_moving_the_distance_column
    policy = read_json(CANDIDATE.join("text_layout_policy.config.json"))
    defaults = policy.fetch("defaults")
    items = policy.fetch("items")
    school_name_policy = defaults.merge(items.fetch("life_information_name"))
    distance_policy = defaults.merge(items.fetch("life_information_distance"))

    assert_equal false, school_name_policy.fetch("preserveSourceFramePlacement")
    assert_equal true, distance_policy.fetch("preserveSourceFramePlacement")
    assert_equal "LEFT", school_name_policy.fetch("horizontalAlign")
    assert_equal "RIGHT", distance_policy.fetch("horizontalAlign")
    assert_equal true, school_name_policy.fetch("preserveSharedFontMemberPlacement")
    assert_equal true, distance_policy.fetch("preserveSharedFontMemberPlacement")
  end

  def test_life_information_pair_caps_the_shared_font_size_to_prevent_column_collision
    policy = read_json(CANDIDATE.join("text_layout_policy.config.json"))
    items = policy.fetch("items")

    assert_equal 7.25, items.dig("life_information_name", "maxSize")
    assert_equal 7.25, items.dig("life_information_distance", "maxSize")
    assert_equal "life_information_pair",
      items.dig("life_information_name", "sharedFontGroup")
    assert_equal "life_information_pair",
      items.dig("life_information_distance", "sharedFontGroup")
  end

  def test_source_candidate_is_immutable_ai_without_derived_release_files
    assert_equal EXPECTED_AI_SHA256,
      Digest::SHA256.file(CANDIDATE.join("base_templete.ai")).hexdigest

    GENERATED_FILENAMES.each do |filename|
      refute CANDIDATE.join(filename).exist?, "source candidate must not contain #{filename}"
    end
  end

  def test_required_font_contract_uses_the_same_release_identity
    required_fonts = read_json(CANDIDATE.join("qa/required_fonts.json"))

    assert_equal "gracevista-1-v1", required_fonts.fetch("templateId")
    assert_equal "2026.07.22.1", required_fonts.fetch("version")
  end

  private

  def read_json(path)
    JSON.parse(path.read)
  end
end
