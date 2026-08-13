#!/usr/bin/env ruby
# frozen_string_literal: true

# gracevista-4の既知STATIC_PASS資産をbyte不変で現行runtime検証用versionへ複製する。

require "digest"
require "fileutils"
require "json"
require "pathname"

module Gracevista04V202608131Source
  TEMPLATE_ID = "gracevista-4"
  PREDECESSOR_VERSION = "2026.07.29.8"
  VERSION = "2026.08.13.1"
  AI_SHA256 =
    "54a3e00176f165aa7c3a719b7463171bf1f016f11086db80f3e5d4bcf06b1db9"
  RUNTIME_COMMIT = "3e511f4ac5cd558c67208b8140468e90a7773734"
  RUNTIME_JSX_SHA256 =
    "cdda47442f9076e38bb553db4513c5b2523a7db55526ac752e8112865cbaac02"
  GENERATOR_BRANCH = "codex/gracevista-04-20260813-v1"
  COPY_FILENAMES = %w[
    base_templete.ai
    canonical_render_contract.json
    equipment_slot_contract.json
    fixed_equipment_layer_contract.json
    gate1.config.json
    image_layer_contract.json
    image_replace.config.json
    text_layout_policy.config.json
    thumbnail.jpg
  ].freeze
  VERSIONED_JSON_FILENAMES = %w[
    equipment_slot_contract.json
    fixed_equipment_layer_contract.json
    gate1.config.json
    image_layer_contract.json
  ].freeze
  PRIMARY_FILENAMES = %w[
    base_templete.ai
    text_layout_policy.config.json
    image_replace.config.json
    thumbnail.jpg
  ].freeze
  SIDECAR_FILENAMES = %w[
    canonical_render_contract.json
    image_layer_contract.json
    fixed_equipment_layer_contract.json
    equipment_slot_contract.json
    gate1.config.json
    provenance.json
    release-notes.md
    source_repair_contract.json
  ].freeze

  module_function

  def build!(root: Pathname(__dir__).parent)
    root = Pathname(root).expand_path
    predecessor = root.join("templates", TEMPLATE_ID, PREDECESSOR_VERSION)
    candidate = root.join("templates", TEMPLATE_ID, VERSION)
    raise ArgumentError, "predecessor is missing: #{predecessor}" unless predecessor.directory?
    raise ArgumentError, "candidate already exists: #{candidate}" if candidate.exist?

    predecessor_manifest = read_json(predecessor.join("manifest.json"))
    validate_predecessor!(predecessor, predecessor_manifest)
    predecessor_hashes = relative_hashes(predecessor)

    FileUtils.mkdir_p(candidate)
    COPY_FILENAMES.each do |name|
      FileUtils.cp(predecessor.join(name), candidate.join(name), preserve: true)
    end
    VERSIONED_JSON_FILENAMES.each do |name|
      payload = read_json(candidate.join(name))
      payload["version"] = VERSION if payload.key?("version")
      write_json(candidate.join(name), payload)
    end

    provenance = build_provenance(predecessor, predecessor_manifest)
    write_json(candidate.join("provenance.json"), provenance)
    write_json(
      candidate.join("source_repair_contract.json"),
      build_source_repair_contract(provenance),
    )
    candidate.join("release-notes.md").write(release_notes)
    write_json(
      candidate.join("manifest.json"),
      build_manifest(candidate, predecessor_manifest),
    )

    source_changed = relative_hashes(predecessor) != predecessor_hashes
    raise "predecessor changed during build" if source_changed
    raise "candidate AI SHA mismatch" unless
      sha256(candidate.join("base_templete.ai")) == AI_SHA256

    {
      "templateId" => TEMPLATE_ID,
      "version" => VERSION,
      "candidateDirectory" => candidate.to_s,
      "aiSha256" => AI_SHA256,
      "runtimeCommit" => RUNTIME_COMMIT,
      "runtimeJsxSha256" => RUNTIME_JSX_SHA256,
      "copyMode" => "byte-identical-copy-without-illustrator-save",
      "sourceChangedDuringBuild" => source_changed,
      "releaseReady" => false,
    }
  end

  def validate_predecessor!(predecessor, manifest)
    expected = {
      "templateId" => TEMPLATE_ID,
      "version" => PREDECESSOR_VERSION,
      "runtimeProfile" => "strict-named-contract-v1",
      "sourceCommit" => "64d598f3bdabb70b30273cb85a474e4b693792f8",
    }
    expected.each do |key, value|
      raise "predecessor #{key} mismatch" unless manifest[key] == value
    end
    raise "predecessor AI SHA mismatch" unless
      sha256(predecessor.join("base_templete.ai")) == AI_SHA256

    manifest.fetch("files").merge(manifest.fetch("sidecarFiles")).each do |name, expected_sha256|
      path = predecessor.join(name)
      raise "predecessor file missing: #{name}" unless path.file?
      raise "predecessor file SHA mismatch: #{name}" unless sha256(path) == expected_sha256
    end
  end

  def build_provenance(predecessor, predecessor_manifest)
    provenance = read_json(predecessor.join("provenance.json"))
    provenance["version"] = VERSION
    provenance["existingVersionsObserved"] =
      (provenance.fetch("existingVersionsObserved") + [PREDECESSOR_VERSION]).uniq
    provenance["sourceCandidate"] = {
      "relativePath" => "templates/#{TEMPLATE_ID}/#{VERSION}/base_templete.ai",
      "sha256" => AI_SHA256,
      "sizeBytes" => predecessor.join("base_templete.ai").size,
      "status" => "byte_identical_successor_without_illustrator_save",
    }
    provenance["conversion"] = provenance.fetch("conversion").merge(
      "mode" => "immutable_byte_identical_current_runtime_revalidation",
      "sourceSaved" => false,
      "candidateSaveCountForThisVersion" => 0,
      "sharedRuntimeChanged" => false,
      "currentRuntimeRevalidation" => true,
    )
    provenance["runtime"] = {
      "commit" => RUNTIME_COMMIT,
      "builtJsxSha256" => RUNTIME_JSX_SHA256,
      "change" => "none-in-this-release-unit; validate-existing-current-runtime",
    }
    provenance["generator"] = {
      "branch" => GENERATOR_BRANCH,
      "sourceCommit" => nil,
      "predecessorManifestCommit" =>
        "b29dded741fd51b120b9cdd45cffecd6f5558552",
    }
    provenance["immediatePredecessor"] = {
      "version" => PREDECESSOR_VERSION,
      "sha256" => AI_SHA256,
      "sourceCommit" => predecessor_manifest.fetch("sourceCommit"),
    }
    provenance.delete("localStaticValidation")
    provenance["currentRuntimeValidation"] = current_runtime_validation
    provenance["scope"] = provenance.fetch("scope").merge(
      "templateOnly" => true,
      "windowsVmUsed" => false,
      "uploadPerformed" => false,
      "activationPerformed" => false,
      "pushPerformed" => false,
      "rootDirtyWorktreeChanged" => false,
    )
    provenance["releaseReady"] = false
    provenance
  end

  def build_source_repair_contract(provenance)
    {
      "schemaVersion" => 1,
      "status" => "not_required_byte_identical_copy",
      "templateId" => TEMPLATE_ID,
      "version" => VERSION,
      "failedImmutableVersions" => provenance.fetch("failedImmutableVersions"),
      "immediatePredecessor" => provenance.fetch("immediatePredecessor"),
      "repair" => {
        "changeScope" => "none",
        "intentionalAiContentChange" => false,
        "saveCount" => 0,
        "illustratorOpened" => false,
      },
      "sourceCandidate" => {
        "path" => "base_templete.ai",
        "sha256" => AI_SHA256,
        "copyMode" => "byte-identical-copy-without-illustrator-save",
      },
      "runtime" => {
        "commit" => RUNTIME_COMMIT,
        "jsxSha256" => RUNTIME_JSX_SHA256,
        "changedByThisReleaseUnit" => false,
      },
      "currentRuntimeValidation" => current_runtime_validation,
      "releaseReady" => false,
    }
  end

  def current_runtime_validation
    {
      "red" => {
        "status" => "red",
        "runtimeCommit" => "b9fee75d375b892a6636a0eb970cd745322ce909",
        "testSourceCommit" => "6cf6991da2e3b1f3b634fc772c0ae2ccfa210f90",
        "test" => "BusAccessCapabilityTests",
        "failure" =>
          "ImportError: ContentResolutionCapabilities is unavailable",
      },
      "green" => {
        "status" => "green",
        "runtimeCommit" => RUNTIME_COMMIT,
        "tests" => [
          "BusAccessCapabilityTests",
          "test_strict_bus_and_extended_capabilities_reach_actual_payload",
        ],
        "result" => "5 passed in 0.94s",
      },
    }
  end

  def build_manifest(candidate, predecessor_manifest)
    manifest = Marshal.load(Marshal.dump(predecessor_manifest))
    manifest["version"] = VERSION
    manifest["sourceVersion"] =
      "#{TEMPLATE_ID}/#{PREDECESSOR_VERSION}@#{AI_SHA256}"
    manifest["sourceCommit"] = nil
    manifest["runtimeCommit"] = RUNTIME_COMMIT
    manifest["runtimeJsxSha256"] = RUNTIME_JSX_SHA256
    manifest["files"] = PRIMARY_FILENAMES.to_h do |name|
      [name, sha256(candidate.join(name))]
    end
    manifest["sidecarFiles"] = SIDECAR_FILENAMES.to_h do |name|
      [name, sha256(candidate.join(name))]
    end
    manifest["sourceAssetProvenance"] = {
      "sourceAi" =>
        "templates/#{TEMPLATE_ID}/#{PREDECESSOR_VERSION}/base_templete.ai",
      "sourceAiSha256" => AI_SHA256,
      "originalSourceAiSha256" =>
        predecessor_manifest.dig(
          "sourceAssetProvenance",
          "originalSourceAiSha256",
        ),
      "copyMode" => "immutable-byte-identical-successor-without-save",
    }
    manifest["releaseEligibility"] = false
    manifest["releaseReady"] = false
    manifest["releaseApproved"] = false
    manifest["userVisualReviewApproved"] = false
    manifest["activationPerformed"] = false
    manifest["vmValidationStatus"] = "pending_current_runtime_static_gates"
    manifest["releaseState"] = "SOURCE_RECEIVED"
    manifest["knownGateFailures"] = [
      "current runtime Gate 1 through Gate 3 are pending",
      "normal-03 strict regression is pending",
      "Windows VM Gate is pending",
      "release approval and user visual approval are not granted",
    ]
    manifest["allowedNextStep"] =
      "run current-runtime static gates; stage inactive only after all pass"
    manifest
  end

  def release_notes
    <<~MARKDOWN
      # gracevista-4 #{VERSION}

      状態: SOURCE_RECEIVED / CURRENT RUNTIME GATES PENDING / RELEASE BLOCKED

      - 既知のSTATIC_PASS `#{PREDECESSOR_VERSION}`を上書きせず、新しいimmutable successorとして作成しました。
      - `base_templete.ai`はIllustratorで再保存せずbyte-identicalに複製し、SHA-256 `#{AI_SHA256}`を維持しています。
      - runtimeは`#{RUNTIME_COMMIT}`、built JSXは`#{RUNTIME_JSX_SHA256}`へ更新し、過去Gate結果は継承しません。
      - bus表示能力は旧親commitでRED、現行runtimeで5件GREENを再実測しました。
      - 共通runtime、Blob、DB、activation、PROD、golden、他テンプレートは変更していません。
      - Gate 1〜3、normal-03 strict回帰、Windows VM Gate、ユーザー目視承認が完了するまでreleaseReadyはfalseです。
    MARKDOWN
  end

  def read_json(path)
    JSON.parse(path.read)
  end

  def write_json(path, payload)
    path.write("#{JSON.pretty_generate(payload)}\n")
  end

  def relative_hashes(directory)
    Dir.glob(directory.join("**/*")).select { |path| File.file?(path) }.to_h do |path|
      relative = Pathname(path).relative_path_from(directory).to_s
      [relative, sha256(path)]
    end
  end

  def sha256(path)
    Digest::SHA256.file(path).hexdigest
  end
end

if $PROGRAM_NAME == __FILE__
  puts JSON.pretty_generate(Gracevista04V202608131Source.build!)
end
