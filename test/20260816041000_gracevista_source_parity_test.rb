# frozen_string_literal: true

require "minitest/autorun"
require "digest"
require "json"
require "tmpdir"
require_relative "../lib/gracevista_source_parity"

class GracevistaSourceParityTest < Minitest::Test
  ROOT = File.expand_path("..", __dir__)

  def test_exporterはグループ内のexact_text_frameも候補に含める
    exporter = File.read(File.join(ROOT, "scripts/export_text_bounds.jsx"))

    assert_match(
      /buildSourceTextFrameCandidates\(\s*doc\.textFrames,\s*targetLayer\s*\)/,
      exporter,
    )
    refute_match(/buildSourceTextFrameCandidates\(\s*toArray\(doc\.textFrames\)/, exporter)
    assert_match(
      /appendExactNamedSourceTextFrameCandidates\(\s*sourceTextCandidates,\s*doc,\s*rawPageItems,\s*targetLayer\s*\)/,
      exporter,
    )
    assert_includes exporter, "findExactNamedTextFrame"
    assert_includes exporter, "layer.textFrames.getByName(targetName)"
  end

  def test_gateは不変の正本shaを判定し作業用コピーshaは証跡だけに残す
    runner = File.read(
      File.join(ROOT, "scripts/20260816041500_run_gracevista_source_parity.rb"),
    )

    refute_match(/failures.*temporary_input_sha/, runner)
    assert_includes runner, '"temporaryInputSha256Before"'
    assert_includes runner, '"temporaryInputSha256After"'
    assert_includes runner, '"exactSourceMismatchNames"'
    assert_match(/3\.times do \|attempt_index\|/, runner)
    assert_includes runner, '"runtimeAttempts"'
    assert_match(/3\.times do \|runtime_attempt_index\|/, runner)
  end

  def test_source_display_mapは正本TextFrameの内容をexact名へ対応させる
    exported = {
      "textBounds" => [
        {
          "name" => "price",
          "sourceTextFrame" => {"contents" => "3,590"},
        },
        {
          "name" => "room_name",
          "sourceTextFrame" => {"contents" => "ハイツ伝馬町 1101号室"},
        },
      ],
    }

    assert_equal(
      {
        "price" => "3,590",
        "room_name" => "ハイツ伝馬町 1101号室",
      },
      GracevistaSourceParity.source_display_map(exported),
    )
  end

  def test_source_display_mapはduplicate名を拒否する
    exported = {
      "textBounds" => [
        {"name" => "price", "sourceTextFrame" => {"contents" => "1"}},
        {"name" => "price", "sourceTextFrame" => {"contents" => "2"}},
      ],
    }

    error = assert_raises(ArgumentError) do
      GracevistaSourceParity.source_display_map(exported)
    end
    assert_match(/duplicate text target: price/, error.message)
  end

  def test_exact_source_entriesは複数exportの成功分だけを蓄積する
    first = {
      "textBounds" => [
        {"name" => "point1", "sourceTextFrame" => {"name" => "point1"}},
        {"name" => "point2", "sourceTextFrame" => {"name" => "price"}},
      ],
    }
    second = {
      "textBounds" => [
        {"name" => "point1", "sourceTextFrame" => {"name" => "price"}},
        {"name" => "point2", "sourceTextFrame" => {"name" => "point2"}},
      ],
    }

    accumulated, missing = GracevistaSourceParity.accumulate_exact_source_entries(
      {},
      first,
    )
    assert_equal ["point2"], missing
    accumulated, missing = GracevistaSourceParity.accumulate_exact_source_entries(
      accumulated,
      second,
    )
    assert_empty missing

    merged = GracevistaSourceParity.apply_exact_source_entries(second, accumulated)
    assert_equal(
      %w[point1 point2],
      merged.fetch("textBounds").map do |entry|
        entry.dig("sourceTextFrame", "name")
      end,
    )
  end

  def test_equipment_payloadはsource_parityで全設備を未選択にする
    contract = {
      "sourceMode" => "embedded_library_slots_v1",
      "groups" => {
        "new_exchange" => {
          "labelComponentId" => "new_exchange_label",
          "orderedItemComponentIds" => %w[system_kitchen unit_bath],
        },
      },
      "commonApi" => {
        "supportedItemIds" => %w[system_kitchen unit_bath],
      },
    }

    payload = GracevistaSourceParity.equipment_payload(contract)

    assert_equal(
      {"system_kitchen" => false, "unit_bath" => false},
      payload.fetch("selection"),
    )
    assert_equal "label", payload.dig("meta", "components", "new_exchange_label", "kind")
    assert_equal 10, payload.dig("meta", "components", "system_kitchen", "order")
    assert_equal 20, payload.dig("meta", "components", "unit_bath", "order")
  end

  def test_runtime_profileは旧strictバンドルの契約から復元する
    canonical = {
      "resolutionRules" => {
        "sourceTextFrameResolution" => "exact_name_and_layer_only",
        "spatialFallback" => false,
      },
    }

    assert_equal(
      "strict-named-contract-v1",
      GracevistaSourceParity.runtime_profile(
        policy: {},
        manifest: {},
        canonical: canonical,
      ),
    )
  end

  def test_runtime_profileは不明な旧契約を推測しない
    error = assert_raises(ArgumentError) do
      GracevistaSourceParity.runtime_profile(
        policy: {},
        manifest: {},
        canonical: {"spatialFallback" => true},
      )
    end

    assert_match(/runtime profile is missing/, error.message)
  end

  def test_log_scanとexact_zero_gate
    counts = GracevistaSourceParity.scan_log(
      "[WARN] warning\r[ERROR] error\r[FALLBACK] fallback\r",
    )
    assert_equal(
      {
        "warnings" => 1,
        "errors" => 1,
        "fallbacks" => 1,
        "missing" => 0,
        "duplicates" => 0,
        "cleanupFailures" => 0,
        "overflows" => 0,
      },
      counts,
    )

    passing = GracevistaSourceParity.evaluate(
      absolute_error_pixels: 0,
      dimensions_equal: true,
      warnings: 0,
      errors: 0,
      fallbacks: 0,
      missing: 0,
      duplicates: 0,
      cleanup_failures: 0,
      overflows: 0,
      source_sha_before: "same",
      source_sha_after: "same",
      open_documents_before: 0,
      open_documents_after: 0,
    )
    assert_equal "pass", passing.fetch("status")

    failing = GracevistaSourceParity.evaluate(
      absolute_error_pixels: 1,
      dimensions_equal: true,
      warnings: 0,
      errors: 0,
      fallbacks: 0,
      missing: 0,
      duplicates: 0,
      cleanup_failures: 0,
      overflows: 0,
      source_sha_before: "same",
      source_sha_after: "same",
      open_documents_before: 0,
      open_documents_after: 0,
    )
    assert_equal "fail", failing.fetch("status")
    assert_equal ["absolute_error_pixels"], failing.fetch("failures")
  end

  def test_successor_bundleは宣言済みファイルだけをコピーしversionとhashを更新する
    Dir.mktmpdir do |root|
      source = File.join(root, "source")
      destination = File.join(root, "destination")
      Dir.mkdir(source)
      File.binwrite(File.join(source, "base_templete.ai"), "ai")
      File.write(File.join(source, "text_layout_policy.config.json"), "{}\n")
      File.write(File.join(source, "canonical_render_contract.json"), "{}\n")
      File.write(File.join(source, "equipment_slot_contract.json"), <<~JSON)
        {"templateId":"gracevista-9","version":"old"}
      JSON
      File.write(File.join(source, "provenance.json"), <<~JSON)
        {"templateId":"gracevista-9","version":"old","conversion":{"resultBaseAiSha256":"old","repairs":[]},"notes":[]}
      JSON
      File.write(File.join(source, "release-notes.md"), "# old\n")
      File.write(File.join(source, "base_templete.backup.ai"), "must not copy")
      File.write(File.join(source, "manifest.json"), <<~JSON)
        {
          "templateId":"gracevista-9",
          "version":"old",
          "files":{
            "base_templete.ai":"old",
            "text_layout_policy.config.json":"old"
          },
          "sidecarFiles":{
            "canonical_render_contract.json":"old",
            "equipment_slot_contract.json":"old",
            "provenance.json":"old",
            "release-notes.md":"old"
          }
        }
      JSON

      GracevistaSourceParity.build_successor_bundle(
        source_directory: source,
        destination_directory: destination,
        version: "2026.08.16.1",
        repairs: ["white difference AE=0"],
      )

      refute_path_exists File.join(destination, "base_templete.backup.ai")
      manifest = JSON.parse(File.read(File.join(destination, "manifest.json")))
      provenance = JSON.parse(File.read(File.join(destination, "provenance.json")))
      equipment = JSON.parse(
        File.read(File.join(destination, "equipment_slot_contract.json")),
      )
      assert_equal "2026.08.16.1", manifest.fetch("version")
      assert_equal "2026.08.16.1", provenance.fetch("version")
      assert_equal "2026.08.16.1", equipment.fetch("version")
      assert_includes provenance.dig("conversion", "repairs"), "white difference AE=0"
      assert_equal(
        Digest::SHA256.file(File.join(destination, "base_templete.ai")).hexdigest,
        manifest.dig("files", "base_templete.ai"),
      )
      assert_equal(
        Digest::SHA256.file(File.join(destination, "provenance.json")).hexdigest,
        manifest.dig("sidecarFiles", "provenance.json"),
      )
      assert_match(
        /# gracevista-9 2026\.08\.16\.1/,
        File.read(File.join(destination, "release-notes.md")),
      )
    end
  end

  def test_gracevista_9から16のsuccessor_manifestは実ファイルと一致し未公開である
    (9..16).each do |number|
      directory = File.join(
        ROOT,
        "templates",
        "gracevista-#{number}",
        "2026.08.16.1",
      )
      manifest = JSON.parse(File.read(File.join(directory, "manifest.json")))
      assert_equal "2026.08.16.1", manifest.fetch("version")
      assert_equal false, manifest.fetch("releaseReady")
      assert_equal "pending", manifest.fetch("vmValidationStatus")
      manifest.fetch("files").merge(manifest.fetch("sidecarFiles")).each do |name, sha256|
        path = File.join(directory, name)
        assert_path_exists path
        assert_equal Digest::SHA256.file(path).hexdigest, sha256
      end
    end
  end
end
