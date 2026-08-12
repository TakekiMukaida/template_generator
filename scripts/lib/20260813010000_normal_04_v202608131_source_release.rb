# frozen_string_literal: true

require "digest"
require "fileutils"
require "json"
require "pathname"

# normal-04 2026.08.13.1のsource release identityを定義する。
module Normal04V202608131SourceRelease
  RUNTIME_COMMIT = "5f24908af4e880daa34ef68394162667e2fd3624"
  RUNTIME_JSX_SHA256 =
    "4ae6d51a345d00c3b2abd163cdda3c7885707945b9d7bce20002d0f25878977e"
  EXPORTER_SHA256 =
    "15829b6ef7ea048ecf140bfb28019f63f708495692ad6ab18166d1d4c512932a"
  AUTHORITATIVE_SOURCE_COMMIT = "4b8882e3171a6050ff38544120e239443f535cf7"
  AUTHORITATIVE_SOURCE_AI_SHA256 =
    "4ee7504a1b70669aac0387750eccab376b6b7768caf1ca4c32e64bcb8aff0a1e"
  PRIMARY_FILENAMES = %w[
    base_templete.ai
    text_layout_policy.config.json
    image_replace.config.json
    thumbnail.jpg
  ].freeze
  SIDECAR_FILENAMES = %w[
    canonical_render_contract.json
    equipment_slot_contract.json
    fixed_decoration_contract.json
    gate1.config.json
    property_version_slot_contract.json
    provenance.json
    release-notes.md
  ].freeze
  DERIVED_FILENAMES = %w[
    adjusted_text_bounds.json
    base_templete_text_frame_metadata.json
    base_text_bounds.json
    exporter-provenance.json
    inspection.json
  ].freeze
  PHYSICAL_TEXT_TARGETS = %w[
    property_type
    is_it_done
    completion_date
    price
    room_size
    room_type
    life_information_distance
    life_information_name
    walking_time
    station_name
    route_display
    detail
    point1
    point2_point3_display
    room_name
  ].freeze
  PHOTO_SLOTS = %w[
    img_living
    img_kitchen
    img_bathroom
    img_powderroom
  ].freeze

  module_function

  def config
    deep_copy(
      {
        "templateId" => "normal-04",
        "version" => "2026.08.13.1",
        "sourceVersion" => "2026.07.20.4",
        "runtimeProfile" => "strict-named-contract-v1",
        "exporterProfile" => "named-contract-v2",
      },
    )
  end

  def source_filenames
    (PRIMARY_FILENAMES + SIDECAR_FILENAMES).dup
  end

  def evaluate_source_filenames(filenames)
    actual = filenames.map(&:to_s)
    failures = source_filenames.filter_map do |filename|
      "missing source file: #{filename}" unless actual.include?(filename)
    end
    DERIVED_FILENAMES.each do |filename|
      failures << "derived source file: #{filename}" if actual.include?(filename)
    end
    unexpected = actual - source_filenames - ["manifest.json"]
    unexpected.sort.each { |filename| failures << "unexpected source file: #{filename}" }
    {
      "status" => failures.empty? ? "pass" : "fail",
      "failures" => failures,
    }
  end

  def static_audit_configs
    new_exchange_slots = ["new_exchange.label"] +
      (1..6).map { |index| format("new_exchange.item.%02d", index) } +
      (1..5).flat_map do |count|
        (1..count).map do |index|
          format("new_exchange.layout.%d.item.%02d", count, index)
        end
      end +
      (1..7).map { |index| format("new_exchange.layout.7.item.%02d", index) }
    {
      "strict-audit.config.json" => {
        "inputAi" => "../input/base_templete.ai",
        "outputJson" => "../output/strict-audit.json",
        "layers" => {
          "textBounds" => "__text_bounds_debug__",
          "planBounds" => "__plan_bounds_debug__",
          "text" => "テキスト",
        },
        "canonicalFields" => PHYSICAL_TEXT_TARGETS.dup,
        "textFrameFields" => PHYSICAL_TEXT_TARGETS.dup,
        "vectorField" => "property_version",
        "photoSlots" => PHOTO_SLOTS.dup,
        "plan" => { "name" => "plan", "cleanupLayer" => "図面" },
        "capabilityLayers" => %w[
          __property_version_library__
          __property_version_slots__
          __property_version_output__
          __equipment_library__
          __equipment_slots__
          __equipment_output__
        ],
        "propertyVersion" => { "enabled" => true },
        "equipment" => { "enabled" => true },
      },
      "equipment-audit.config.json" => {
        "inputAi" => "../input/base_templete.ai",
        "outputJson" => "../output/equipment-audit.json",
        "layers" => {
          "library" => "__equipment_library__",
          "slots" => "__equipment_slots__",
          "output" => "__equipment_output__",
        },
        "groupNames" => %w[new_exchange new_replace other],
        "componentsByGroup" => {
          "new_exchange" => %w[
            new_exchange_label system_kitchen unit_bath washstand toilet fittings
            dishwasher pipe_update system_kitchen__layout_7_compact
            unit_bath__layout_7_compact washstand__layout_7_compact
            toilet__layout_7_compact fittings__layout_7_compact
            dishwasher__layout_7_compact pipe_update__layout_7_compact
          ],
          "new_replace" => %w[new_replace_label all_wallpaper flooring],
          "other" => %w[other_label house_cleaning],
        },
        "slotsByGroup" => {
          "new_exchange" => new_exchange_slots,
          "new_replace" => %w[
            new_replace.label new_replace.item.01 new_replace.item.02
            new_replace.layout.1.item.01
          ],
          "other" => %w[other.label other.item.01],
        },
        "expectedOutputItemCount" => 0,
      },
      "property-version-audit.config.json" => {
        "inputAi" => "../input/base_templete.ai",
        "outputJson" => "../output/property-version-audit.json",
        "targetName" => "property_version",
        "layers" => {
          "library" => "__property_version_library__",
          "slots" => "__property_version_slots__",
          "output" => "__property_version_output__",
        },
        "sourceReferenceGroup" => "property_version__source_reference_outline",
        "variants" => {
          "RENOVATION" => "property_version__renovation_outline",
          "REFORM" => "property_version__reform_outline",
        },
        "expectedDirectCompoundPathCounts" => {
          "RENOVATION" => 14,
          "REFORM" => 9,
        },
        "expectedSourceReferenceDirectCompoundPathCount" => 14,
        "slot" => {
          "name" => "property_version.slot",
          "boundsPt" => {
            "left" => 42.143,
            "top" => -39.321,
            "right" => 490.185,
            "bottom" => -89.19,
          },
          "tolerancePt" => 0.01,
        },
        "forbiddenHelperContents" => "リフォームver",
      },
    }
  end

  def static_repair_policy
    deep_copy(
      {
        "hiddenNonprintingLayers" => %w[
          __text_bounds_debug__
          __plan_bounds_debug__
        ],
        "unnamedRasterSlots" => PHOTO_SLOTS,
        "flattenSingleRasterSlots" => ["img_kitchen"],
        "maximumCandidateSaveCount" => 1,
        "allowGeometryChange" => false,
      },
    )
  end

  def apply_static_repair_metadata(target_directory:, repair_report:)
    target_path = Pathname(target_directory).expand_path
    raise "target directory is missing: #{target_path}" unless target_path.directory?

    policy = static_repair_policy
    save_count = repair_report.fetch("candidateSaveCount")
    geometry_changed = repair_report.fetch("geometryChanged")
    after_ai_sha256 = repair_report.fetch("afterAiSha256")
    raise "candidate save count differs from repair policy" unless
      save_count == policy.fetch("maximumCandidateSaveCount")
    raise "geometry changed during static repair" if geometry_changed
    raise "repaired AI SHA-256 mismatch" unless
      sha256(target_path.join("base_templete.ai")) == after_ai_sha256

    provenance_path = target_path.join("provenance.json")
    provenance = JSON.parse(provenance_path.read)
    provenance["conversion"] ||= {}
    provenance["conversion"]["mode"] =
      "template-specific-structure-repair-successor"
    provenance["conversion"]["candidateSaveCountForThisVersion"] = save_count
    provenance["conversion"]["canonicalMeaningChanged"] = false
    provenance["conversion"]["sharedRuntimeChanged"] = false
    provenance["staticRepair"] = deep_copy(repair_report)
    write_json(provenance_path, provenance)
    target_path.join("release-notes.md").write(
      static_repair_release_notes(repair_report),
    )

    file_hashes = source_filenames.to_h do |filename|
      [filename, sha256(target_path.join(filename))]
    end
    manifest = build_manifest(file_hashes:)
    manifest["sourceAssetProvenance"]["copyMode"] =
      "template-specific-structure-repair-successor"
    manifest["templateSpecificRepair"] = deep_copy(repair_report)
    manifest["validation"]["authoritativeAiByteIdentical"] = false
    manifest["knownGateFailures"] = [
      "source commit pinning is pending",
      "post-repair static and canonical gates have not passed",
      "DEV Windows VM and normal-03 strict regression have not run",
      "same-version user visual approval remains pending",
    ]
    write_json(target_path.join("manifest.json"), manifest)
    {
      "status" => "pass",
      "candidateAiSha256" => after_ai_sha256,
      "candidateSaveCount" => save_count,
    }
  end

  def static_repair_release_notes(repair_report)
    <<~MARKDOWN
      # normal-04 2026.08.13.1 immutable source candidate

      Status: `TEMPLATE_SPECIFIC_STATIC_REPAIR / STATIC_AUDIT_PENDING`

      - 正本 `#{config.fetch("sourceVersion")}` のAI SHA-256は `#{repair_report.fetch("beforeAiSha256")}`。
      - 候補AIは1回だけ保存し、SHA-256を `#{repair_report.fetch("afterAiSha256")}` へ固定した。
      - 修復範囲はdebug 2層のhidden/non-printing化、写真4枠の内側Raster重複名除去、Kitchenの単一Raster階層平坦化だけ。
      - 写真枠とRasterのvisible boundsは修復前後で不変、canonical意味・共通runtime・API・schemaは変更していない。
      - fresh static audit、canonical fixture、300dpi視覚比較、DEV VM Gate、normal-03 strict回帰、同一versionのユーザー承認が終わるまで有効化しない。
    MARKDOWN
  end

  def pin_source_commit(
    target_directory:,
    source_commit:,
    static_audit_summary_path:
  )
    target_path = Pathname(target_directory).expand_path
    summary_path = Pathname(static_audit_summary_path).expand_path
    raise "source commit must be a full Git SHA" unless source_commit.match?(/\A[0-9a-f]{40}\z/)
    raise "target directory is missing: #{target_path}" unless target_path.directory?
    raise "static audit summary is missing: #{summary_path}" unless summary_path.file?

    summary = JSON.parse(summary_path.read)
    candidate_ai_sha256 = sha256(target_path.join("base_templete.ai"))
    raise "static audit did not pass" unless summary.fetch("status") == "pass"
    raise "static audit candidate SHA-256 mismatch" unless
      summary.fetch("candidateAiSha256") == candidate_ai_sha256
    raise "static audit inherited Illustrator documents" unless
      summary.fetch("beforeDocuments").empty?
    raise "static audit left Illustrator documents open" unless
      summary.fetch("afterDocuments").empty?
    statuses = summary.fetch("audits").to_h do |audit|
      [audit.fetch("id"), audit.fetch("status")]
    end
    required_audits = %w[strict equipment property-version]
    raise "required static audit did not pass" unless
      required_audits.all? { |audit_id| statuses[audit_id] == "pass" }

    provenance_path = target_path.join("provenance.json")
    provenance = JSON.parse(provenance_path.read)
    provenance["sourceReleaseCommit"] = source_commit
    provenance["releaseState"] = "STATIC_PASS"
    provenance["staticAudit"] = {
      "status" => "pass",
      "summarySha256" => sha256(summary_path),
      "candidateAiSha256" => candidate_ai_sha256,
      "auditSourceCommit" => summary.fetch("auditSourceCommit", nil),
      "audits" => summary.fetch("audits").map do |audit|
        {
          "id" => audit.fetch("id"),
          "status" => audit.fetch("status"),
          "scriptSha256" => audit.fetch("scriptSha256"),
        }
      end,
    }
    write_json(provenance_path, provenance)

    equipment_path = target_path.join("equipment_slot_contract.json")
    equipment = JSON.parse(equipment_path.read)
    equipment["status"] = "static_pass"
    equipment["releaseReady"] = false
    equipment["vmValidation"] = "pending"
    write_json(equipment_path, equipment)
    target_path.join("release-notes.md").write(
      static_pass_release_notes(
        candidate_ai_sha256:,
        source_commit:,
      ),
    )

    file_hashes = source_filenames.to_h do |filename|
      [filename, sha256(target_path.join(filename))]
    end
    manifest = build_manifest(file_hashes:)
    manifest["sourceCommit"] = source_commit
    manifest["sourceCommitPending"] = false
    manifest["sourceAssetProvenance"]["copyMode"] =
      "template-specific-structure-repair-successor"
    manifest["templateSpecificRepair"] = provenance.fetch("staticRepair")
    manifest["staticAuditEvidence"] = provenance.fetch("staticAudit")
    manifest["releaseState"] = "STATIC_PASS"
    manifest["knownGateFailures"] = [
      "current-runtime canonical fixtures and 300dpi visual comparison have not passed",
      "DEV Windows VM and normal-03 strict regression have not run",
      "same-version user visual approval remains pending",
    ]
    manifest["allowedNextStep"] =
      "intake exact source commit into residential-flyer and run current-runtime gates; do not activate or push"
    manifest["validation"]["authoritativeAiByteIdentical"] = false
    manifest["validation"]["strictIllustratorAudit"] = "pass"
    manifest["validation"]["equipmentContractAudit"] = "pass"
    manifest["validation"]["propertyVersionAudit"] = "pass"
    write_json(target_path.join("manifest.json"), manifest)
    {
      "status" => "pass",
      "sourceCommit" => source_commit,
      "candidateAiSha256" => candidate_ai_sha256,
      "staticAuditSummarySha256" => sha256(summary_path),
    }
  end

  def static_pass_release_notes(candidate_ai_sha256:, source_commit:)
    <<~MARKDOWN
      # normal-04 2026.08.13.1 immutable source candidate

      Status: `STATIC_PASS / CURRENT_RUNTIME_FIXTURES_PENDING`

      - 正本 `#{config.fetch("sourceVersion")}` から、監査で特定したtemplate固有の構造だけを1回の保存で修復した。
      - 候補AI SHA-256は `#{candidate_ai_sha256}`、source release commitは `#{source_commit}`。
      - strict、equipment、property-versionのfresh static auditはすべて0 issueで合格した。
      - 最長29文字のfixtureでpoint2_point3_displayの1行fitを保つため、template固有の最小サイズを3.5ptに設定した。
      - canonical意味・写真枠geometry・共通runtime・API・schemaは変更していない。
      - current-runtime fixture、300dpi視覚比較、DEV VM Gate、normal-03 strict回帰、同一versionのユーザー承認が終わるまで有効化しない。
    MARKDOWN
  end

  def build_manifest(file_hashes:)
    missing_hashes = source_filenames - file_hashes.keys
    raise ArgumentError, "missing hashes: #{missing_hashes.join(",")}" unless
      missing_hashes.empty?

    release_config = config
    {
      "templateId" => release_config.fetch("templateId"),
      "version" => release_config.fetch("version"),
      "sourceVersion" => release_config.fetch("sourceVersion"),
      "sourceCommit" => nil,
      "sourceCommitPending" => true,
      "schemaVersion" => 2,
      "runtimeProfile" => release_config.fetch("runtimeProfile"),
      "capabilities" => {
        "runtimeProfile" => release_config.fetch("runtimeProfile"),
        "bandOverride" => false,
        "qr" => false,
      },
      "runtimeCommit" => RUNTIME_COMMIT,
      "runtimeJsxSha256" => RUNTIME_JSX_SHA256,
      "exporterProfile" => release_config.fetch("exporterProfile"),
      "exporterSha256" => EXPORTER_SHA256,
      "files" => PRIMARY_FILENAMES.to_h do |filename|
        [filename, file_hashes.fetch(filename)]
      end,
      "sidecarFiles" => SIDECAR_FILENAMES.to_h do |filename|
        [filename, file_hashes.fetch(filename)]
      end,
      "sourceAssetProvenance" => {
        "authoritativeCommit" => AUTHORITATIVE_SOURCE_COMMIT,
        "authoritativeVersion" => release_config.fetch("sourceVersion"),
        "authoritativeAiSha256" => AUTHORITATIVE_SOURCE_AI_SHA256,
        "copyMode" => "byte-identical-ai-and-sidecar-successor",
      },
      "canonicalContract" => {
        "logicalFields" => 18,
        "physicalTextFrames" => 15,
        "embeddedOutlineTargets" => 1,
        "derivedTargets" => 2,
      },
      "imageContract" => {
        "contractMode" => "exact-named-slots-v1",
        "expectedSlotCount" => 4,
        "sourceKind" => "raster",
      },
      "templateSpecificFitPolicy" => {
        "point2Point3DisplayMinSizePt" => 3.5,
        "reason" => "fit long point2 and point3 values within the authored single-line slot",
      },
      "releaseEligibility" => false,
      "releaseReady" => false,
      "releaseApproved" => false,
      "userVisualReviewApproved" => false,
      "activationPerformed" => false,
      "vmValidationStatus" => "pending",
      "releaseState" => "STATIC_AUDIT_PENDING",
      "knownGateFailures" => [
        "source commit pinning is pending",
        "current-runtime static and canonical gates have not run",
        "DEV Windows VM and normal-03 strict regression have not run",
        "same-version user visual approval remains pending",
      ],
      "allowedNextStep" =>
        "run fresh static audits and current-runtime fixtures; do not activate or push",
      "validation" => {
        "pdfCompatibleA4Landscape" => "pass",
        "authoritativeAiByteIdentical" => true,
        "strictIllustratorAudit" => "pending",
        "equipmentContractAudit" => "pending",
        "propertyVersionAudit" => "pending",
        "canonicalFixtures" => "pending",
        "windowsVmIllustrator" => "pending",
        "normal03StrictRegression" => "pending",
      },
    }
  end

  def prepare_source_bundle(
    source_directory:,
    target_directory:,
    expected_source_ai_sha256: AUTHORITATIVE_SOURCE_AI_SHA256,
    source_commit: AUTHORITATIVE_SOURCE_COMMIT,
    source_commit_time: nil
  )
    source_path = Pathname(source_directory).expand_path
    target_path = Pathname(target_directory).expand_path
    raise "source directory is missing: #{source_path}" unless source_path.directory?
    raise "target directory already exists: #{target_path}" if target_path.exist?

    copied_filenames = source_filenames - %w[provenance.json release-notes.md]
    missing_filenames = copied_filenames.reject do |filename|
      source_path.join(filename).file?
    end
    raise "source files are missing: #{missing_filenames.join(",")}" unless
      missing_filenames.empty?

    source_ai_sha256 = sha256(source_path.join("base_templete.ai"))
    raise "authoritative AI SHA-256 mismatch" unless
      source_ai_sha256 == expected_source_ai_sha256

    FileUtils.mkdir_p(target_path)
    copied_filenames.each do |filename|
      FileUtils.cp(source_path.join(filename), target_path.join(filename), preserve: true)
    end
    update_equipment_contract(target_path.join("equipment_slot_contract.json"))
    write_json(
      target_path.join("provenance.json"),
      build_provenance(
        source_path:,
        source_ai_sha256:,
        source_commit:,
        source_commit_time:,
      ),
    )
    target_path.join("release-notes.md").write(release_notes)

    file_hashes = source_filenames.to_h do |filename|
      [filename, sha256(target_path.join(filename))]
    end
    write_json(target_path.join("manifest.json"), build_manifest(file_hashes:))
    filename_evaluation = evaluate_source_filenames(Dir.children(target_path))
    raise "source filename gate failed: #{filename_evaluation.fetch("failures").join(",")}" unless
      filename_evaluation.fetch("status") == "pass"

    {
      "status" => "pass",
      "templateId" => config.fetch("templateId"),
      "version" => config.fetch("version"),
      "sourceAiSha256" => source_ai_sha256,
      "targetDirectory" => target_path.to_s,
    }
  end

  def update_equipment_contract(path)
    payload = JSON.parse(path.read)
    payload["templateId"] = config.fetch("templateId")
    payload["version"] = config.fetch("version")
    payload["status"] = "static_audit_pending"
    payload["releaseReady"] = false
    payload["vmValidation"] = "pending"
    write_json(path, payload)
  end

  def build_provenance(source_path:, source_ai_sha256:, source_commit:, source_commit_time:)
    {
      "schemaVersion" => 1,
      "templateId" => config.fetch("templateId"),
      "version" => config.fetch("version"),
      "authoritativeSource" => {
        "version" => config.fetch("sourceVersion"),
        "commit" => source_commit,
        "commitTime" => source_commit_time,
        "path" => source_path.to_s,
        "aiSha256" => source_ai_sha256,
        "sizeBytes" => source_path.join("base_templete.ai").size,
      },
      "conversion" => {
        "mode" => "byte-identical-ai-and-sidecar-successor",
        "sourceSaved" => false,
        "candidateSaveCountForThisVersion" => 0,
        "canonicalMeaningChanged" => false,
        "sharedRuntimeChanged" => false,
        "commonApiChanged" => false,
        "databaseSchemaChanged" => false,
      },
      "runtime" => {
        "commit" => RUNTIME_COMMIT,
        "runtimeJsxSha256" => RUNTIME_JSX_SHA256,
        "profile" => config.fetch("runtimeProfile"),
        "exporterProfile" => config.fetch("exporterProfile"),
        "exporterSha256" => EXPORTER_SHA256,
      },
      "illustrator" => {
        "application" => "Adobe Illustrator 2026",
        "openDocumentsAtPreflight" => 0,
        "sourceChangedDuringDiagnostics" => false,
      },
      "releaseState" => "STATIC_AUDIT_PENDING",
      "releaseReady" => false,
      "activationPerformed" => false,
      "pushPerformed" => false,
    }
  end

  def release_notes
    <<~MARKDOWN
      # normal-04 2026.08.13.1 immutable source candidate

      Status: `SOURCE_RECEIVED / STATIC_AUDIT_PENDING`

      - `2026.07.20.4` の正本AIをSHA-256 `#{AUTHORITATIVE_SOURCE_AI_SHA256}`のまま継承する。
      - 現行 `#{config.fetch("runtimeProfile")}` と `#{config.fetch("exporterProfile")}` へ明示的に固定する。
      - canonical 18項目、写真4枠、間取り、設備、RENOVATION / REFORMの契約を維持する。
      - 静的監査、canonical fixture、視覚比較、DEV VM Gate、同一versionのユーザー承認が終わるまで有効化しない。
    MARKDOWN
  end

  def sha256(path)
    Digest::SHA256.file(path).hexdigest
  end

  def write_json(path, payload)
    path.write("#{JSON.pretty_generate(payload)}\n")
  end

  def deep_copy(value)
    Marshal.load(Marshal.dump(value))
  end
end
