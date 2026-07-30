#!/usr/bin/env ruby
# frozen_string_literal: true

# normal-01 2026.07.31.1で帯overrideを復旧する。

require "digest"
require "fileutils"
require "json"
require "pathname"

ROOT = Pathname(__dir__).parent
VERSION = "2026.07.31.1"
PREDECESSOR_VERSION = "2026.07.30.6"
PREDECESSOR_DIR = ROOT.join("templates", "normal-01", PREDECESSOR_VERSION)
CANDIDATE_DIR = ROOT.join("templates", "normal-01", VERSION)
EXPECTED_AI_SHA256 =
  "7b5d50b7bcb0bde5d484df9040925fa2277308ebba369773615c27d668603f00"
RUNTIME_COMMIT = "972f92308047d710f9bd5177b26145d2f2467fe4"
ILLUSTRATOR_JSX_SHA256 =
  "f81d0aacde53188ce1f6105519c504b59085d158d778cdc74f9a0419dc9cd891"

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
contract.fetch("optionalCapabilities")["bandOverride"] = true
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
  "kind" => "enable_optional_band_override",
  "bandOverride" => true,
  "visualAssetChanged" => false,
  "sourceAiSha256" => EXPECTED_AI_SHA256,
  "runtimeBehavior" => {
    "selectedBand" => "import into layer 帯",
    "unselectedBand" => "skip without WARN",
  },
  "regressionCause" =>
    "v304 disabled the template capability to suppress a missing optional " \
    "asset warning, which also blocked selected band assets",
}
provenance["runtime"] = {
  **provenance.fetch("runtime"),
  "observedCommit" => RUNTIME_COMMIT,
  "worktreeClean" => true,
  "overlappingRuntimeChangesDetected" => false,
  "commonRuntimeChangedForThisVersion" => true,
  "illustratorJsxSha256" => ILLUSTRATOR_JSX_SHA256,
}
provenance["localValidation"] =
  provenance.fetch("localValidation").transform_values { "pending" }
provenance["evidence"] = {
  "root" => "work/normal-01-v307-20260731/evidence",
}
provenance["windowsVmValidation"] = "pending"
provenance["uploaded"] = false
provenance["activated"] = false
write_json(provenance_path, provenance)

temporary_dir.join("release-notes.md").write(
  <<~MARKDOWN,
    # normal-01 #{VERSION} 帯override復旧候補

    `#{PREDECESSOR_VERSION}` のAI・文字・写真枠・設備・レイアウトを維持し、
    選択した帯AIを最終出力へ配置できるようにする。

    - AI SHA-256は`#{EXPECTED_AI_SHA256}`で前版と同一。
    - `optionalCapabilities.bandOverride=true`を宣言する。
    - 帯AIが選択されていない場合はWARNなしで正常にスキップする。
    - 帯AIが選択された場合は既存の`帯`レイヤーへ配置する。
    - 共通runtimeは`#{RUNTIME_COMMIT}`へ更新する。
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
manifest["files"].each_key do |filename|
  manifest["files"][filename] = sha256(temporary_dir.join(filename))
end
manifest["sidecarFiles"].each_key do |filename|
  manifest["sidecarFiles"][filename] = sha256(temporary_dir.join(filename))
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
manifest["sharedRuntimeChanged"] = true
manifest["runtimeCommit"] = RUNTIME_COMMIT
manifest["illustratorJsxSha256"] = ILLUSTRATOR_JSX_SHA256
manifest["devValidationStatus"] = "source_candidate"
manifest["releaseState"] = "SOURCE_CANDIDATE"
manifest["knownGateFailures"] = [
  "sourceCommit-backed manifest validation is pending",
  "Windows DEV VM API E2E validation is pending",
  "normal-03 strict and demo-standard legacy runtime regression is pending",
  "same-version user visual approval is pending",
]
write_json(manifest_path, manifest)

FileUtils.mv(temporary_dir, CANDIDATE_DIR)
puts "normal-01 #{VERSION} source candidate finalized"
puts "AI SHA-256: #{EXPECTED_AI_SHA256}"
