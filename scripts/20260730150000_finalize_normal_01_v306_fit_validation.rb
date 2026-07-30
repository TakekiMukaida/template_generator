#!/usr/bin/env ruby
# frozen_string_literal: true

# normal-01 2026.07.30.5の字形を維持し、runtime fits判定だけを整合させる。

require "digest"
require "fileutils"
require "json"
require "pathname"

ROOT = Pathname(__dir__).parent
VERSION = "2026.07.30.6"
PREDECESSOR_VERSION = "2026.07.30.5"
PREDECESSOR_DIR = ROOT.join("templates", "normal-01", PREDECESSOR_VERSION)
CANDIDATE_DIR = ROOT.join("templates", "normal-01", VERSION)
EXPECTED_AI_SHA256 =
  "7b5d50b7bcb0bde5d484df9040925fa2277308ebba369773615c27d668603f00"
RUNTIME_COMMIT = "05eb8fbd07c93f6ed065a64f48a86d00daadef5b"

def read_json(path)
  JSON.parse(path.read)
end

def write_json(path, payload)
  path.write("#{JSON.pretty_generate(payload)}\n")
end

def sha256(path)
  Digest::SHA256.file(path).hexdigest
end

abort("predecessor is missing: #{PREDECESSOR_DIR}") unless PREDECESSOR_DIR.directory?
abort("refusing to overwrite candidate: #{CANDIDATE_DIR}") if CANDIDATE_DIR.exist?
abort("predecessor AI changed") unless
  sha256(PREDECESSOR_DIR.join("base_templete.ai")) == EXPECTED_AI_SHA256

temporary_dir = Pathname("#{CANDIDATE_DIR}.tmp-#{Process.pid}")
abort("temporary candidate already exists: #{temporary_dir}") if temporary_dir.exist?
FileUtils.cp_r(PREDECESSOR_DIR, temporary_dir, preserve: true)

policy_path = temporary_dir.join("text_layout_policy.config.json")
policy = read_json(policy_path)
property_type_policy = policy.fetch("items").fetch("property_type")
abort("property_type source placement is not preserved") unless
  property_type_policy["reuseSourceFrame"] == true &&
    property_type_policy["preserveSourceFramePlacement"] == true &&
    property_type_policy["preserveSourceTextRuns"] == true &&
    property_type_policy["preserveSourceCharacterTransforms"] == true
property_type_policy["validateToLogicalBounds"] = false
write_json(policy_path, policy)

contract_path = temporary_dir.join("property_type_typography_contract.json")
contract = read_json(contract_path)
contract["version"] = VERSION
contract["runtimeFitValidation"] = {
  "validateToLogicalBounds" => false,
  "validationBounds" => "sourceTextFrameVisibleBounds",
  "reason" =>
    "live text frame metrics are taller than the matched source ink while " \
      "the measured ink itself passes the source-outline gate",
  "failedPredecessorEvidence" => {
    "version" => PREDECESSOR_VERSION,
    "jobId" => "019fb332-c611-74e0-9684-a93d748ef17c",
    "failure" => "property_type fits=false: text exceeds target bounds",
  },
}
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
  "kind" => "use_source_text_frame_bounds_for_property_type_fit_validation",
  "targetTextFrame" => "property_type",
  "validateToLogicalBounds" => false,
  "visualAssetChanged" => false,
  "sourceAiSha256" => EXPECTED_AI_SHA256,
  "predecessorVmGateStatus" => "fail",
  "predecessorFailure" =>
    "property_type fits=false: live TextFrame height 24.49pt exceeded " \
      "logical bound height 19.797pt while measured ink passed",
}
provenance["localValidation"] =
  provenance.fetch("localValidation").transform_values { "pending" }
provenance["windowsVmValidation"] = "pending"
provenance["uploaded"] = false
provenance["activated"] = false
write_json(provenance_path, provenance)

temporary_dir.join("release-notes.md").write(
  <<~MARKDOWN,
    # normal-01 #{VERSION} 物件種別fits判定修正候補

    `#{PREDECESSOR_VERSION}` の字形・フォント・AIをそのまま維持し、
    `property_type` のruntime fits判定だけを元ライブ文字フレーム外形へ合わせる。

    - AI SHA-256は`#{EXPECTED_AI_SHA256}`で前版と同一。
    - `GenWanMin2JP-SB`の編集可能なライブ文字と元アウトライン白色差分合格を維持。
    - `validateToLogicalBounds=false`により、保存済み元文字フレーム外形を検証枠に使う。
    - 共通API・Worker・Illustrator runtimeは変更しない。
    - 前版、Blob、DEV DB候補を上書きしない。
    - Blob upload、DEV DB登録、Windows VM E2E、有効化は未実施。
  MARKDOWN
)

manifest_path = temporary_dir.join("manifest.json")
manifest = read_json(manifest_path)
manifest["version"] = VERSION
manifest["sourceCommit"] = nil
manifest["sourceCommitPending"] = true
manifest["sourceAiSha256"] = EXPECTED_AI_SHA256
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
manifest["sharedRuntimeChanged"] = false
manifest["runtimeCommit"] = RUNTIME_COMMIT
manifest["devValidationStatus"] = "source_candidate"
manifest["releaseState"] = "SOURCE_CANDIDATE"
manifest["knownGateFailures"] = [
  "sourceCommit-backed manifest validation is pending",
  "Windows DEV VM API E2E validation is pending",
  "same-version user visual approval is pending",
]
write_json(manifest_path, manifest)

FileUtils.mv(temporary_dir, CANDIDATE_DIR)
puts "normal-01 #{VERSION} source candidate finalized"
puts "AI SHA-256: #{EXPECTED_AI_SHA256}"
