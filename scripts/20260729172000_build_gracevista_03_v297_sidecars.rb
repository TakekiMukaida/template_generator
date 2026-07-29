#!/usr/bin/env ruby
# frozen_string_literal: true

# v292のcontractをbyte継承し、v297 source bundleのversion/provenance/hashを固定する。

require "digest"
require "fileutils"
require "json"
require "pathname"

ROOT = Pathname(__dir__).parent
SOURCE_DIR = ROOT.join("templates/gracevista-3/2026.07.29.2")
TARGET_DIR = ROOT.join("templates/gracevista-3/2026.07.29.7")
AI_SHA = "1195d51f51943749d87dbe5e11082567d2c3c76e1b8c3fba9dbc48a56c208ba4"
INPUT_SHA = "6b631d285fb84ea53f870a5bbe3508ec3138d7073ab3c3d3a2c52b5ab12876fd"
ORIGINAL_SHA = "07df8799f6846b84ccce477c73456fa152b85d59a9890c96b6f3cb300c579005"
RUNTIME_COMMIT = "4e5acff22ea5da1b7a9f9dc8d40a9fd8052d0c53"
RUNTIME_JSX_SHA = "5d8bad12f3f5996e50f7144085c58419772865423134719fd4bd8950ce16dd4b"

def sha256(path)
  Digest::SHA256.file(path).hexdigest
end

def write_json(path, payload)
  path.write("#{JSON.pretty_generate(payload)}\n")
end

abort("target AI SHA mismatch") unless
  TARGET_DIR.join("base_templete.ai").file? &&
    sha256(TARGET_DIR.join("base_templete.ai")) == AI_SHA

copied_files = %w[
  canonical_render_contract.json
  equipment_slot_contract.json
  fixed_equipment_layer_contract.json
  image_layer_contract.json
  image_replace.config.json
  text_layout_policy.config.json
  thumbnail.jpg
]
copied_files.each do |name|
  FileUtils.cp(SOURCE_DIR.join(name), TARGET_DIR.join(name), preserve: true)
end

gate1 = JSON.parse(SOURCE_DIR.join("gate1.config.json").read)
gate1["version"] = "2026.07.29.7"
write_json(TARGET_DIR.join("gate1.config.json"), gate1)

failed_versions = [
  {
    "version" => "2026.07.29.1",
    "sha256" => "3d3f83cf0edda27a979589c21883eecfaeb8ce6f2ae62f122d8570e688ab8fae",
    "reason" => "Gate1 rejected visible text and plan debug layers",
  },
  {
    "version" => "2026.07.29.2",
    "sha256" => "bb67e872a3fe7ed042c0dc58a6998c14f9593be5a6181ad4314357b0dfa33a5b",
    "reason" => "Gate1 visual comparison rejected underscaled split glyphs",
  },
  {
    "version" => "2026.07.29.3",
    "sha256" => "94805c948df20a7d83d4d37f7ad5d2d25536e26f71b70c21b28b1505d38bcf08",
    "reason" => "post-save reopen failed with Illustrator MRAP",
  },
  {
    "version" => "2026.07.29.4",
    "sha256" => nil,
    "reason" => "planned immutable version consumed by pre-save MRAP",
  },
  {
    "version" => "2026.07.29.5",
    "sha256" => nil,
    "reason" => "planned immutable version consumed by pre-save MRAP",
  },
  {
    "version" => "2026.07.29.6",
    "sha256" => INPUT_SHA,
    "reason" => "save completed but alert-blocked reopen verification was interrupted",
  },
]

provenance = {
  "schemaVersion" => 1,
  "templateId" => "gracevista-3",
  "version" => "2026.07.29.7",
  "frozenInput" => {
    "version" => "2026.07.23.1",
    "path" =>
      "/Users/takekimukaida/Documents/Internship/AITech/auto-flyer/" \
        "templete_generator/work/uncommitted-template-source-archive-20260729/" \
        "templates/gracevista-3/2026.07.23.1/base_templete.ai",
    "sha256" => ORIGINAL_SHA,
    "sizeBytes" => 9_520_570,
    "modifiedAt" => "2026-07-23T09:37:20+0900",
  },
  "failedImmutableVersions" => failed_versions,
  "sourceCandidate" => {
    "relativePath" => "templates/gracevista-3/2026.07.29.7/base_templete.ai",
    "sha256" => AI_SHA,
    "sizeBytes" => TARGET_DIR.join("base_templete.ai").size,
    "status" => "repaired_saved_closed_and_reopened",
  },
  "conversion" => {
    "mode" =>
      "template_only_physical_life_information_split_hidden_debug_layers_and_source_scale_match",
    "sourceSaved" => false,
    "candidateSaveCountForThisVersion" => 1,
    "reopened" => true,
    "canonicalMeaningChanged" => false,
    "sharedRuntimeChanged" => false,
  },
  "runtime" => {
    "repository" =>
      "/Users/takekimukaida/.codex/worktrees/" \
        "gracevista-runtime-capabilities-20260729/residential-flyer",
    "commit" => RUNTIME_COMMIT,
    "jsxSha256" => RUNTIME_JSX_SHA,
  },
  "generator" => {
    "startingCommit" => "978f86329d2a921b5353f1cc0542e8eac2e586d5",
    "branch" => "codex/gracevista-03-20260729-v297",
    "sourceCommit" => nil,
  },
  "illustrator" => {
    "application" => "Adobe Illustrator 2026",
    "version" => "30.4.0",
    "openDocumentsBefore" => 0,
    "openDocumentsAfter" => 0,
    "sourceChangedDuringDiagnostics" => false,
  },
  "scope" => {
    "templateOnly" => true,
    "gracevista02Changed" => false,
    "gracevista04Through16Changed" => false,
    "windowsVmUsed" => false,
    "uploadPerformed" => false,
    "activationPerformed" => false,
    "pushPerformed" => false,
  },
  "releaseReady" => false,
}
write_json(TARGET_DIR.join("provenance.json"), provenance)

source_repair = {
  "schemaVersion" => 1,
  "status" => "executed_saved_closed_and_reopened",
  "templateId" => "gracevista-3",
  "version" => "2026.07.29.7",
  "originalFrozenInput" => provenance.fetch("frozenInput"),
  "failedImmutableVersions" => failed_versions,
  "immediatePredecessor" => {
    "version" => "2026.07.29.6",
    "sha256" => INPUT_SHA,
  },
  "repair" => {
    "script" => "../../../scripts/20260729170000_repair_gracevista_03_v296_life_scale.jsx",
    "changeScope" => "life-information-name-and-distance-glyph-size-only",
    "glyphSizePt" => 13.61345958709716,
    "linePitchChanged" => false,
    "positionChanged" => false,
    "boundsChanged" => false,
    "saveCount" => 1,
    "closedAfterSave" => true,
    "reopenedForVerification" => true,
  },
  "sourceCandidate" => {
    "path" => "base_templete.ai",
    "sha256" => AI_SHA,
    "status" => "repaired_and_reopened",
  },
  "mustPreserve" => {
    "canonicalLogicalFields" => 18,
    "physicalNamedTextFrames" => 14,
    "photoSlots" => 1,
    "planSlots" => 1,
    "equipmentComponents" => 12,
    "equipmentNamedSlots" => 28,
    "artboardCount" => 1,
    "pdfCompatible" => true,
  },
  "runtime" => {
    "commit" => RUNTIME_COMMIT,
    "jsxSha256" => RUNTIME_JSX_SHA,
    "changed" => false,
  },
  "releaseReady" => false,
}
write_json(TARGET_DIR.join("source_repair_contract.json"), source_repair)

release_notes = <<~MARKDOWN
  # gracevista-3 2026.07.29.7

  状態: LOCAL GATE IN PROGRESS / VM DEFERRED / RELEASE BLOCKED

  - failed immutable `2026.07.29.1`〜`2026.07.29.6` を上書きせず、次のsuccessorとして作成しました。
  - current canonical keyを維持した生活情報2 frame / 2 bounds / fixed bullets構造を保持しています。
  - sourceと同じline pitchを維持し、名称・距離glyphの実効scaleだけをsource 300dpi referenceへ合わせました。
  - `__text_bounds_debug__` と `__plan_bounds_debug__` はhidden / non-printingのままです。
  - shared runtime、gracevista-02、04〜16、Blob、DB、activation、PROD、goldenは変更していません。
  - Windows VM Gate 4はgracevista-02〜16のlocal Gate 1〜3完了後まで意図的に保留です。
MARKDOWN
TARGET_DIR.join("release-notes.md").write(release_notes)

manifest = {
  "templateId" => "gracevista-3",
  "version" => "2026.07.29.7",
  "sourceVersion" => "gracevista-3/2026.07.29.6@#{INPUT_SHA}",
  "sourceCommit" => nil,
  "schemaVersion" => 1,
  "runtimeProfile" => "strict-named-contract-v1",
  "runtimeCommit" => RUNTIME_COMMIT,
  "runtimeJsxSha256" => RUNTIME_JSX_SHA,
  "exporterProfile" => "named-contract-v2",
  "files" => {
    "base_templete.ai" => AI_SHA,
    "text_layout_policy.config.json" =>
      sha256(TARGET_DIR.join("text_layout_policy.config.json")),
    "image_replace.config.json" =>
      sha256(TARGET_DIR.join("image_replace.config.json")),
    "thumbnail.jpg" => sha256(TARGET_DIR.join("thumbnail.jpg")),
  },
  "sidecarFiles" => %w[
    canonical_render_contract.json
    image_layer_contract.json
    fixed_equipment_layer_contract.json
    equipment_slot_contract.json
    gate1.config.json
    provenance.json
    release-notes.md
    source_repair_contract.json
  ].to_h { |name| [name, sha256(TARGET_DIR.join(name))] },
  "sourceAssetProvenance" => {
    "sourceAi" => "templates/gracevista-3/2026.07.29.6/base_templete.ai",
    "sourceAiSha256" => INPUT_SHA,
    "originalSourceAiSha256" => ORIGINAL_SHA,
    "copyMode" => "immutable-life-information-source-scale-successor",
  },
  "contract" => {
    "canonicalLogicalFields" => 18,
    "physicalNamedTextFrames" => 14,
    "propertyVersionPhysicalTarget" => false,
    "lifeInformationPhysicalTargets" => 2,
    "photoSlots" => 1,
    "planSlots" => 1,
    "equipmentComponents" => 12,
    "equipmentNamedSlots" => 28,
    "fixedEquipmentLayer" => "改修済み設備",
    "debugBoundsVisible" => false,
    "debugBoundsPrintable" => false,
    "sourceTextFrameResolution" => "exact_name_and_layer_only",
    "spatialFallback" => false,
  },
  "releaseEligibility" => false,
  "releaseReady" => false,
  "releaseApproved" => false,
  "userVisualReviewApproved" => false,
  "activationPerformed" => false,
  "vmValidationStatus" =>
    "deferred_until_gracevista_02_through_16_local_static_pass",
  "releaseState" => "LOCAL_GATE_IN_PROGRESS_VM_DEFERRED",
  "knownGateFailures" => [
    "local Gates 1 through 3 are not complete",
    "Windows VM Gate 4 is intentionally deferred",
    "sourceCommit is not pinned until the first local source commit",
  ],
  "allowedNextStep" =>
    "run local Gates 1 through 3 against this exact AI SHA without upload, activation, push, or golden updates",
}
write_json(TARGET_DIR.join("manifest.json"), manifest)
puts JSON.pretty_generate(manifest)
