# frozen_string_literal: true

require "json"
require "minitest/autorun"
require "tmpdir"

residential_flyer_root = ENV.fetch("RESIDENTIAL_FLYER_ROOT")
require File.join(
  residential_flyer_root,
  "scripts/lib/20260718004811_template_runtime_validation",
)

class Normal02ResidentialGate1IntegrationTest < Minitest::Test
  BUNDLE_DIR = File.expand_path(
    "../templates/normal-02/2026.07.18.1",
    __dir__,
  )

  def test_current_normal_02_manifest_v2_and_source_bundle_pass_residential_gate_1
    Dir.mktmpdir do |directory|
      inspection_path = File.join(directory, "inspection.json")
      File.write(
        inspection_path,
        "#{JSON.pretty_generate(inspection_fixture)}\n",
      )

      result = TemplateRuntimeValidation.validate_gate_1(
        bundle_dir: BUNDLE_DIR,
        inspection_path:,
        expected_template_id: "normal-02",
        expected_version: "2026.07.18.1",
      )

      assert_equal "pass", result.fetch("status"), result.fetch("failures").inspect
      assert_equal "assets", result.dig("evidence", "sourceAssetRegistry")
    end
  end

  private

  def inspection_fixture
    keys = TemplateRuntimeValidation::STANDARD_TEXT_KEYS
    {
      "textBounds" => keys.map { |name| { "name" => name } },
      "textFrames" => keys.map { |name| { "name" => name, "logicalName" => name } },
      "layers" => TemplateRuntimeValidation::REQUIRED_LAYERS,
      "photoSlots" => %w[living kitchen bathroom powderroom],
      "planSlots" => ["plan"],
      "fonts" => ["GenWanMin2JP-M"],
    }
  end
end
