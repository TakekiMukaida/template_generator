# frozen_string_literal: true

require "digest"
require "json"
require "minitest/autorun"
require "open3"
require "pathname"

class Normal03RoomNameFitSuccessorTest < Minitest::Test
  ROOT = Pathname(__dir__).parent
  PREDECESSOR_VERSION = "2026.07.27.1"
  VERSION = "2026.07.27.2"
  PREDECESSOR = ROOT.join("templates", "normal-03", PREDECESSOR_VERSION)
  CANDIDATE = ROOT.join("templates", "normal-03", VERSION)
  WORK = ROOT.join("work", "normal-03-#{VERSION}-candidate")
  EXPECTED_AI_SHA256 =
    "97eb6cb45eaba8477d06d24be0f6d1a059fc972ebe7638b3bf8b5f896d1f6589"
  EXPECTED_SOURCE_COMMIT = "e78efab1edb7478424287e149458d6ac010b4216"
  EXPECTED_RUNTIME_IDENTITY = {
    "runtimeCommit" => "28f3895fe27e70ae117e91972b9e1ae0efa56ae6",
    "workerBundleSha256" =>
      "04a41be194b1902ce8ee75980a468a7b120d99294b96dfa42c4ea70e2ba89226",
    "illustratorJsxSha256" =>
      "ba51d5f34124b75e822fc4ecc5b05a6f569297fc4b7adcde97ec89c81fff38d8",
    "runnerComSha256" =>
      "0722f1479b3d86e3b87a4bfc17118e5123fe227eec5518613ed3d918cbc0f05a",
  }.freeze
  UNCHANGED_SOURCE_PARITY_FILES = %w[
    base_templete.ai
    canonical_render_contract.json
    cross_platform_text_compensation.json
    equipment-audit.config.json
    equipment-color-audit.config.json
    equipment-fixtures.config.json
    equipment_slot_contract.json
    export-clean-pdf.config.json
    fixed_raster_contract.json
    fixed_text_clearance_contract.json
    gate1.config.json
    image_layer_contract.json
    image_replace.config.json
    property-version-audit.config.json
    property_version_slot_contract.json
    strict-audit.config.json
    thumbnail.jpg
  ].freeze

  def test_candidateは失敗候補を上書きしないimmutable_successorである
    manifest = read_json(CANDIDATE.join("manifest.json"))
    provenance = read_json(CANDIDATE.join("provenance.json"))

    assert_equal VERSION, manifest.fetch("version")
    assert_equal PREDECESSOR_VERSION, provenance.fetch("predecessorVersion")
    assert_equal EXPECTED_AI_SHA256, sha256(CANDIDATE.join("base_templete.ai"))
    assert_equal false, manifest.fetch("releaseReady")
    assert_equal false, manifest.fetch("releaseEligibility")
    assert_equal false, manifest.fetch("activationPerformed")
    assert_equal false, provenance.fetch("commonRuntimeChangedForThisVersion")
  end

  def test_物件名policy以外の元ネタ一致契約を変えない
    UNCHANGED_SOURCE_PARITY_FILES.each do |relative_path|
      assert_equal(
        sha256(PREDECESSOR.join(relative_path)),
        sha256(CANDIDATE.join(relative_path)),
        relative_path,
      )
    end
    predecessor = read_json(
      PREDECESSOR.join("text_layout_policy.config.json"),
    )
    candidate = read_json(CANDIDATE.join("text_layout_policy.config.json"))
    predecessor_room = predecessor.dig("items", "room_name")
    candidate_room = candidate.dig("items", "room_name")

    assert_equal(
      predecessor.except("items"),
      candidate.except("items"),
    )
    assert_equal(
      predecessor.fetch("items").except("room_name"),
      candidate.fetch("items").except("room_name"),
    )
    assert_equal(
      predecessor_room.except("preserveSourceFramePlacement"),
      candidate_room.except("preserveSourceFramePlacement"),
    )
    assert_equal false, candidate_room.fetch("preserveSourceFramePlacement")
    assert_equal 1, candidate_room.fetch("maxLines")
    assert_equal false, candidate_room.fetch("allowWrap")
    assert_equal true, candidate_room.fetch("collapseInputLineBreaks")
  end

  def test_長い実物件名を一行で論理枠内へ収める
    adjusted = read_json(
      WORK.join(
        "local-layout-jobs",
        "chisan-ichijoji-307",
        "output",
        "adjusted_text_bounds.json",
      ),
    )
    room_name = adjusted.dig("items", "room_name")

    assert_equal "チサンマンション一乗寺307号室", room_name.fetch("finalText")
    refute_match(/[\r\n]/, room_name.fetch("finalText"))
    assert_equal 1, room_name.fetch("lineCount")
    assert_equal true, room_name.fetch("fits")
    assert_nil room_name["warning"]
    assert room_name.dig("validation", "overflow").values.all? do |value|
      value.to_f.abs <= 0.001
    end
  end

  def test_実物件2件で指摘6点の修正監査が合格する
    report = read_json(
      WORK.join(
        "evidence",
        "source-parity-recovery",
        "issue-fix-report.json",
      ),
    )

    assert_equal "pass", report.fetch("status")
    assert_equal [], report.fetch("warnings")
    assert_equal [], report.fetch("errors")
    assert_equal [], report.fetch("fallbacks")
    assert_equal [], report.fetch("overflows")
    assert_equal(
      %w[chisan-output eclair-output],
      report.fetch("outputs").keys.sort,
    )
    report.fetch("outputs").each_value do |output|
      assert_equal true, output.fetch("roomNameOneLine")
      assert_equal true, output.fetch("pointBackgroundsSourceParity")
      assert_equal true, output.fetch("roomTypeSourceStyle")
      assert_equal true, output.fetch("roomSizeUnitPresent")
      assert_equal true, output.fetch("salesLabelSourcePixelParity")
      assert_equal true, output.fetch("priceSourceStyle")
      assert_equal true, output.fetch("completionNumericStyle")
    end
  end

  def test_manifestへ同一版のlocal_pass証跡を固定する
    manifest = read_json(CANDIDATE.join("manifest.json"))
    provenance = read_json(CANDIDATE.join("provenance.json"))

    assert_equal "pass", manifest.dig("validation", "localIllustratorFixtures")
    assert_equal "pass", manifest.dig("validation", "gate1StaticIllustratorAudit")
    assert_equal "pass", manifest.dig("validation", "strictIllustratorAudit")
    assert_equal "pass", manifest.dig("validation", "pdfVisualInspection300Dpi")
    assert_equal "pending", manifest.dig("validation", "windowsVmIllustrator")
    assert_equal "pending", manifest.dig("validation", "publicRouteSmoke")
    assert_equal "LOCAL_PASS_VM_PENDING_USER_APPROVAL", manifest.fetch("releaseState")
    assert_equal false, manifest.fetch("releaseReady")
    assert_equal false, manifest.fetch("releaseApproved")
    assert_equal false, manifest.fetch("activationPerformed")

    manifest.fetch("evidenceArtifacts").each_value do |artifact|
      path = ROOT.join(artifact.fetch("path"))
      assert path.file?, path
      assert_equal artifact.fetch("sha256"), sha256(path), path
    end
    assert_equal "pass", provenance.dig("localIllustratorRuntime", "status")
    assert_equal "pass", provenance.dig("visualValidation", "status")
    assert_equal "pass", provenance.dig("staticEvidence", "status")
    assert_equal "pending", provenance.fetch("windowsVmValidation")
    assert_equal false, provenance.fetch("uploaded")
    assert_equal false, provenance.fetch("activated")
  end

  def test_source_commitは候補AIとpolicyを含む実コミットである
    manifest = read_json(CANDIDATE.join("manifest.json"))
    provenance = read_json(CANDIDATE.join("provenance.json"))
    source_commit = manifest.fetch("sourceCommit")

    assert_equal EXPECTED_SOURCE_COMMIT, source_commit
    assert_equal true, provenance.fetch("sourceCommitBacked")
    assert_equal(
      sha256(CANDIDATE.join("provenance.json")),
      sha256_at_commit(
        source_commit,
        "templates/normal-03/#{VERSION}/provenance.json",
      ),
    )
    assert_equal(
      EXPECTED_AI_SHA256,
      lfs_oid_at_commit(
        source_commit,
        "templates/normal-03/#{VERSION}/base_templete.ai",
      ),
    )
    assert_equal(
      sha256(CANDIDATE.join("text_layout_policy.config.json")),
      sha256_at_commit(
        source_commit,
        "templates/normal-03/#{VERSION}/text_layout_policy.config.json",
      ),
    )
    EXPECTED_RUNTIME_IDENTITY.each do |key, value|
      assert_equal value, manifest.fetch(key), key
    end
  end

  private

  def read_json(path)
    JSON.parse(path.read)
  end

  def sha256(path)
    Digest::SHA256.file(path).hexdigest
  end

  def git_show(commit, path)
    output, error, status = Open3.capture3(
      "git",
      "show",
      "#{commit}:#{path}",
      chdir: ROOT.to_s,
    )
    raise error unless status.success?

    output
  end

  def lfs_oid_at_commit(commit, path)
    git_show(commit, path).match(/oid sha256:([0-9a-f]{64})/)[1]
  end

  def sha256_at_commit(commit, path)
    Digest::SHA256.hexdigest(git_show(commit, path))
  end
end
