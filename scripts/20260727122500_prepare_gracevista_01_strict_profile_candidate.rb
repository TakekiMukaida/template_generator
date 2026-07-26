#!/usr/bin/env ruby
# frozen_string_literal: true

# DEV現行 2026.07.22.2 のAIを変えず、strict profileを明示したsource candidateを作る。

require "digest"
require "fileutils"
require "json"

ROOT = File.expand_path("..", __dir__)
RESIDENTIAL_ROOT = File.expand_path("../residential-flyer", ROOT)
PREDECESSOR_VERSION = "2026.07.22.2"
VERSION = "2026.07.22.3"
PREDECESSOR_DIR = File.join(
  RESIDENTIAL_ROOT,
  "storage",
  "blob-assets",
  "templates",
  "gracevista-01",
  PREDECESSOR_VERSION,
)
CANDIDATE_DIR = File.join(ROOT, "templates", "gracevista-01", VERSION)
STRICT_PROFILE = "strict-named-contract-v1"
EXPECTED_AI_SHA256 =
  "ca86db899cef08040f3b9b47f001434d758e940eee222d497e048ef05a225b6e"
ADOPTED_SOURCE_COMMIT = "5b5eb65b27164afb4a190a3aa38edea643a3588a"
PRIMARY_FILES = %w[
  base_templete.ai
  image_replace.config.json
  text_layout_policy.config.json
  thumbnail.jpg
].freeze
SIDECAR_FILES = %w[
  canonical_render_contract.json
  equipment_slot_contract.json
  provenance.json
  qa/required_fonts.json
  release-notes.md
].freeze

def read_json(path)
  JSON.parse(File.read(path))
end

def write_json(path, payload)
  FileUtils.mkdir_p(File.dirname(path))
  File.write(path, "#{JSON.pretty_generate(payload)}\n")
end

def sha256(path)
  Digest::SHA256.file(path).hexdigest
end

abort("predecessor bundle is missing: #{PREDECESSOR_DIR}") unless
  File.directory?(PREDECESSOR_DIR)
abort("unexpected predecessor AI SHA-256") unless
  sha256(File.join(PREDECESSOR_DIR, "base_templete.ai")) == EXPECTED_AI_SHA256
abort("refusing to overwrite candidate: #{CANDIDATE_DIR}") if
  File.exist?(CANDIDATE_DIR)

temporary_dir = "#{CANDIDATE_DIR}.tmp-#{Process.pid}"
abort("temporary candidate exists: #{temporary_dir}") if
  File.exist?(temporary_dir)
FileUtils.mkdir_p(temporary_dir)
%w[
  base_templete.ai
  canonical_render_contract.json
  equipment_slot_contract.json
  image_replace.config.json
  thumbnail.jpg
].each do |relative_path|
  destination = File.join(temporary_dir, relative_path)
  FileUtils.mkdir_p(File.dirname(destination))
  FileUtils.cp(
    File.join(PREDECESSOR_DIR, relative_path),
    destination,
    preserve: true,
  )
end

policy = read_json(
  File.join(PREDECESSOR_DIR, "text_layout_policy.config.json"),
)
policy["runtimeProfile"] = STRICT_PROFILE
write_json(File.join(temporary_dir, "text_layout_policy.config.json"), policy)

required_fonts = read_json(
  File.join(PREDECESSOR_DIR, "qa", "required_fonts.json"),
)
required_fonts["version"] = VERSION
write_json(File.join(temporary_dir, "qa", "required_fonts.json"), required_fonts)

write_json(
  File.join(temporary_dir, "provenance.json"),
  {
    "schemaVersion" => 1,
    "templateId" => "gracevista-01",
    "version" => VERSION,
    "predecessorVersion" => PREDECESSOR_VERSION,
    "predecessorAiSha256" => EXPECTED_AI_SHA256,
    "candidateAiSha256" => EXPECTED_AI_SHA256,
    "adoptedSourceRepository" => "templete_generator",
    "adoptedSourceCommit" => ADOPTED_SOURCE_COMMIT,
    "adoptedSourcePath" =>
      "templates/gracevista-1-v1/#{PREDECESSOR_VERSION}",
    "predecessorBundlePath" =>
      "residential-flyer/storage/blob-assets/templates/gracevista-01/" \
      "#{PREDECESSOR_VERSION}",
    "templateSpecificChange" => {
      "policy" => "declare-strict-runtime-profile",
      "aiChanged" => false,
      "runtimeProfile" => STRICT_PROFILE,
    },
    "derivedBundleBuilder" =>
      "scripts/20260727123000_build_gracevista_01_strict_profile_derived.rb",
    "commonRuntimeChangedForThisVersion" => false,
    "runtimeProfile" => STRICT_PROFILE,
    "localIllustratorValidation" => "pending",
    "devVmIllustratorValidation" => "pending",
  },
)
File.write(
  File.join(temporary_dir, "release-notes.md"),
  <<~MARKDOWN,
    # gracevista-01 #{VERSION}

    - DEV現行 #{PREDECESSOR_VERSION} のAIをbyte同一で継承する。
    - source manifest・text policy・derived payloadへ
      `#{STRICT_PROFILE}` を明示する。
    - 共通API・Worker・Illustrator runtimeは変更しない。
    - strict VM回帰、300dpi目視、同一入力比較、ユーザー承認前は有効化しない。
  MARKDOWN
)

primary_hashes = PRIMARY_FILES.to_h do |relative_path|
  [relative_path, sha256(File.join(temporary_dir, relative_path))]
end
sidecar_hashes = SIDECAR_FILES.to_h do |relative_path|
  [relative_path, sha256(File.join(temporary_dir, relative_path))]
end
manifest = {
  "schemaVersion" => 1,
  "templateId" => "gracevista-01",
  "runtimeTemplateKey" => "gracevista-01",
  "version" => VERSION,
  "sourceCommit" => nil,
  "adoptedSourceCommit" => ADOPTED_SOURCE_COMMIT,
  "files" => primary_hashes,
  "sidecarFiles" => sidecar_hashes,
  "capabilities" => {
    "canonicalLogicalFields" => 16,
    "physicalTextFrames" => 16,
    "photoSlots" => 1,
    "planSlots" => 1,
    "dynamicEquipment" => true,
    "externalBandOverride" => true,
    "runtimeProfile" => STRICT_PROFILE,
  },
  "releaseEligibility" => false,
  "releaseReady" => false,
  "releaseApproved" => false,
  "activationPerformed" => false,
  "releaseState" => "SOURCE_CANDIDATE",
  "knownGateFailures" => [
    "sourceCommit-backed manifest validation is pending",
    "local and DEV strict runtime validation is pending",
    "same-version user visual approval is pending",
  ],
}
write_json(File.join(temporary_dir, "manifest.json"), manifest)

FileUtils.mkdir_p(File.dirname(CANDIDATE_DIR))
FileUtils.mv(temporary_dir, CANDIDATE_DIR)
puts "gracevista-01 #{VERSION} source candidate prepared"
puts "AI SHA-256: #{EXPECTED_AI_SHA256}"
puts "runtime profile: #{STRICT_PROFILE}"
