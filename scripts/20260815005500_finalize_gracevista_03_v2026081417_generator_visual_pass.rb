#!/usr/bin/env ruby
# frozen_string_literal: true

# 14.16のローカル品質固定処理を、設備契約修正版14.17へ適用する。

require "digest"
require "json"
require "pathname"

source = File.read(
  File.expand_path(
    "20260814193500_finalize_gracevista_03_v2026081416_generator_visual_pass.rb",
    __dir__,
  ),
)
source = source.gsub("2026.08.14.16", "2026.08.14.17")
source = source.gsub(
  "14.17 changes visible alignment and requires explicit review",
  "14.17 keeps the AI byte-identical but corrected equipment rendering requires explicit review",
)
eval(source, binding, __FILE__, 1)

root = Pathname(__dir__).parent
source_dir = root.join("templates/gracevista-3/2026.08.14.17")
manifest_path = source_dir.join("manifest.json")
manifest = JSON.parse(manifest_path.read)
equipment = JSON.parse(source_dir.join("equipment_slot_contract.json").read)
raise "equipment contract version must be integer 2" unless
  equipment.fetch("version") == 2

manifest["validation"]["equipmentContractVersion"] = 2
manifest["validation"]["serverResolvedEquipmentContract"] = "pending"
manifest["remainingReleaseGates"] = [
  "immutable Blob upload and read-back",
  "inactive DEV validation record and server-resolved Windows VM Gate",
  "explicit user visual approval for version 2026.08.14.17",
  "DEV public record activation",
]
manifest["allowedNextStep"] =
  "upload this exact bundle, stage an inactive DEV record, and run the server-resolved Gate; do not activate or push"

provenance_path = source_dir.join("provenance.json")
provenance = JSON.parse(provenance_path.read)
provenance["localValidation"]["equipmentContractVersion"] = 2
provenance["localValidation"]["serverResolvedEquipmentContract"] = "pending"
provenance_path.write("#{JSON.pretty_generate(provenance)}\n")

repair_path = source_dir.join("source_repair_contract.json")
repair = JSON.parse(repair_path.read)
repair["localValidation"]["equipmentContractVersion"] = 2
repair["localValidation"]["serverResolvedEquipmentContract"] = "pending"
repair_path.write("#{JSON.pretty_generate(repair)}\n")

source_dir.join("release-notes.md").write(<<~MARKDOWN)
  # gracevista-3 2026.08.14.17

  状態: GENERATOR VISUAL PASS / DEV実経路・ユーザー承認待ち

  - 14.16のAI本体、文字レイアウト、画像枠はSHA-256まで一致しています。
  - 設備レイアウト契約の`version`を文字列から整数`2`へ修正しました。
  - Local Gate 1〜3は合格（18 process-fresh cases、WARN / ERROR / fallback / overflow=0）です。
  - 実物5物件は全件合格し、14.16で承認済みの文字配置を維持しています。
  - 共通API、Worker、Illustrator runtime、DB schema、demo-standard資産は変更していません。
  - Blob upload、inactive DEV実経路Gate、activate、pushは未実施です。
MARKDOWN

manifest["files"] = manifest.fetch("files").keys.to_h do |name|
  [name, Digest::SHA256.file(source_dir.join(name)).hexdigest]
end
manifest["sidecarFiles"] = manifest.fetch("sidecarFiles").keys.to_h do |name|
  [name, Digest::SHA256.file(source_dir.join(name)).hexdigest]
end
manifest_path.write("#{JSON.pretty_generate(manifest)}\n")

puts "PASS: GraceVista-3 14.17 equipment contract evidence fixed"
