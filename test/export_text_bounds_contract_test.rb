# frozen_string_literal: true

require "minitest/autorun"

class ExportTextBoundsContractTest < Minitest::Test
  ROOT = File.expand_path("..", __dir__)
  EXPORTER_PATH = File.join(ROOT, "scripts", "export_text_bounds.jsx")

  def test_declared_matching_order_matches_exact_name_first_implementation
    exporter = File.read(EXPORTER_PATH)

    assert_includes exporter, 'cand.name === targetName'
    assert_includes exporter, 'bestNamed.method = "exact_name_then_overlap"'
    assert_includes(
      exporter,
      'matchingOrder: ["exactName", "overlapArea", "centerDistance", "contentsLength"]',
    )
  end
end
