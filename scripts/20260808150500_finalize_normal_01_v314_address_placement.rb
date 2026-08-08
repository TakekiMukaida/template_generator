# frozen_string_literal: true

# v313のAIを変えず、住所配置で拡張済み論理枠を使う後続候補を確定する。

require "digest"
require "json"
require "pathname"

ROOT = Pathname.new(__dir__).join("..").expand_path
RESIDENTIAL_ROOT = ROOT.join("../residential-flyer").expand_path
VERSION = "2026.08.08.2"
PREDECESSOR_VERSION = "2026.08.08.1"
EXPECTED_AI_SHA256 =
  "f8f7f304640714480d71f6f3ace88228ca8f67623c1eb6e0e491236e569fe215"
TARGET_DIR = ROOT.join("templates/normal-01", VERSION)
PREDECESSOR_DIR = ROOT.join("templates/normal-01", PREDECESSOR_VERSION)
EXPERIMENT_RUN_ID = "20260808045732-25226b"
EXPERIMENT_OUTPUT = RESIDENTIAL_ROOT.join(
  "outputs/illustrator-adhoc", EXPERIMENT_RUN_ID, "adjusted_text_bounds.json",
)

def read_json(path)
  JSON.parse(path.read)
end

def write_json(path, payload)
  path.write("#{JSON.pretty_generate(payload)}\n")
end

def sha256(path)
  Digest::SHA256.file(path).hexdigest
end

[TARGET_DIR, PREDECESSOR_DIR, EXPERIMENT_OUTPUT].each do |path|
  raise "required input is missing: #{path}" unless path.exist?
end
raise "candidate AI changed" unless
  sha256(TARGET_DIR.join("base_templete.ai")) == EXPECTED_AI_SHA256 &&
    sha256(PREDECESSOR_DIR.join("base_templete.ai")) == EXPECTED_AI_SHA256

experiment = read_json(EXPERIMENT_OUTPUT).dig("items", "address")
raise "address experiment did not fit" unless
  experiment["fits"] == true && experiment.dig("validation", "fits") == true
raise "address experiment used an unexpected validation width" unless
  experiment.dig("validationBounds", "width") == 91.659
raise "address experiment used an unexpected minimum size" unless
  experiment.dig("appliedStyle", "layoutPolicy", "minSize") == 7

policy_path = TARGET_DIR.join("text_layout_policy.config.json")
policy = read_json(policy_path)
address_policy = policy.dig("derivedItems", "address")
raise "predecessor policy was already changed" unless
  address_policy["preserveSourceFramePlacement"] == true
address_policy["preserveSourceFramePlacement"] = false
write_json(policy_path, policy)

equipment_path = TARGET_DIR.join("equipment_slot_contract.json")
equipment = read_json(equipment_path)
equipment["version"] = VERSION
write_json(equipment_path, equipment)

provenance_path = TARGET_DIR.join("provenance.json")
provenance = read_json(provenance_path)
provenance["version"] = VERSION
provenance["predecessorVersion"] = PREDECESSOR_VERSION
provenance["sourceAi"] =
  "templates/normal-01/#{PREDECESSOR_VERSION}/base_templete.ai"
provenance["sourceAiSha256"] = EXPECTED_AI_SHA256
provenance["candidateAi"] = "templates/normal-01/#{VERSION}/base_templete.ai"
provenance["candidateAiSha256"] = EXPECTED_AI_SHA256
provenance["sourceAiUnchanged"] = true
provenance["sourceCommitBacked"] = false
provenance["sourceCommit"] = nil
provenance["transformation"] = {
  "kind" => "use_widened_address_logical_bound_for_runtime_placement",
  "addressPreserveSourceFramePlacementBefore" => true,
  "addressPreserveSourceFramePlacementAfter" => false,
  "addressLogicalBoundWidth" => 91.659,
  "addressMinimumFontSize" => 7,
  "candidateAiBytes" => TARGET_DIR.join("base_templete.ai").size,
  "candidateAiUnchanged" => true,
  "sharedRuntimeChanged" => false,
}
provenance["localValidation"] = {
  "releaseContract" => "pass",
  "authoringAiInheritedUnchanged" => "pass",
  "strictIllustratorAuditInheritedFromIdenticalAi" => "pass",
  "addressPlacementWindowsVmExperiment" => "pass",
  "addressPlacementWindowsVmRunId" => EXPERIMENT_RUN_ID,
  "addressPlacementWindowsVmFits" => true,
  "addressPlacementWindowsVmOverflow" => 0,
  "namedContractBuild" => "pending",
  "windowsVmMultiPropertyFixtures" => "pending",
  "windowsVmEquipmentFixtures" => "pending",
  "webApplicationE2e" => "pending",
  "visualApproval" => "pending",
}
provenance["evidence"] = {
  "runtimeExperimentRepository" => "residential-flyer",
  "runtimeExperiment" =>
    "outputs/illustrator-adhoc/#{EXPERIMENT_RUN_ID}/adjusted_text_bounds.json",
}
provenance["windowsVmValidation"] = "pending"
provenance["uploaded"] = false
provenance["activated"] = false
write_json(provenance_path, provenance)

TARGET_DIR.join("release-notes.md").write(<<~MARKDOWN)
  # normal-01 #{VERSION} 住所配置修正候補

  `#{PREDECESSOR_VERSION}`を上書きせず、拡張済み住所枠をruntime配置にも使用する。

  - `address.preserveSourceFramePlacement`を`true`から`false`へ変更する。
  - 91.659ptの論理枠と7ptの最小文字サイズは変更しない。
  - AIはSHA-256 `#{EXPECTED_AI_SHA256}`のまま変更しない。
  - Windows実験`#{EXPERIMENT_RUN_ID}`で京都の長住所が7.75pt、overflow 0、`fits=true`になった。
  - 共通API、Worker、Illustrator runtimeは変更しない。
  - 実物件PDF 5件、設備matrix、Web E2E、視覚承認、DEV有効化は未実施。
MARKDOWN

manifest_path = TARGET_DIR.join("manifest.json")
manifest = read_json(manifest_path)
manifest["version"] = VERSION
manifest["sourceCommit"] = nil
manifest["sourceCommitPending"] = true
manifest["sourceAiSha256"] = EXPECTED_AI_SHA256
manifest["releaseEligibility"] = false
manifest["releaseReady"] = false
manifest["releaseApproved"] = false
manifest["activationPerformed"] = false
manifest["uploaded"] = false
manifest["sharedRuntimeChanged"] = false
manifest["devValidationStatus"] = "source_candidate"
manifest["releaseState"] = "SOURCE_CANDIDATE"
manifest["validation"]["namedContractBuild"] = "pending"
manifest["validation"]["multiPropertyFixtures"] = "pending"
manifest["validation"]["windowsVmIllustrator"] = "pending"
manifest["validation"]["publicRouteSmoke"] = "not_run"
manifest["knownGateFailures"] = [
  "source commit pinning is pending",
  "named-contract build is pending",
  "Windows DEV VM multi-property and equipment runtime E2E are pending",
  "same-version user visual approval is pending",
  "same-version DEV activation approval is pending",
]
manifest.fetch("files").keys.each do |filename|
  manifest["files"][filename] = sha256(TARGET_DIR.join(filename))
end
manifest.fetch("sidecarFiles").keys.each do |filename|
  manifest["sidecarFiles"][filename] = sha256(TARGET_DIR.join(filename))
end
write_json(manifest_path, manifest)

puts JSON.pretty_generate(
  "status" => "source_candidate_finalized",
  "version" => VERSION,
  "candidateAiSha256" => EXPECTED_AI_SHA256,
  "addressPreserveSourceFramePlacement" => false,
  "experimentRunId" => EXPERIMENT_RUN_ID,
  "sourceCommitPending" => true,
)
