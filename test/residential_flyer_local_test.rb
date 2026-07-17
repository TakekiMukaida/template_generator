# frozen_string_literal: true

require "json"
require "minitest/autorun"
require "tmpdir"
require_relative "../lib/residential_flyer_local"

class ResidentialFlyerLocalTest < Minitest::Test
  def with_lane
    Dir.mktmpdir("residential-flyer-local-test-") do |root|
      root_path = Pathname.new(root)
      runtime_dir = root_path.join("runtime")
      job_dir = root_path.join("job")
      input_dir = job_dir.join("input")
      output_dir = job_dir.join("output")
      runtime_dir.mkpath
      input_dir.mkpath
      output_dir.mkpath

      runtime_dir.join("inject_content_to_final_output.jsx").write("// production jsx\n")
      runtime_dir.join("inject_content_to_final_output.config.json").write(
        JSON.pretty_generate(
          "inputAi" => "./input/final_templete.ai",
          "targetTextBoundsJson" => "./input/adjusted_text_bounds.json",
          "outputAi" => "./output/final_output.ai",
          "outputPdf" => "./output/final_output.pdf",
          "logFile" => "./output/inject_content_to_final_output.log",
          "adjustedTextBoundsJson" => "./output/adjusted_text_bounds.json"
        )
      )
      input_dir.join("base_templete.ai").write("base-ai")
      input_dir.join("adjusted_text_bounds.json").write(
        JSON.pretty_generate(
          "textBounds" => [{ "name" => "room_name" }],
          "displayTextMap" => { "room_name" => "base" },
          "displayRunsMap" => {}
        )
      )

      yield runtime_dir, job_dir
    end
  end

  def test_prepare_stages_runtime_copies_base_and_removes_stale_outputs
    with_lane do |runtime_dir, job_dir|
      stale_output = job_dir.join("output/final_output.pdf")
      stale_output.write("stale")
      runner = ResidentialFlyerLocal::Runner.new(job_dir:, runtime_dir:)

      runner.prepare!

      assert_equal "// production jsx\n", job_dir.join("inject_content_to_final_output.jsx").read
      assert_equal "base-ai", job_dir.join("input/final_templete.ai").read
      refute stale_output.exist?
    end
  end

  def test_prepare_merges_a_property_overlay_into_template_bounds
    with_lane do |runtime_dir, job_dir|
      property_json = job_dir.join("input/property_input.json")
      property_json.write(
        JSON.pretty_generate(
          "displayTextMap" => { "room_name" => "物件名", "walking_time" => "8 分" },
          "displayRunsMap" => { "walking_time" => [{ "start" => 0, "end" => 1 }] },
          "qrSlotMeta" => { "x" => 574.0, "y" => 512.0, "size" => 52.0 }
        )
      )
      runner = ResidentialFlyerLocal::Runner.new(
        job_dir:,
        runtime_dir:,
        property_json:
      )

      runner.prepare!

      materialized = JSON.parse(job_dir.join("input/adjusted_text_bounds.json").read)
      assert_equal [{ "name" => "room_name" }], materialized.fetch("textBounds")
      assert_equal "物件名", materialized.dig("displayTextMap", "room_name")
      assert_equal "8 分", materialized.dig("displayTextMap", "walking_time")
      assert_equal 574.0, materialized.dig("qrSlotMeta", "x")
    end
  end

  def test_prepare_uses_a_self_contained_worker_payload_without_merging
    with_lane do |runtime_dir, job_dir|
      property_json = job_dir.join("input/property_input.json")
      payload = {
        "textBounds" => [{ "name" => "walking_time" }],
        "displayTextMap" => { "walking_time" => "19 分" },
        "custom" => true
      }
      property_json.write(JSON.pretty_generate(payload))
      runner = ResidentialFlyerLocal::Runner.new(
        job_dir:,
        runtime_dir:,
        property_json:
      )

      runner.prepare!

      assert_equal payload, JSON.parse(job_dir.join("input/adjusted_text_bounds.json").read)
    end
  end

  def test_preflight_reports_missing_worker_input
    with_lane do |runtime_dir, job_dir|
      job_dir.join("input/base_templete.ai").delete
      runner = ResidentialFlyerLocal::Runner.new(job_dir:, runtime_dir:)

      error = assert_raises(ResidentialFlyerLocal::Error) { runner.prepare! }

      assert_includes error.message, "base_templete.ai"
    end
  end

  def test_apple_script_escapes_double_quotes_and_backslashes
    script = ResidentialFlyerLocal.apple_script_for(
      Pathname.new('/tmp/a "quoted" \\ path/script.jsx'),
      timeout_seconds: 600
    )

    assert_includes script, 'with timeout of 600 seconds'
    assert_includes script, 'a \\"quoted\\" \\\\ path'
    assert_includes script, 'application id "com.adobe.illustrator"'
  end
end
