#!/usr/bin/env ruby
# frozen_string_literal: true

# normal-03 2026.07.24.3の検証済みbundleだけを空のDEV Blob prefixへ
# overwriteなしで配置し、全fileをread-backしてSHA-256を照合する。

require "digest"
require "fileutils"
require "json"
require "open3"
require "pathname"
require "tmpdir"
require "time"

ROOT = Pathname.new(__dir__).parent.expand_path
RESIDENTIAL_ROOT = ROOT.parent.join("residential-flyer")
require RESIDENTIAL_ROOT.join("scripts/vm_test/lib/adhoc_vm").to_s

VERSION = "2026.07.24.3"
BUNDLE_DIR = ROOT.join(
  "work/normal-03-2026.07.24.3-candidate/dev-bundle-final",
)
MANIFEST_PATH = BUNDLE_DIR.join("manifest.json")
PREFIX = "templates/normal-03-v1-2026.07.24.3/"
REPORT_PATH = ROOT.join(
  "work/normal-03-2026.07.24.3-candidate/evidence/" \
    "dev-intake/blob-stage-report.json",
)
CONTENT_TYPES = {
  ".ai" => "application/postscript",
  ".json" => "application/json",
  ".jpg" => "image/jpeg",
  ".png" => "image/png",
  ".pdf" => "application/pdf",
}.freeze

def write_json(path, payload)
  FileUtils.mkdir_p(path.dirname)
  File.write(path, JSON.pretty_generate(payload) + "\n")
end

def sha256(path)
  Digest::SHA256.file(path).hexdigest
end

def run!(*command)
  stdout, stderr, status = Open3.capture3(*command)
  return stdout if status.success?

  raise "command failed: #{command.take(4).join(' ')}: #{stderr}"
end

abort("DEV bundle is missing: #{BUNDLE_DIR}") unless BUNDLE_DIR.directory?
abort("DEV manifest is missing: #{MANIFEST_PATH}") unless MANIFEST_PATH.file?
abort("refusing to overwrite existing report: #{REPORT_PATH}") if
  REPORT_PATH.exist?

manifest = JSON.parse(MANIFEST_PATH.read)
abort("template mismatch") unless manifest["templateId"] == "normal-03-v1"
abort("version mismatch") unless manifest["version"] == VERSION
abort("bundle is not at GENERATOR_VISUAL_PASS") unless
  manifest["releaseState"] == "GENERATOR_VISUAL_PASS"
abort("local Illustrator validation is not passing") unless
  manifest.dig("localIllustratorValidation", "status") == "pass"
abort("DEV VM Illustrator validation is not passing") unless
  manifest.dig("devVmIllustratorValidation", "status") == "pass"
abort("point background validation is not passing") unless
  manifest.dig("pointBackgroundValidation", "status") == "pass"
abort("unsafe release flags") unless
  manifest["releaseApproved"] == false &&
    manifest["activationPerformed"] == false

file_hashes = manifest.fetch("files")
  .merge(manifest.fetch("sidecarFiles"))
  .merge(manifest.fetch("derivedFiles"))
file_hashes["manifest.json"] = sha256(MANIFEST_PATH)
file_hashes.each do |relative_path, expected_sha256|
  path = BUNDLE_DIR.join(relative_path)
  abort("bundle file is missing: #{path}") unless path.file?
  abort("local SHA-256 mismatch: #{relative_path}") unless
    sha256(path) == expected_sha256
end

account, container = AdhocVm.resolve_storage("dev")
before_names = AdhocVm.blob_list_names(account, container, PREFIX)
abort("DEV prefix is not empty: #{before_names.join(',')}") unless
  before_names.empty?

uploaded = []
read_back = []
status = "fail"
error_message = nil
started_at = Time.now

begin
  file_hashes.sort.each do |relative_path, expected_sha256|
    source_path = BUNDLE_DIR.join(relative_path)
    blob_name = "#{PREFIX}#{relative_path}"
    content_type = CONTENT_TYPES.fetch(
      source_path.extname,
      "application/octet-stream",
    )
    run!(
      "az", "storage", "blob", "upload",
      "--auth-mode", "login",
      "--account-name", account,
      "--container-name", container,
      "--name", blob_name,
      "--file", source_path.to_s,
      "--content-type", content_type,
      "--overwrite", "false",
      "--only-show-errors",
      "--output", "none",
    )
    uploaded << {
      "blobName" => blob_name,
      "sha256" => expected_sha256,
      "size" => source_path.size,
      "contentType" => content_type,
    }
  end

  after_names = AdhocVm.blob_list_names(account, container, PREFIX)
  expected_names = file_hashes.keys.map do |relative_path|
    "#{PREFIX}#{relative_path}"
  end.sort
  raise "DEV prefix file set mismatch" unless
    after_names.sort == expected_names

  Dir.mktmpdir("normal03-v3-dev-readback-") do |tmpdir|
    file_hashes.sort.each do |relative_path, expected_sha256|
      destination = File.join(tmpdir, relative_path)
      FileUtils.mkdir_p(File.dirname(destination))
      blob_name = "#{PREFIX}#{relative_path}"
      run!(
        "az", "storage", "blob", "download",
        "--auth-mode", "login",
        "--account-name", account,
        "--container-name", container,
        "--name", blob_name,
        "--file", destination,
        "--overwrite", "false",
        "--only-show-errors",
        "--output", "none",
      )
      actual_sha256 = sha256(destination)
      raise "DEV read-back SHA-256 mismatch: #{relative_path}" unless
        actual_sha256 == expected_sha256
      read_back << {
        "blobName" => blob_name,
        "sha256" => actual_sha256,
        "size" => File.size(destination),
      }
    end
  end
  status = "pass"
rescue StandardError => error
  error_message = "#{error.class}: #{error.message}"
ensure
  final_names = AdhocVm.blob_list_names(account, container, PREFIX)
  write_json(
    REPORT_PATH,
    {
      "schemaVersion" => 1,
      "generatedAt" => Time.now.iso8601,
      "startedAt" => started_at.iso8601,
      "status" => status,
      "environment" => "dev",
      "storageAccount" => account,
      "container" => container,
      "prefix" => PREFIX,
      "templateId" => manifest.fetch("templateId"),
      "version" => manifest.fetch("version"),
      "sourceCommit" => manifest.fetch("sourceCommit"),
      "sourceManifestCommit" => manifest.fetch("sourceManifestCommit"),
      "bundleSha256" => manifest.fetch("bundleSha256"),
      "sourceAiSha256" => manifest.dig("files", "base_templete.ai"),
      "beforeNames" => before_names,
      "expectedFileCount" => file_hashes.length,
      "finalFileCount" => final_names.length,
      "finalNames" => final_names.sort,
      "uploaded" => uploaded,
      "readBack" => read_back,
      "readBackComplete" => read_back.length == file_hashes.length,
      "overwrite" => false,
      "error" => error_message,
      "prodTouched" => false,
    },
  )
end

abort("DEV Blob stage failed: #{error_message}; report=#{REPORT_PATH}") unless
  status == "pass"

puts "normal-03 2026.07.24.3 DEV Blob stage pass"
puts "prefix: #{PREFIX}"
puts "files: #{file_hashes.length}"
puts "bundle SHA-256: #{manifest.fetch('bundleSha256')}"
puts "report: #{REPORT_PATH}"
