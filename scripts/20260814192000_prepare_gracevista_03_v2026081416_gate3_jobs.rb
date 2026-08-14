#!/usr/bin/env ruby
# frozen_string_literal: true

# 14.8 Gate 3入力matrixを14.16の外部設備部品契約へ適合させる。

source = File.read(
  File.expand_path("20260814032000_prepare_gracevista_03_v202608148_gate3_jobs.rb", __dir__),
)
source = source.gsub('VERSION = "2026.08.14.8"', 'VERSION = "2026.08.14.16"')
source = source.gsub(
  'AI_SHA = "057f318781e07532e978e2f415305c72d35c274123163dd6bff3ec6be3a7bbf1"',
  'AI_SHA = "ec63bc4335927b9188cdd5875204483dafd0abd135457a2d1b4a0144bbaa3955"',
)
source = source.gsub(
  'RUNTIME_JSX_SHA = "cdda47442f9076e38bb553db4513c5b2523a7db55526ac752e8112865cbaac02"',
  'RUNTIME_JSX_SHA = "cbdd38c7540c89aa6c42f157bfba67080f69357bdd5cadbd9572fee8ff8a4847"',
)
source = source.sub(
  "ROOT = Pathname(__dir__).parent",
  "ROOT = Pathname(#{File.expand_path('..', __dir__).inspect})",
)
source = source.sub(
  '  "equipment-unknown" => {',
  <<~'RUBY'.chomp
      "room-name-long" => {
        text: "room-name-single-column-チサンマンション一乗寺",
        equipment: [],
        media: false,
      },
      "selling-points-long" => {
        text: "normal-renovation",
        display_overrides: {
          "point1" => "・対面キッチン　・2021年4月大規模修繕工事実施　・全居室収納有り",
        },
        equipment: [],
        media: false,
      },
      "equipment-unknown" => {
  RUBY
)
source = source.sub(
  "  life_information_name\n  route_display\n",
  "  life_information_name\n  route_display\n  point1\n",
)
source = source.gsub(
  /  "equipment-unknown" => \{\n    text: "normal-renovation",\n    equipment: %w\[unknown_component\],\n    media: false,\n    expected_error: "equipment_embedded_unknown_component",\n  \},\n/,
  "",
)
source = source.sub(
  /def equipment_meta\(contract\).*?^end\n/m,
  <<~'RUBY'
    def equipment_meta(contract)
      components = {}
      groups = {}
      label_ids = {
        "new_exchange" => "new_exchange_label",
        "new_replace" => "new_replace_label",
        "other" => "other_label",
      }
      labels = {
        "new_exchange" => "新規交換",
        "new_replace" => "新規貼替",
        "other" => "その他",
      }
      assets = contract.fetch("componentAssets")
      layout_profile = Marshal.load(Marshal.dump(contract))
      layout_profile["version"] = 2
      contract.fetch("groups").each do |group|
        group_id = group.fetch("key")
        label_id = label_ids.fetch(group_id)
        item_ids = group.fetch("orderedItemComponentIds")
        groups[group_id] = {
          "label" => labels.fetch(group_id),
          "labelId" => label_id,
          "orderedItemComponentIds" => item_ids,
        }
        components[label_id] = {
          "kind" => "label",
          "group" => group_id,
          "order" => 0,
          "blobKey" => assets.fetch(label_id),
        }
        item_ids.each_with_index do |component_id, index|
          components[component_id] = {
            "kind" => "item",
            "group" => group_id,
            "order" => (index + 1) * 10,
            "blobKey" => assets.fetch(component_id),
          }
        end
      end
      {
        "version" => 2,
        "groups" => groups,
        "components" => components,
        "layoutProfile" => layout_profile,
      }
    end
  RUBY
)
source = source.sub(
  '  adjusted["equipmentIconMeta"] = equipment_icon_meta',
  <<~'RUBY'.chomp
      adjusted["equipmentIconMeta"] = equipment_icon_meta
      adjusted["equipmentIconLayoutProfile"] = equipment_icon_meta.fetch("layoutProfile")
  RUBY
)
source = source.sub(
  '  FileUtils.cp(RUNTIME_JSX, case_dir.join("inject_content_to_final_output.jsx"))',
  <<~'RUBY'.chomp
      FileUtils.cp(RUNTIME_JSX, case_dir.join("inject_content_to_final_output.jsx"))
      equipment_input_dir = input_dir.join("equipmentIcons")
      FileUtils.mkdir_p(equipment_input_dir)
      equipment_contract.fetch("componentAssets").each_key do |component_id|
        FileUtils.cp(
          SOURCE_DIR.join("equipment-icons", "#{component_id}.ai"),
          equipment_input_dir.join("#{component_id}.ai"),
          preserve: true,
        )
      end
  RUBY
)
eval(source, binding, __FILE__, 1)
