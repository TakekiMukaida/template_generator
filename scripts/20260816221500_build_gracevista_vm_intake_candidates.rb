#!/usr/bin/env ruby
# frozen_string_literal: true

require "digest"
require "fileutils"
require "json"
require "optparse"
require "open3"
require "pathname"
require_relative "../lib/gracevista_source_parity"

ROOT = Pathname(__dir__).parent.expand_path
RUNTIME_ROOT = Pathname(
  "/Users/takekimukaida/.codex/worktrees/gracevista-source-parity-runtime-20260816",
)
VERSION = "2026.08.16.2"
PREVIOUS_VERSION = "2026.08.16.1"
TEMPLATE_NUMBERS = [2, 4, 5, 6, 7, 8].freeze
EXPECTED_RUNTIME_COMMIT = "0deefed0cfe6cb0dd2308998012f1e18d146cfde"
RUNTIME_JSX = RUNTIME_ROOT.join(
  "packages/backend/illustrator/dist/inject_content_to_final_output.jsx",
)
CANONICAL_ADAPTER = RUNTIME_ROOT.join(
  "packages/backend/api/app/services/illustrator_jobs.py",
)
EXPORTER = RUNTIME_ROOT.join(
  "scripts/vm_test/exporters/named-contract-v2/export_text_bounds.jsx",
)
EXPORTER_PROFILE = RUNTIME_ROOT.join(
  "scripts/vm_test/exporters/named-contract-v2/profile.json",
)

REPAIRS = {
  2 => [
    "bus_access_v1を既存runtimeの正式なall-or-none extensionとして宣言",
  ],
  4 => [
    "バス3枠をbus_access_v1のexact target名へ変更",
    "生活情報1枠をlife_information_single_frame_v1へ移行",
    "未対応のテンプレート独自derived operationを除去",
  ],
  5 => [
    "バス3枠をbus_access_v1のexact target名へ変更",
    "4件目ポイントをpoint_projection_v1へ移行",
    "未対応のテンプレート独自derived operationを除去",
  ],
  6 => [
    "4件目ポイントをpoint_projection_v1へ移行",
    "未対応のテンプレート独自derived operationを除去",
  ],
  7 => [
    "生活情報1枠をlife_information_single_frame_v1へ移行",
    "追加ポイント枠をpoint_projection_v1へ移行",
    "未対応のテンプレート独自derived operationを除去",
  ],
  8 => [
    "第2徒歩アクセスをsecondary_walk_access_v1へ移行",
    "アクセス吹き出しをaccess_summary_v1へ移行",
    "追加ポイント枠をpoint_projection_v1へ移行",
    "固定文字の駅を動的targetから除外",
    "固定文字の駅を固定前景文字_背景保護レイヤーへ移動",
    "未対応のテンプレート独自derived operationを除去",
  ],
}.freeze

def read_json(path)
  JSON.parse(path.read)
end

def write_json(path, payload)
  path.write("#{JSON.pretty_generate(payload)}\n")
end

def sha256(path)
  Digest::SHA256.file(path).hexdigest
end

def runtime_identity
  commit, commit_error, commit_status = Open3.capture3(
    "git", "-C", RUNTIME_ROOT.to_s, "rev-parse", "HEAD",
  )
  raise "cannot resolve runtime commit: #{commit_error}" unless commit_status.success?
  status, status_error, status_status = Open3.capture3(
    "git", "-C", RUNTIME_ROOT.to_s, "status", "--porcelain",
  )
  raise "cannot inspect runtime worktree: #{status_error}" unless status_status.success?
  raise "runtime worktree is dirty" unless status.empty?
  unless commit.strip == EXPECTED_RUNTIME_COMMIT
    raise "runtime commit changed: expected #{EXPECTED_RUNTIME_COMMIT}, got #{commit.strip}"
  end

  profile = read_json(EXPORTER_PROFILE)
  exporter_sha = sha256(EXPORTER)
  unless profile.fetch("sourceSha256") == exporter_sha
    raise "named-contract-v2 exporter descriptor does not match its source"
  end
  {
    "runtimeCommit" => commit.strip,
    "illustratorJsxSha256" => sha256(RUNTIME_JSX),
    "canonicalAdapterSha256" => sha256(CANONICAL_ADAPTER),
    "exporterProfile" => "named-contract-v2",
    "exporterSha256" => exporter_sha,
  }
end

def deep_rename(value, names)
  case value
  when Hash
    value.each_with_object({}) do |(key, child), renamed|
      renamed[names.fetch(key, key)] = deep_rename(child, names)
    end
  when Array
    value.map { |child| deep_rename(child, names) }
  when String
    names.fetch(value, value)
  else
    value
  end
end

def exact_text_binding(name, extra = {})
  {
    "kind" => "text_frame",
    "textFrame" => name,
    "bounds" => name,
  }.merge(extra)
end

def bus_extension
  fields = %w[
    bus_ride_time_display
    bus_stop_quoted
    bus_stop_walking_time
  ]
  {
    "status" => "enabled",
    "inputPolicy" => "all_or_none",
    "logicalFields" => fields,
    "bindings" => fields.to_h { |field| [field, exact_text_binding(field)] },
  }
end

def life_information_extension(maximum_rows)
  field = "life_information_full"
  {
    "status" => "enabled",
    "inputPolicy" => "bounded_rows",
    "maxRowCount" => maximum_rows,
    "rowFormat" => "stacked",
    "logicalFields" => [field],
    "bindings" => {field => exact_text_binding(field)},
  }
end

def point_projection_extension(maximum_count:, projections:)
  fields = projections.keys
  bindings = projections.to_h do |field, projection|
    [
      field,
      exact_text_binding(
        field,
        "sourceSortOrders" => projection.fetch(:source_sort_orders),
        "format" => projection.fetch(:format),
      ),
    ]
  end
  {
    "status" => "enabled",
    "inputPolicy" => "ordered_contiguous",
    "maxPointCount" => maximum_count,
    "logicalFields" => fields,
    "bindings" => bindings,
  }
end

def secondary_walk_extension(sort_order)
  fields = %w[
    secondary_route_display
    secondary_station_name
    secondary_walking_time
  ]
  {
    "status" => "enabled",
    "inputPolicy" => "exact_sort_order_optional",
    "sourceSortOrder" => sort_order,
    "logicalFields" => fields,
    "bindings" => fields.to_h { |field| [field, exact_text_binding(field)] },
  }
end

def access_summary_extension(sort_order)
  field = "access_summary_bubble"
  {
    "status" => "enabled",
    "inputPolicy" => "exact_sort_order_optional",
    "sourceSortOrder" => sort_order,
    "logicalFields" => [field],
    "bindings" => {field => exact_text_binding(field)},
  }
end

def delete_display_normalizations!(policy, *names)
  names.each do |name|
    item = policy.fetch("items", {})[name]
    item.delete("displayValueNormalization") if item.is_a?(Hash)
  end
end

def set_non_rendered_control!(canonical, name, consumed_by)
  canonical.fetch("canonicalBindings")[name] = {
    "kind" => "non_rendered_control",
    "consumedBy" => consumed_by,
    "renderBehavior" => "omit",
  }
end

def remove_derived_targets!(canonical, name)
  binding = canonical.fetch("canonicalBindings")[name]
  return unless binding.is_a?(Hash)

  binding.delete("derivedTarget")
  binding.delete("derivedTargets")
end

def repair_contract(number, canonical, policy)
  extensions = canonical["templateExtensions"] ||= {}
  derived = canonical.fetch("derivedBindings")
  case number
  when 2
    extensions["bus_access_v1"] = bus_extension
  when 4
    names = {
      "primary_access_time" => "bus_ride_time_display",
      "secondary_station_name" => "bus_stop_quoted",
      "secondary_walking_time" => "bus_stop_walking_time",
    }
    canonical = deep_rename(canonical, names)
    policy = deep_rename(policy, names)
    derived = canonical.fetch("derivedBindings")
    %w[
      bus_ride_time_display
      bus_stop_quoted
      bus_stop_walking_time
      life_information_full
    ].each { |name| derived.delete(name) }
    extensions = canonical["templateExtensions"] ||= {}
    extensions["bus_access_v1"] = bus_extension
    extensions["life_information_single_frame_v1"] = life_information_extension(4)
    set_non_rendered_control!(canonical, "walking_time", "bus_access_v1")
    delete_display_normalizations!(
      policy,
      "bus_ride_time_display",
      "bus_stop_quoted",
      "bus_stop_walking_time",
      "life_information_full",
    )
  when 5
    names = {
      "primary_access_time" => "bus_ride_time_display",
      "secondary_station_name" => "bus_stop_quoted",
      "secondary_walking_time" => "bus_stop_walking_time",
    }
    canonical = deep_rename(canonical, names)
    policy = deep_rename(policy, names)
    derived = canonical.fetch("derivedBindings")
    %w[
      bus_ride_time_display
      bus_stop_quoted
      bus_stop_walking_time
      point3
      extra_point
    ].each { |name| derived.delete(name) }
    extensions = canonical["templateExtensions"] ||= {}
    extensions["bus_access_v1"] = bus_extension
    extensions["point_projection_v1"] = point_projection_extension(
      maximum_count: 4,
      projections: {
        "extra_point" => {source_sort_orders: [3], format: "plain"},
      },
    )
    set_non_rendered_control!(canonical, "walking_time", "bus_access_v1")
    canonical.fetch("canonicalBindings")["point3"] = exact_text_binding("point3")
    delete_display_normalizations!(
      policy,
      "bus_ride_time_display",
      "bus_stop_quoted",
      "bus_stop_walking_time",
      "point3",
      "extra_point",
    )
  when 6
    derived.delete("extra_point")
    extensions["point_projection_v1"] = point_projection_extension(
      maximum_count: 4,
      projections: {
        "extra_point" => {source_sort_orders: [3], format: "plain"},
      },
    )
    remove_derived_targets!(canonical, "point3")
  when 7
    derived.delete("life_information_full")
    derived.delete("feature_points_full")
    extensions["life_information_single_frame_v1"] = life_information_extension(5)
    extensions["point_projection_v1"] = point_projection_extension(
      maximum_count: 5,
      projections: {
        "feature_points_full" => {
          source_sort_orders: [3, 4],
          format: "bullet_lines",
        },
      },
    )
    remove_derived_targets!(canonical, "point3")
  when 8
    %w[
      secondary_route_display
      secondary_walking_time
      secondary_station_name
      access_summary_bubble
      feature_points_full
    ].each { |name| derived.delete(name) }
    extensions["secondary_walk_access_v1"] = secondary_walk_extension(1)
    extensions["access_summary_v1"] = access_summary_extension(0)
    extensions["point_projection_v1"] = point_projection_extension(
      maximum_count: 4,
      projections: {
        "feature_points_full" => {
          source_sort_orders: [2, 3],
          format: "bullet_lines",
        },
      },
    )
    remove_derived_targets!(canonical, "walking_time")
    remove_derived_targets!(canonical, "line")
    remove_derived_targets!(canonical, "railway")
    binding = canonical.fetch("canonicalBindings")["point3"]
    binding.delete("derivedTarget") if binding.is_a?(Hash)
    binding.delete("derivedTargets") if binding.is_a?(Hash)
    binding["consumedBy"] = "point_projection_v1" if binding.is_a?(Hash)

    physical = canonical.dig("physicalRenderTargets", "textFrames")
    physical.delete("secondary_station_suffix")
    layers = canonical["physicalTextLayersByName"]
    layers.delete("secondary_station_suffix") if layers.is_a?(Hash)
    fixed = canonical.dig("physicalRenderTargets", "fixedDecorations")
    fixed.map! do |name|
      name == "secondary_station_suffix" ? "secondary_station_suffix_fixed" : name
    end
    canonical["fixedLiveTextProtection"] = {
      "layer" => "固定前景文字_背景保護",
      "runtimeProtectionMarker" => "背景",
      "mustRemainLiveText" => true,
      "items" => [
        {
          "name" => "secondary_station_suffix_fixed",
          "contents" => "駅",
          "sourceStyle" => "KozMinPr6N-Medium",
        },
      ],
    }
    policy.fetch("items").delete("secondary_station_suffix")
  else
    raise "unsupported template number: #{number}"
  end

  canonical["sourceMode"] = [
    canonical.fetch("sourceMode"),
    "template_extensions_v1",
  ].join("+") unless canonical.fetch("sourceMode").include?("template_extensions_v1")
  [canonical, policy]
end

def refresh_manifest_hashes(directory, manifest)
  %w[files sidecarFiles].each do |section|
    files = manifest.fetch(section)
    files.keys.each do |filename|
      files[filename] = sha256(directory.join(filename))
    end
  end
end

def prepare_manifest(number, directory, manifest, canonical, equipment, identity)
  physical_count = canonical.dig("physicalRenderTargets", "textFrames").length
  manifest.fetch("contract")["physicalNamedTextFrames"] = physical_count
  manifest["sourceCommit"] = nil
  manifest["sourceCommitPending"] = true
  manifest["capabilities"] = {
    "runtimeProfile" => GracevistaSourceParity::STRICT_NAMED_RUNTIME_PROFILE,
    "canonicalLogicalFields" => canonical.fetch("canonicalLogicalFields").length,
    "physicalTextFrames" => physical_count,
    "photoSlots" => canonical.dig("photoSlots", "count"),
    "plan" => canonical.dig("plan", "enabled") == true,
    "dynamicEquipment" => canonical.dig("dynamicEquipment", "enabled") == true,
    "supportedEquipmentItems" => equipment.dig("commonApi", "supportedItemIds").length,
    "templateExtensions" => canonical.fetch("templateExtensions", {}).keys,
  }
  manifest["runtimeCommit"] = identity.fetch("runtimeCommit")
  manifest["illustratorJsxSha256"] = identity.fetch("illustratorJsxSha256")
  manifest["canonicalAdapterSha256"] = identity.fetch("canonicalAdapterSha256")
  manifest["exporterProfile"] = identity.fetch("exporterProfile")
  manifest["exporterSha256"] = identity.fetch("exporterSha256")
  manifest["releaseEligibility"] = false
  manifest["releaseReady"] = false
  manifest["releaseApproved"] = false
  manifest["userVisualReviewApproved"] = false
  manifest["activationPerformed"] = false
  manifest["uploaded"] = false
  manifest["vmValidationStatus"] = "pending"
  manifest["devValidationStatus"] = "source_candidate"
  manifest["releaseState"] = "SOURCE_CANDIDATE_VM_PENDING"
  manifest["validation"] = {
    "manifestContract" => "pending_source_commit",
    "staticIllustratorAudit" => "pending",
    "canonicalContractAudit" => "pass",
    "sameContentVisual300Dpi" => "pending",
    "warnings" => 0,
    "errors" => 0,
    "fallbacks" => 0,
    "windowsDevVm" => "pending",
    "vmFontEvidence" => "pending",
    "userVisualReview" => "pending",
  }
  manifest["knownGateFailures"] = [
    "sourceCommit pinning is pending",
    "named-contract source build on the DEV VM is pending",
    "API/Worker/Illustrator DEV VM E2E and VM font evidence are pending",
    "same-version user visual approval is pending",
  ]
  manifest["allowedNextStep"] =
    "complete FND-02, FND-03, FND-04, QA-03, H1/H2, FRZ-01, blind holdout, and QA-05 before VM staging"
  refresh_manifest_hashes(directory, manifest)
  manifest
end

def prepare_provenance(number, provenance, identity)
  provenance["version"] = VERSION
  provenance.fetch("conversion")["repairs"] = (
    Array(provenance.dig("conversion", "repairs")) + REPAIRS.fetch(number)
  ).uniq
  provenance.fetch("conversion").delete("remainingRuntimeContractFailures")
  provenance["generatorSource"] = {
    "sourceCommit" => nil,
    "sourceCommitPending" => true,
    "pinningProcedure" =>
      "pin the immutable AI and source sidecars first, then update manifest.json only",
  }
  provenance["runtimeEvidence"] = {
    "residentialFlyerCommit" => identity.fetch("runtimeCommit"),
    "illustratorJsxSha256" => identity.fetch("illustratorJsxSha256"),
    "canonicalAdapterSha256" => identity.fetch("canonicalAdapterSha256"),
    "exporterProfile" => identity.fetch("exporterProfile"),
    "exporterSha256" => identity.fetch("exporterSha256"),
    "supportedDerivedOperations" => GracevistaSourceParity::SUPPORTED_DERIVED_OPERATIONS,
  }
  provenance["releaseEligible"] = false
  provenance["notes"] = [
    "This successor keeps the predecessor artwork and changes only exact target identity or source-authored contracts required by the checked-in runtime.",
    "No common API, Worker, Illustrator runtime, schema, upload, database, or activation change was performed.",
    "DEV VM build, API/Worker/Illustrator E2E, VM font evidence, and same-version user approval remain pending.",
  ]
  provenance
end

def build_candidates(identity)
  TEMPLATE_NUMBERS.each do |number|
    source = ROOT.join("templates", "gracevista-#{number}", PREVIOUS_VERSION)
    destination = ROOT.join("templates", "gracevista-#{number}", VERSION)
    GracevistaSourceParity.build_successor_bundle(
      source_directory: source,
      destination_directory: destination,
      version: VERSION,
      repairs: REPAIRS.fetch(number),
    )

    canonical_path = destination.join("canonical_render_contract.json")
    policy_path = destination.join("text_layout_policy.config.json")
    manifest_path = destination.join("manifest.json")
    provenance_path = destination.join("provenance.json")
    equipment_path = destination.join("equipment_slot_contract.json")
    canonical, policy = repair_contract(
      number,
      read_json(canonical_path),
      read_json(policy_path),
    )
    write_json(canonical_path, canonical)
    write_json(policy_path, policy)
    write_json(provenance_path, prepare_provenance(number, read_json(provenance_path), identity))

    release_notes = <<~MARKDOWN
      # gracevista-#{number} #{VERSION}

      状態: SOURCE CANDIDATE / VM PENDING / RELEASE BLOCKED

      #{REPAIRS.fetch(number).map { |repair| "- #{repair}" }.join("\n")}
      - checked-in runtime `#{identity.fetch("runtimeCommit")}` の正式contractだけを使用します。
      - ローカルGate 1・300dpi同一内容検証・sourceCommit固定後にDEV VMへ投入できます。
      - VM E2E、VMフォント証跡、ユーザー目視承認が未完了のため公開不可です。
    MARKDOWN
    destination.join("release-notes.md").write(release_notes)

    manifest = prepare_manifest(
      number,
      destination,
      read_json(manifest_path),
      canonical,
      read_json(equipment_path),
      identity,
    )
    write_json(manifest_path, manifest)
  end
end

def finalize_candidates(identity, validated: false)
  TEMPLATE_NUMBERS.each do |number|
    directory = ROOT.join("templates", "gracevista-#{number}", VERSION)
    canonical_path = directory.join("canonical_render_contract.json")
    policy_path = directory.join("text_layout_policy.config.json")
    canonical, policy = repair_contract(
      number,
      read_json(canonical_path),
      read_json(policy_path),
    )
    write_json(canonical_path, canonical)
    write_json(policy_path, policy)
    provenance_path = directory.join("provenance.json")
    provenance = read_json(provenance_path)
    provenance.fetch("conversion")["repairs"] = (
      Array(provenance.dig("conversion", "repairs")) + REPAIRS.fetch(number)
    ).uniq
    provenance.fetch("conversion")["resultBaseAiSha256"] = sha256(
      directory.join("base_templete.ai"),
    )
    if validated
      provenance["notes"] = [
        "The final-SHA audit copy passed local Gate 0/1 checks, including static structure, embedded equipment, fonts, embedded PDF, and runtime-like clean PDF inspection.",
        "The identity/source-reference render matched the embedded PDF-compatible page at 300dpi with AE=0 and zero WARN, ERROR, fallback, missing, duplicate, cleanup failure, or overflow events.",
        "Identity/source-reference evidence does not prove resolver generalization, alternate-property fit, calibration, or blind-holdout quality.",
        "The source AI SHA-256 stayed unchanged during diagnostics and Illustrator had zero open documents before and after each run.",
        "No common API, Worker, Illustrator runtime, schema, upload, database, or activation change was performed.",
        "FND-02, FND-03, FND-04, QA-03 calibration, formal H1/H2 review, FRZ-01, blind holdout, QA-05, DEV VM E2E, VM font evidence, and same-version user approval remain pending.",
      ]
    end
    write_json(provenance_path, provenance)

    if validated
      release_notes = directory.join("release-notes.md").read
        .sub(
          "状態: SOURCE CANDIDATE / VM PENDING / RELEASE BLOCKED",
          "状態: IDENTITY PASS / CALIBRATION PENDING / VM PENDING / RELEASE BLOCKED",
        )
        .sub(
          "- ローカルGate 1・300dpi同一内容検証・sourceCommit固定後にDEV VMへ投入できます。",
          "- 最終AI SHAのGate 0/1とidentity/source-reference（300dpi、AE=0）は合格済みです。",
        )
        .sub(
          "- VM E2E、VMフォント証跡、ユーザー目視承認が未完了のため公開不可です。",
          "- FND-02→FND-03→FND-04→QA-03→H1/H2→FRZ-01→blind/QA-05が未完了のため、VM投入・公開は不可です。",
        )
      if number == 8 && !release_notes.include?("固定前景文字_背景保護レイヤーへ移動")
        release_notes = release_notes.sub(
          "- 固定文字の駅を動的targetから除外\n",
          "- 固定文字の駅を動的targetから除外\n- 固定文字の駅を固定前景文字_背景保護レイヤーへ移動\n",
        )
      end
      directory.join("release-notes.md").write(release_notes)
    end

    manifest_path = directory.join("manifest.json")
    manifest = read_json(manifest_path)
    manifest.fetch("contract")["physicalNamedTextFrames"] =
      canonical.dig("physicalRenderTargets", "textFrames").length
    manifest["runtimeCommit"] = identity.fetch("runtimeCommit")
    manifest["illustratorJsxSha256"] = identity.fetch("illustratorJsxSha256")
    manifest["canonicalAdapterSha256"] = identity.fetch("canonicalAdapterSha256")
    manifest["exporterSha256"] = identity.fetch("exporterSha256")
    if validated
      manifest["lastPassedGate"] = "IDENTITY_PASS"
      manifest["releaseState"] = "IDENTITY_PASS_CALIBRATION_PENDING_VM_PENDING"
      manifest["devValidationStatus"] = "identity_pass_calibration_pending"
      manifest.fetch("validation").merge!(
        "staticIllustratorAudit" => "pass",
        "canonicalContractAudit" => "pass",
        "sameContentVisual300Dpi" => "pass_ae_0_identity_source_reference_only",
        "canonicalResolverFixtures" => "pending_fnd_02",
        "physicalDisplayContractMatrix" => "pending_fnd_03",
        "knownDisplayDifferenceRegression" => "pending_fnd_04",
        "calibration" => "pending_qa_03",
        "formalVisualReview" => "pending_h1_h2",
        "freeze" => "pending_frz_01",
        "blindHoldout" => "pending",
        "qa05" => "pending",
        "warnings" => 0,
        "errors" => 0,
        "fallbacks" => 0,
      )
      manifest["knownGateFailures"] = [
        "sourceCommit and immutable bundle SHA pinning are pending",
        "FND-02 actual resolver canonical fixtures are pending",
        "FND-03 physical TextFrame display-contract matrix is pending",
        "FND-04 known display-difference failing regressions are pending",
        "QA-03 calibration, boundary/negative, short/normal/long, media/equipment/empty/repeat-cleanup checks are pending",
        "formal H1/H2 visual review is pending",
        "FRZ-01, at least five unused blind holdouts, mask-external diff, fit-summary, and QA-05 are pending",
        "DEV VM build, API/Worker/Illustrator E2E, VM font evidence, and same-version user approval are pending",
      ]
      manifest["allowedNextStep"] =
        "complete FND-02, then FND-03, FND-04, QA-03, H1/H2, FRZ-01, blind holdout, and QA-05 before VM staging"
    end
    refresh_manifest_hashes(directory, manifest)
    write_json(manifest_path, manifest)
  end
end

def pin_source_commit(commit)
  unless commit.match?(/\A[0-9a-f]{40}\z/)
    raise "source commit must be a full 40-character SHA"
  end
  _stdout, stderr, status = Open3.capture3(
    "git", "-C", ROOT.to_s, "cat-file", "-e", "#{commit}^{commit}",
  )
  raise "source commit does not exist: #{stderr}" unless status.success?

  TEMPLATE_NUMBERS.each do |number|
    manifest_path = ROOT.join(
      "templates", "gracevista-#{number}", VERSION, "manifest.json",
    )
    manifest = read_json(manifest_path)
    manifest["sourceCommit"] = commit
    manifest["sourceCommitPending"] = false
    manifest.fetch("validation")["manifestContract"] = "pass"
    manifest["knownGateFailures"] = Array(manifest["knownGateFailures"]).reject do |failure|
      failure.include?("sourceCommit")
    end
    manifest["allowedNextStep"] =
      "copy this SHA-identical source bundle into the versioned DEV VM intake path and run named-contract-v2"
    write_json(manifest_path, manifest)
  end
end

options = {phase: "build", source_commit: nil}
OptionParser.new do |parser|
  parser.on("--phase PHASE") { |value| options[:phase] = value }
  parser.on("--source-commit SHA") { |value| options[:source_commit] = value }
end.parse!

identity = runtime_identity
case options.fetch(:phase)
when "build"
  build_candidates(identity)
when "finalize"
  finalize_candidates(identity)
when "validated"
  finalize_candidates(identity, validated: true)
when "pin"
  source_commit = options[:source_commit]
  raise "--source-commit is required" unless source_commit

  pin_source_commit(source_commit)
else
  raise "unknown phase: #{options.fetch(:phase)}"
end

puts JSON.pretty_generate(
  "schemaVersion" => 1,
  "status" => options.fetch(:phase),
  "version" => VERSION,
  "templates" => TEMPLATE_NUMBERS.map { |number| "gracevista-#{number}" },
  "runtime" => identity,
)
