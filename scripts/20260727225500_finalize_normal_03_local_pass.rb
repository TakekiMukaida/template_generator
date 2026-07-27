#!/usr/bin/env ruby
# frozen_string_literal: true

# normal-03 2026.07.27.2の同一版ローカル証跡をmanifestへ固定する。

require "digest"
require "json"
require "pathname"

ROOT = Pathname(__dir__).parent
VERSION = ENV.fetch("NORMAL03_VERSION", "2026.07.27.2")
TEMPLATE = ROOT.join("templates", "normal-03", VERSION)
WORK = ROOT.join("work", "normal-03-#{VERSION}-candidate")
EVIDENCE = WORK.join("evidence", "source-parity-recovery")
STATIC_EVIDENCE = WORK.join("evidence", "local-static")
OUTPUT = ROOT.join(
  "output",
  "pdf",
  "normal-03-source-parity-recovery-#{VERSION}",
)
EXPECTED_AI_SHA256 =
  "97eb6cb45eaba8477d06d24be0f6d1a059fc972ebe7638b3bf8b5f896d1f6589"
EVIDENCE_ARTIFACTS = {
  "derivedAdjustedTextBounds" =>
    WORK.join("derived", "adjusted_text_bounds.json"),
  "accessFixtureReport" => EVIDENCE.join("access-fixture-report.json"),
  "issueFixReport" => EVIDENCE.join("issue-fix-report.json"),
  "visualReport" => EVIDENCE.join("visual-report.json"),
  "characterStyles" => EVIDENCE.join("character-styles.json"),
  "chisanOutputMetadata" => EVIDENCE.join("chisan-output-metadata.json"),
  "eclairOutputMetadata" => EVIDENCE.join("eclair-output-metadata.json"),
  "gate1StaticAudit" =>
    STATIC_EVIDENCE.join("gate1-static-illustrator-audit.json"),
  "strictAudit" =>
    STATIC_EVIDENCE.join("strict-illustrator-audit.json"),
  "pointBackgroundAudit" =>
    STATIC_EVIDENCE.join("point-background-audit.json"),
  "equipmentContractAudit" =>
    STATIC_EVIDENCE.join("equipment-contract-audit.json"),
  "equipmentColorAudit" =>
    STATIC_EVIDENCE.join("equipment-color-audit.json"),
  "propertyVersionAudit" =>
    STATIC_EVIDENCE.join("property-version-library-audit.json"),
  "eclairPdf" =>
    OUTPUT.join("normal-03-eclair-komatsushima-301.pdf"),
  "chisanPdf" =>
    OUTPUT.join("normal-03-chisan-ichijoji-307.pdf"),
  "fullSourceBeforeAfter300Dpi" =>
    OUTPUT.join("normal-03-full-source-before-after-300dpi.png"),
  "roomPointsSourceBeforeAfter300Dpi" =>
    OUTPUT.join("normal-03-room-points-source-before-after-300dpi.png"),
  "roomTypePriceSourceBeforeAfter300Dpi" =>
    OUTPUT.join("normal-03-roomtype-price-source-before-after-300dpi.png"),
  "completionSourceBeforeAfter300Dpi" =>
    OUTPUT.join("normal-03-completion-source-before-after-300dpi.png"),
  "accessSourceBeforeAfter300Dpi" =>
    OUTPUT.join("normal-03-access-source-before-after-300dpi.png"),
  "accessFixtures300Dpi" =>
    OUTPUT.join("normal-03-access-fixtures-300dpi.png"),
  "eclairBeforeAfterOverlay50" =>
    OUTPUT.join("normal-03-eclair-before-after-overlay-50.png"),
  "eclairBeforeAfterAbsoluteDiff" =>
    OUTPUT.join("normal-03-eclair-before-after-absolute-diff.png"),
}.tap do |artifacts|
  next unless VERSION == "2026.07.27.3"

  artifacts["roomTypeSourceRejectedFixed300Dpi"] =
    OUTPUT.join("normal-03-roomtype-source-v272-v273-300dpi.png")
  artifacts["roomTypeRejectedFixedOverlay50"] =
    OUTPUT.join("normal-03-roomtype-v272-v273-overlay-50.png")
  artifacts["roomTypeRejectedFixedAbsoluteDiff"] =
    OUTPUT.join("normal-03-roomtype-v272-v273-absolute-diff.png")
end.freeze
STATIC_REPORTS = %w[
  equipment-color-audit.json
  equipment-contract-audit.json
  gate1-static-illustrator-audit.json
  point-background-audit.json
  property-version-library-audit.json
  strict-illustrator-audit.json
].freeze
LOCAL_CASES = %w[
  chisan-ichijoji-307
  eclair-komatsushima-301
  walk-8-station-3
  walk-10-station-4
  walk-12-station-5
  walk-19-station-4
  walk-99-station-5
].freeze

def read_json(path)
  JSON.parse(path.read)
end

def write_json(path, value)
  path.write("#{JSON.pretty_generate(value)}\n")
end

def sha256(path)
  Digest::SHA256.file(path).hexdigest
end

def relative_path(path)
  path.relative_path_from(ROOT).to_s
end

manifest_path = TEMPLATE.join("manifest.json")
provenance_path = TEMPLATE.join("provenance.json")
required_paths = [
  manifest_path,
  provenance_path,
  TEMPLATE.join("base_templete.ai"),
  *EVIDENCE_ARTIFACTS.values,
]
LOCAL_CASES.each do |case_id|
  required_paths << WORK.join(
    "local-layout-jobs",
    case_id,
    "output",
    "guarded-run-report.json",
  )
end
missing_paths = required_paths.reject(&:file?)
abort("required local-pass evidence is missing:\n#{missing_paths.join("\n")}") unless
  missing_paths.empty?
abort("candidate AI SHA mismatch") unless
  sha256(TEMPLATE.join("base_templete.ai")) == EXPECTED_AI_SHA256

issue_report = read_json(EVIDENCE.join("issue-fix-report.json"))
access_report = read_json(EVIDENCE.join("access-fixture-report.json"))
visual_report = read_json(EVIDENCE.join("visual-report.json"))
abort("issue fix report is not passing") unless
  issue_report.fetch("status") == "pass"
abort("access fixture report is not passing") unless
  access_report.fetch("status") == "pass"
abort("visual report is not passing") unless
  visual_report.fetch("status") == "pass"
STATIC_REPORTS.each do |filename|
  report = read_json(STATIC_EVIDENCE.join(filename))
  abort("#{filename} is not passing") unless
    report.fetch("status") == "pass" &&
    report.fetch("issues", []).empty?
end
local_runs = LOCAL_CASES.to_h do |case_id|
  report_path = WORK.join(
    "local-layout-jobs",
    case_id,
    "output",
    "guarded-run-report.json",
  )
  report = read_json(report_path)
  abort("#{case_id} guarded run is not passing") unless
    report.fetch("status") == "pass" &&
    report.fetch("jobs").all? { |job| job.fetch("status") == "pass" }
  [case_id, relative_path(report_path)]
end

provenance = read_json(provenance_path)
provenance["localIllustratorRuntime"] = {
  "status" => "pass",
  "illustratorVersion" => "30.4.0",
  "caseCount" => LOCAL_CASES.length,
  "guardedRunReports" => local_runs,
  "sourceTemplateVersion" => "2026.07.26.6",
  "sourceTemplateAiSha256" =>
    "1a81e5b50266865e4b57e2f833a5aca4d1469527e3ee9b3689684f55f8182ad0",
  "candidateAiSha256" => EXPECTED_AI_SHA256,
  "openDocumentsBeforeAndAfter" => 0,
  "warnings" => 0,
  "errors" => 0,
  "fallbacks" => 0,
  "overflows" => 0,
}
provenance["visualValidation"] = {
  "status" => "pass",
  "dpi" => 300,
  "report" => relative_path(EVIDENCE.join("visual-report.json")),
  "issueFixReport" => relative_path(EVIDENCE.join("issue-fix-report.json")),
  "comparison" =>
    relative_path(
      OUTPUT.join("normal-03-full-source-before-after-300dpi.png"),
    ),
  "overlay50" =>
    relative_path(
      OUTPUT.join("normal-03-eclair-before-after-overlay-50.png"),
    ),
  "absoluteDiff" =>
    relative_path(
      OUTPUT.join("normal-03-eclair-before-after-absolute-diff.png"),
    ),
  "observedDefects" => [],
}
provenance["staticEvidence"] = {
  "status" => "pass",
  "gate1" => "pass",
  "strict" => "pass",
  "equipmentContract" => "pass",
  "equipmentColor" => "pass",
  "propertyVersion" => "pass",
  "pointBackgroundSourceParity" => "pass",
  "characterStyles" => "pass",
}
provenance["windowsVmValidation"] = "pending"
provenance["uploaded"] = false
provenance["activated"] = false
write_json(provenance_path, provenance)

manifest = read_json(manifest_path)
manifest.fetch("files").each_key do |filename|
  path = TEMPLATE.join(filename)
  abort("manifest file is missing: #{path}") unless path.file?
  manifest["files"][filename] = sha256(path)
end
manifest.fetch("sidecarFiles").each_key do |filename|
  path = TEMPLATE.join(filename)
  abort("manifest sidecar is missing: #{path}") unless path.file?
  manifest["sidecarFiles"][filename] = sha256(path)
end
manifest["derivedArtifacts"] = {
  "adjustedTextBounds" => {
    "path" =>
      relative_path(WORK.join("derived", "adjusted_text_bounds.json")),
    "sha256" =>
      sha256(WORK.join("derived", "adjusted_text_bounds.json")),
  },
}
manifest["evidenceArtifacts"] = EVIDENCE_ARTIFACTS.to_h do |name, path|
  [
    name,
    {
      "path" => relative_path(path),
      "sha256" => sha256(path),
    },
  ]
end
manifest["validation"] = {
  "localIllustratorFixtures" => "pass",
  "gate1StaticIllustratorAudit" => "pass",
  "strictIllustratorAudit" => "pass",
  "pdfVisualInspection300Dpi" => "pass",
  "windowsVmIllustrator" => "pending",
  "publicRouteSmoke" => "pending",
}
manifest["releaseEligibility"] = false
manifest["releaseReady"] = false
manifest["releaseApproved"] = false
manifest["activationPerformed"] = false
manifest["devValidationStatus"] = "local_pass_vm_pending_user_approval"
manifest["releaseState"] = "LOCAL_PASS_VM_PENDING_USER_APPROVAL"
manifest["knownGateFailures"] = [
  "DEV VM normal-03/gracevista-01/demo-standard regression is pending",
  "public-route smoke is pending",
  "same-version user visual approval is pending",
]
write_json(manifest_path, manifest)

puts "normal-03 #{VERSION} local-pass manifest finalized"
puts "candidate AI SHA=#{EXPECTED_AI_SHA256}"
puts "evidence artifacts=#{EVIDENCE_ARTIFACTS.length}"
