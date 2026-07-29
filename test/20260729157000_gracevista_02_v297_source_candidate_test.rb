# frozen_string_literal: true

require "digest"
require "json"
require "minitest/autorun"
require "pathname"

class Gracevista02V297SourceCandidateTest < Minitest::Test
  ROOT = Pathname(__dir__).parent
  VERSION = "2026.07.29.7"
  CANDIDATE = ROOT.join("templates", "gracevista-2", VERSION)
  PREDECESSOR_SHA256 =
    "49c3dec79ec8df844a3d04e801407ec80cd9195bb5b674d757fb40f0ea8c3f97"
  RUNTIME_COMMIT = "4e5acff22ea5da1b7a9f9dc8d40a9fd8052d0c53"
  PHYSICAL_TARGETS = %w[
    property_type
    completion_date_and_is_it_done
    price
    room_size
    room_type
    life_information_distance
    life_information_name
    station_name
    route_display
    bus_ride_time_display
    bus_stop_quoted
    bus_stop_walking_time
    detail
    point1
    point2
    point3
    room_name
    room_number
  ].freeze
  BUS_FIELDS = %w[
    bus_ride_time_display
    bus_stop_quoted
    bus_stop_walking_time
  ].freeze
  DERIVED_FILES = %w[
    adjusted_text_bounds.json
    base_templete_text_frame_metadata.json
    base_text_bounds.json
    exporter-provenance.json
    inspection.json
    required_fonts.json
  ].freeze

  def test_candidateは凍結predecessorを上書きせず修復済み新versionへ固定する
    manifest = read_json(CANDIDATE.join("manifest.json"))
    provenance = read_json(CANDIDATE.join("provenance.json"))
    candidate_sha256 = sha256(CANDIDATE.join("base_templete.ai"))

    assert_equal "gracevista-2", manifest.fetch("templateId")
    assert_equal VERSION, manifest.fetch("version")
    assert_equal PREDECESSOR_SHA256, provenance.dig("frozenInput", "sha256")
    refute_equal PREDECESSOR_SHA256, candidate_sha256
    assert_equal candidate_sha256, manifest.dig("files", "base_templete.ai")
    assert_equal candidate_sha256, provenance.dig("sourceCandidate", "sha256")
    assert_equal "repaired_and_reopened", provenance.dig("sourceCandidate", "status")
    assert_equal RUNTIME_COMMIT, manifest.fetch("runtimeCommit")
    assert_equal false, manifest.fetch("releaseReady")
    assert_equal false, manifest.fetch("releaseEligibility")
    assert_equal false, manifest.fetch("activationPerformed")
  end

  def test_bus_access_v1はstrict_profileの明示opt_inとしてenabledである
    contract = read_json(CANDIDATE.join("canonical_render_contract.json"))
    policy = read_json(CANDIDATE.join("text_layout_policy.config.json"))
    bus = contract.dig("templateExtensions", "bus_access_v1")

    assert_equal 18, contract.fetch("canonicalLogicalFields").length
    assert_equal PHYSICAL_TARGETS,
      contract.dig("physicalRenderTargets", "textFrames")
    assert_equal "non_rendered_control",
      contract.dig("canonicalBindings", "walking_time", "kind")
    assert_equal "omit",
      contract.dig("canonicalBindings", "walking_time", "renderBehavior")
    assert_equal "enabled", bus.fetch("status")
    assert_equal "all_or_none", bus.fetch("inputPolicy")
    assert_equal BUS_FIELDS, bus.fetch("logicalFields")
    assert_equal BUS_FIELDS.sort, bus.fetch("bindings").keys.sort
    assert_equal "AREATEXT", policy.dig("items", "bus_stop_quoted", "textType")
    assert_equal 3, policy.dig("items", "bus_stop_quoted", "maxLines")
    assert_equal true, policy.dig("items", "bus_stop_quoted", "allowWrap")
    BUS_FIELDS.each do |field|
      assert_equal false, policy.dig("items", field, "reuseSourceFrame")
      assert_equal false,
        policy.dig("items", field, "preserveSourceFramePlacement")
    end
  end

  def test_source_bundleは宣言hashが一致し派生物とGate証跡を混在させない
    manifest = read_json(CANDIDATE.join("manifest.json"))
    declared = manifest.fetch("files").merge(manifest.fetch("sidecarFiles"))

    declared.each do |relative_path, expected_sha256|
      path = CANDIDATE.join(relative_path)
      assert path.file?, relative_path
      assert_equal expected_sha256, sha256(path), relative_path
    end
    DERIVED_FILES.each do |relative_path|
      refute CANDIDATE.join(relative_path).exist?, relative_path
    end
    refute CANDIDATE.join("evidence").exist?
  end

  def test_repair_contractはimmutable_chainと最小修正を記録する
    repair = read_json(CANDIDATE.join("source_repair_contract.json"))

    assert_equal "executed_and_reopened", repair.fetch("status")
    assert_equal PREDECESSOR_SHA256, repair.fetch("frozenInputAiSha256")
    assert_equal 6, repair.fetch("repairChain").length
    assert_equal %w[
      2026.07.29.2
      2026.07.29.3
      2026.07.29.4
      2026.07.29.5
      2026.07.29.6
      2026.07.29.7
    ],
      repair.fetch("repairChain").map { |entry| entry.fetch("version") }
    assert_equal sha256(CANDIDATE.join("base_templete.ai")),
      repair.fetch("outputAiSha256")
    assert_equal "AREATEXT",
      repair.dig("textPolicyChanges", "bus_stop_quoted", "textType")
    assert_equal 12, repair.dig("mustPreserve", "equipmentComponents")
    assert_equal 28, repair.dig("mustPreserve", "equipmentNamedSlots")
    assert_equal false, repair.fetch("releaseReady")
  end

  def test_bus_access_logical_boundsは左右columnで互いに重ならない
    repair = read_json(CANDIDATE.join("source_repair_contract.json"))
    stop = repair.dig("textPolicyChanges", "bus_stop_quoted", "logicalBoundsPt")
    ride = repair.dig(
      "textPolicyChanges", "bus_ride_time_display", "logicalBoundsPt"
    )
    walk = repair.dig(
      "textPolicyChanges", "bus_stop_walking_time", "logicalBoundsPt"
    )

    assert_equal stop.fetch("right"), ride.fetch("left")
    assert_equal stop.fetch("right"), walk.fetch("left")
    assert_operator ride.fetch("bottom"), :>=, walk.fetch("top")
  end

  private

  def read_json(path)
    JSON.parse(path.read)
  end

  def sha256(path)
    Digest::SHA256.file(path).hexdigest
  end
end
