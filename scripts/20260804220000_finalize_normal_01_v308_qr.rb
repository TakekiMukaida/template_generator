#!/usr/bin/env ruby
# frozen_string_literal: true

# normal-01 2026.08.04.1でQR capabilityを復旧する。

require "digest"
require "fileutils"
require "json"
require "pathname"

ROOT = Pathname(__dir__).parent
VERSION = "2026.08.04.1"
PREDECESSOR_VERSION = "2026.07.31.1"
PREDECESSOR_DIR = ROOT.join("templates", "normal-01", PREDECESSOR_VERSION)
CANDIDATE_DIR = ROOT.join("templates", "normal-01", VERSION)
EXPECTED_AI_SHA256 =
  "7b5d50b7bcb0bde5d484df9040925fa2277308ebba369773615c27d668603f00"
RUNTIME_COMMIT = "427e061e3f2c34cf07fe2d693c2d40b0da69f6e3"
ILLUSTRATOR_JSX_SHA256 =
  "dbec8cbf269dbc97be732714e0bd5c6a8d82a126ef83c9eec18145255d5b106d"

def read_json(path)
  JSON.parse(path.read)
end

def write_json(path, payload)
  path.write("#{JSON.pretty_generate(payload)}\n")
end

def sha256(path)
  Digest::SHA256.file(path).hexdigest
end

abort("predecessor is missing: #{PREDECESSOR_DIR}") unless
  PREDECESSOR_DIR.directory?
abort("refusing to overwrite candidate: #{CANDIDATE_DIR}") if
  CANDIDATE_DIR.exist?
abort("predecessor AI changed") unless
  sha256(PREDECESSOR_DIR.join("base_templete.ai")) == EXPECTED_AI_SHA256

temporary_dir = Pathname("#{CANDIDATE_DIR}.tmp-#{Process.pid}")
abort("temporary candidate already exists: #{temporary_dir}") if
  temporary_dir.exist?
FileUtils.cp_r(PREDECESSOR_DIR, temporary_dir, preserve: true)

contract_path = temporary_dir.join("canonical_render_contract.json")
contract = read_json(contract_path)
contract.fetch("optionalCapabilities")["qr"] = true
write_json(contract_path, contract)

provenance_path = temporary_dir.join("provenance.json")
provenance = read_json(provenance_path)
provenance["version"] = VERSION
provenance["predecessorVersion"] = PREDECESSOR_VERSION
provenance["sourceAi"] =
  "templates/normal-01/#{PREDECESSOR_VERSION}/base_templete.ai"
provenance["sourceAiSha256"] = EXPECTED_AI_SHA256
provenance["candidateAi"] =
  "templates/normal-01/#{VERSION}/base_templete.ai"
provenance["candidateAiSha256"] = EXPECTED_AI_SHA256
provenance["sourceAiUnchanged"] = true
provenance["sourceCommitBacked"] = false
provenance["sourceCommit"] = nil
provenance["transformation"] = {
  "kind" => "restore_qr_capability_without_ai_change",
  "bandOverride" => true,
  "qr" => true,
  "visualAssetChanged" => false,
  "sourceAiSha256" => EXPECTED_AI_SHA256,
  "runtimeBehavior" => {
    "selectedBand" => "import into layer 帯",
    "selectedQr" => "place into the selected band's qr_slot_meta",
    "unselectedBand" => "skip band and QR without WARN",
  },
  "regressionCause" =>
    "#{PREDECESSOR_VERSION} declared QR unsupported even though the " \
    "predecessor AI and the existing band QR slot remained compatible",
}
provenance["runtime"] = {
  **provenance.fetch("runtime"),
  "observedCommit" => RUNTIME_COMMIT,
  "worktreeClean" => true,
  "overlappingRuntimeChangesDetected" => false,
  "commonRuntimeChangedForThisVersion" => false,
  "illustratorJsxSha256" => ILLUSTRATOR_JSX_SHA256,
}
provenance["localValidation"] =
  provenance.fetch("localValidation").transform_values { "pending" }
provenance["evidence"] = {
  "root" => "work/normal-01-v308-20260804/evidence",
}
provenance["windowsVmValidation"] = "pending"
provenance["uploaded"] = false
provenance["activated"] = false
write_json(provenance_path, provenance)

temporary_dir.join("release-notes.md").write(
  <<~MARKDOWN,
    # normal-01 #{VERSION} QR復旧候補

    `#{PREDECESSOR_VERSION}` のAI・文字・写真枠・設備・レイアウト・帯機能を維持し、
    選択した帯のQR枠へQRコードを配置できるようにする。

    - AI SHA-256は`#{EXPECTED_AI_SHA256}`で前版と同一。
    - `optionalCapabilities.bandOverride=true`を維持する。
    - `optionalCapabilities.qr=true`を宣言する。
    - 帯とQRが選択された場合は帯の`qr_slot_meta`へQRを配置する。
    - 帯が選択されていない場合は帯とQRをWARNなしで正常にスキップする。
    - 共通runtimeは変更せず、検証済み`#{RUNTIME_COMMIT}`を使用する。
    - 前版、Blob、DEV DB公開行を上書きしない。
    - Blob upload、DEV DB登録、Windows VM E2E、有効化は未実施。
  MARKDOWN
)

manifest_path = temporary_dir.join("manifest.json")
manifest = read_json(manifest_path)
manifest["version"] = VERSION
manifest["sourceCommit"] = nil
manifest["sourceCommitPending"] = true
manifest["sourceAiSha256"] = EXPECTED_AI_SHA256
manifest.fetch("capabilities")["bandOverride"] = true
manifest.fetch("capabilities")["qr"] = true
manifest["files"].each_key do |filename|
  manifest["files"][filename] = sha256(temporary_dir.join(filename))
end
manifest["sidecarFiles"].each_key do |filename|
  manifest["sidecarFiles"][filename] = sha256(
    temporary_dir.join(filename),
  )
end
manifest["validation"] =
  manifest.fetch("validation").transform_values { "pending" }.merge(
    "warnings" => nil,
    "errors" => nil,
    "fallbacks" => nil,
    "publicRouteSmoke" => "not_run",
  )
manifest["releaseEligibility"] = false
manifest["releaseReady"] = false
manifest["releaseApproved"] = false
manifest["activationPerformed"] = false
manifest["uploaded"] = false
manifest["sharedRuntimeChanged"] = false
manifest["runtimeCommit"] = RUNTIME_COMMIT
manifest["illustratorJsxSha256"] = ILLUSTRATOR_JSX_SHA256
manifest["devValidationStatus"] = "source_candidate"
manifest["releaseState"] = "SOURCE_CANDIDATE"
manifest["knownGateFailures"] = [
  "sourceCommit-backed manifest validation is pending",
  "Windows DEV VM selected-band QR E2E validation is pending",
  "Windows DEV VM no-band regression is pending",
  "normal-03 strict QR-disabled regression is pending",
  "same-version user visual approval is pending",
]
write_json(manifest_path, manifest)

FileUtils.mv(temporary_dir, CANDIDATE_DIR)
puts "normal-01 #{VERSION} source candidate finalized"
puts "AI SHA-256: #{EXPECTED_AI_SHA256}"
