# frozen_string_literal: true

require "digest"
require "json"
require "minitest/autorun"
require "pathname"

class Gracevista03V2026081417EquipmentContractTest < Minitest::Test
  ROOT = Pathname(__dir__).parent
  VERSION = "2026.08.14.17"
  CANDIDATE = ROOT.join("templates", "gracevista-3", VERSION)
  PREDECESSOR = ROOT.join("templates", "gracevista-3", "2026.08.14.16")

  def test_14_16の誤った契約版番号を後継で整数2へ直す
    predecessor = read_json(PREDECESSOR.join("equipment_slot_contract.json"))
    candidate = read_json(CANDIDATE.join("equipment_slot_contract.json"))

    assert_equal "2026.08.14.16", predecessor.fetch("version")
    assert_instance_of Integer, candidate.fetch("version")
    assert_equal 2, candidate.fetch("version")
  end

  def test_AI本体と文字レイアウトは変えず設備参照だけを14_17へ閉じる
    candidate = read_json(CANDIDATE.join("equipment_slot_contract.json"))

    assert_equal sha256(PREDECESSOR.join("base_templete.ai")),
      sha256(CANDIDATE.join("base_templete.ai"))
    assert_equal 13, candidate.fetch("componentAssets").length
    candidate.fetch("componentAssets").each_value do |blob_key|
      assert_match(
        %r{\Atemplates/gracevista-3/2026\.08\.14\.17/equipment-icons/},
        blob_key,
      )
    end
  end

  def test_契約版番号をリリース版番号で一括置換しない
    manifest = read_json(CANDIDATE.join("manifest.json"))

    assert_equal VERSION, manifest.fetch("version")
    assert_equal false,
      manifest.dig("devReleaseEvidence", "schemaMutationPerformed")
    assert_equal false,
      manifest.dig("devReleaseEvidence", "demoStandardChanged")
  end

  private

  def read_json(path)
    JSON.parse(path.read)
  end

  def sha256(path)
    Digest::SHA256.file(path).hexdigest
  end
end
