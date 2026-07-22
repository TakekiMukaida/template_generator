# frozen_string_literal: true

require "digest"
require "json"
require "minitest/autorun"
require "pathname"

class GracevistaBandlessCandidateTest < Minitest::Test
  ROOT = Pathname.new(__dir__).join("..").expand_path
  CANDIDATE = ROOT.join("templates/gracevista-1-v1/2026.07.22.2")
  EXPECTED_AI_SHA256 = "ca86db899cef08040f3b9b47f001434d758e940eee222d497e048ef05a225b6e"
  GENERATED_FILENAMES = %w[
    adjusted_text_bounds.json
    base_templete_text_frame_metadata.json
    base_text_bounds.json
    inspection.json
    manifest.json
  ].freeze

  def test_user_edited_ai_is_frozen_as_a_new_immutable_candidate
    assert CANDIDATE.join("base_templete.ai").file?
    assert_equal EXPECTED_AI_SHA256,
      Digest::SHA256.file(CANDIDATE.join("base_templete.ai")).hexdigest

    GENERATED_FILENAMES.each do |filename|
      refute CANDIDATE.join(filename).exist?, "source candidate must not contain #{filename}"
    end
  end

  def test_life_information_contract_is_preserved
    policy = read_json("text_layout_policy.config.json")

    %w[life_information_name life_information_distance].each do |target_name|
      assert_equal 7.25, policy.dig("items", target_name, "maxSize")
      assert_equal 2, policy.dig("items", target_name, "maxInputLines")
      assert_equal "life_information_pair",
        policy.dig("items", target_name, "sharedFontGroup")
    end
  end

  def test_release_identity_is_updated_without_changing_the_machine_contract
    required_fonts = read_json("qa/required_fonts.json")
    release_notes = CANDIDATE.join("release-notes.md").read

    assert_equal "gracevista-1-v1", required_fonts.fetch("templateId")
    assert_equal "2026.07.22.2", required_fonts.fetch("version")
    assert_includes release_notes, "伊波_帯"
    assert_includes release_notes, "削除"
  end

  private

  def read_json(relative_path)
    JSON.parse(CANDIDATE.join(relative_path).read)
  end
end
