#!/usr/bin/env ruby
# frozen_string_literal: true

require "digest"
require "json"
require "open3"

ROOT_DIR = File.expand_path("..", __dir__)
REQUIRED_FILENAMES = %w[
  base_templete.ai
  text_layout_policy.config.json
  image_replace.config.json
  thumbnail.jpg
].freeze

def valid_sha256?(value)
  value.is_a?(String) && value.match?(/\A[0-9a-f]{64}\z/)
end

def commit_exists?(source_commit)
  _stdout, _stderr, status = Open3.capture3(
    "git",
    "cat-file",
    "-e",
    "#{source_commit}^{commit}",
    chdir: ROOT_DIR,
  )
  status.success?
end

def committed_sha256(source_commit, relative_path)
  stdout, _stderr, status = Open3.capture3(
    "git",
    "show",
    "#{source_commit}:#{relative_path}",
    chdir: ROOT_DIR,
  )
  return nil unless status.success?

  lfs_oid = stdout.match(/^oid sha256:([0-9a-f]{64})$/)
  return lfs_oid[1] if lfs_oid

  Digest::SHA256.hexdigest(stdout)
end

def validate_committed_asset(bundle_directory:, filename:, expected_sha256:, source_commit_exists:, source_commit:)
  errors = []
  asset_path = File.join(bundle_directory, filename)
  unless File.file?(asset_path)
    errors << "#{filename}がありません"
    return errors
  end
  unless valid_sha256?(expected_sha256)
    errors << "#{filename}のSHA-256形式が不正です"
    return errors
  end

  actual_sha256 = Digest::SHA256.file(asset_path).hexdigest
  errors << "#{filename}のSHA-256が一致しません" unless actual_sha256 == expected_sha256

  return errors unless source_commit_exists

  relative_asset_path = asset_path.delete_prefix("#{ROOT_DIR}/")
  source_sha256 = committed_sha256(source_commit, relative_asset_path)
  if source_sha256.nil?
    errors << "#{filename}がsourceCommitに存在しません"
  elsif source_sha256 != expected_sha256
    errors << "#{filename}がsourceCommitの内容と一致しません"
  end
  errors
end

def validate_bundle(manifest_path)
  bundle_directory = File.dirname(manifest_path)
  version = File.basename(bundle_directory)
  template_id = File.basename(File.dirname(bundle_directory))
  manifest = JSON.parse(File.read(manifest_path))
  errors = []

  errors << "templateIdがディレクトリ名と一致しません" unless manifest["templateId"] == template_id
  errors << "versionがディレクトリ名と一致しません" unless manifest["version"] == version
  errors << "schemaVersionは1である必要があります" unless manifest["schemaVersion"] == 1

  source_commit = manifest["sourceCommit"]
  source_commit_exists = false
  unless source_commit.is_a?(String) && source_commit.match?(/\A[0-9a-f]{40}\z/)
    errors << "sourceCommitは40桁のcommit SHAである必要があります"
  else
    source_commit_exists = commit_exists?(source_commit)
    errors << "sourceCommitがGit履歴に存在しません" unless source_commit_exists
  end

  files = manifest["files"]
  unless files.is_a?(Hash)
    errors << "filesがありません"
    return errors
  end

  REQUIRED_FILENAMES.each do |filename|
    expected_sha256 = files[filename]
    errors.concat(
      validate_committed_asset(
        bundle_directory: bundle_directory,
        filename: filename,
        expected_sha256: expected_sha256,
        source_commit_exists: source_commit_exists,
        source_commit: source_commit,
      ),
    )
  end

  unexpected_filenames = files.keys - REQUIRED_FILENAMES
  errors << "filesに未定義の項目があります: #{unexpected_filenames.join(', ')}" unless unexpected_filenames.empty?

  sidecar_files = manifest.fetch("sidecarFiles", {})
  unless sidecar_files.is_a?(Hash)
    errors << "sidecarFilesはJSON objectである必要があります"
    return errors
  end

  sidecar_files.each do |filename, expected_sha256|
    unless filename.is_a?(String) && File.basename(filename) == filename && !filename.empty?
      errors << "sidecarFilesのファイル名が不正です: #{filename.inspect}"
      next
    end
    if REQUIRED_FILENAMES.include?(filename) || filename == "manifest.json"
      errors << "sidecarFilesに予約済みファイル名があります: #{filename}"
      next
    end

    errors.concat(
      validate_committed_asset(
        bundle_directory: bundle_directory,
        filename: filename,
        expected_sha256: expected_sha256,
        source_commit_exists: source_commit_exists,
        source_commit: source_commit,
      ),
    )
  end
  errors
rescue JSON::ParserError => e
  ["manifest.jsonが不正なJSONです: #{e.message}"]
end

manifest_paths = if ARGV.empty?
                   Dir.glob(File.join(ROOT_DIR, "templates", "*", "*", "manifest.json")).sort
                 else
                   ARGV.map { |path| File.expand_path(path, ROOT_DIR) }
                 end

if manifest_paths.empty?
  warn "検証対象のmanifest.jsonがありません"
  exit 1
end

failed = false
manifest_paths.each do |manifest_path|
  relative_path = manifest_path.delete_prefix("#{ROOT_DIR}/")
  errors = validate_bundle(manifest_path)
  if errors.empty?
    puts "OK: #{relative_path}"
    next
  end

  failed = true
  warn "NG: #{relative_path}"
  errors.each { |error| warn "  - #{error}" }
end

exit(failed ? 1 : 0)
