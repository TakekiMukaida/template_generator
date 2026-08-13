# frozen_string_literal: true

require "digest"
require "fileutils"
require "json"
require "minitest/autorun"
require "pathname"
require "tmpdir"
require_relative "../scripts/20260813105000_build_gracevista_04_v202608131_source"

class Gracevista04V202608131SourceCandidateTest < Minitest::Test
  ROOT = Pathname(__dir__).parent
  PREDECESSOR_VERSION = "2026.07.29.8"
  VERSION = "2026.08.13.1"
  AI_SHA256 =
    "54a3e00176f165aa7c3a719b7463171bf1f016f11086db80f3e5d4bcf06b1db9"
  RUNTIME_COMMIT = "3e511f4ac5cd558c67208b8140468e90a7773734"
  RUNTIME_JSX_SHA256 =
    "cdda47442f9076e38bb553db4513c5b2523a7db55526ac752e8112865cbaac02"

  def setup
    @temporary_directory = Dir.mktmpdir("gracevista-04-v202608131-test-")
    @temporary_root = Pathname(@temporary_directory)
    source = ROOT.join("templates/gracevista-4", PREDECESSOR_VERSION)
    destination = @temporary_root.join(
      "templates/gracevista-4",
      PREDECESSOR_VERSION,
    )
    FileUtils.mkdir_p(destination.dirname)
    FileUtils.cp_r(source, destination)
  end

  def teardown
    FileUtils.remove_entry(@temporary_directory)
  end

  def test_byte_identical_aiを新しい不変versionへコピーする
    source_ai = @temporary_root.join(
      "templates/gracevista-4",
      PREDECESSOR_VERSION,
      "base_templete.ai",
    )
    before_sha256 = sha256(source_ai)

    result = Gracevista04V202608131Source.build!(root: @temporary_root)

    candidate = @temporary_root.join("templates/gracevista-4", VERSION)
    assert_equal AI_SHA256, before_sha256
    assert_equal before_sha256, sha256(source_ai)
    assert_equal before_sha256, sha256(candidate.join("base_templete.ai"))
    assert_equal false, result.fetch("sourceChangedDuringBuild")
    assert_equal "byte-identical-copy-without-illustrator-save",
      result.fetch("copyMode")
  end

  def test_manifestは現行runtimeと未検証状態を固定する
    Gracevista04V202608131Source.build!(root: @temporary_root)
    candidate = @temporary_root.join("templates/gracevista-4", VERSION)
    manifest = read_json(candidate.join("manifest.json"))
    provenance = read_json(candidate.join("provenance.json"))

    assert_equal "gracevista-4", manifest.fetch("templateId")
    assert_equal VERSION, manifest.fetch("version")
    assert_nil manifest.fetch("sourceCommit")
    assert_equal RUNTIME_COMMIT, manifest.fetch("runtimeCommit")
    assert_equal RUNTIME_JSX_SHA256, manifest.fetch("runtimeJsxSha256")
    assert_equal "strict-named-contract-v1", manifest.fetch("runtimeProfile")
    assert_equal "SOURCE_RECEIVED", manifest.fetch("releaseState")
    assert_equal false, manifest.fetch("releaseReady")
    assert_equal false, manifest.fetch("activationPerformed")
    assert_equal PREDECESSOR_VERSION,
      provenance.dig("immediatePredecessor", "version")
    assert_equal "red", provenance.dig("currentRuntimeValidation", "red", "status")
    assert_equal "green", provenance.dig("currentRuntimeValidation", "green", "status")
  end

  def test_source_hashとsource_derived分離を維持する
    Gracevista04V202608131Source.build!(root: @temporary_root)
    candidate = @temporary_root.join("templates/gracevista-4", VERSION)
    manifest = read_json(candidate.join("manifest.json"))

    manifest.fetch("files").merge(manifest.fetch("sidecarFiles")).each do |name, expected|
      path = candidate.join(name)
      assert path.file?, name
      assert_equal expected, sha256(path), name
    end
    %w[
      adjusted_text_bounds.json
      base_templete_text_frame_metadata.json
      base_text_bounds.json
      exporter-provenance.json
      inspection.json
      required_fonts.json
      evidence
    ].each { |name| refute candidate.join(name).exist?, name }
  end

  def test_existing_targetを上書きしない
    Gracevista04V202608131Source.build!(root: @temporary_root)

    error = assert_raises(ArgumentError) do
      Gracevista04V202608131Source.build!(root: @temporary_root)
    end

    assert_match(/already exists/, error.message)
  end

  private

  def read_json(path)
    JSON.parse(path.read)
  end

  def sha256(path)
    Digest::SHA256.file(path).hexdigest
  end
end
