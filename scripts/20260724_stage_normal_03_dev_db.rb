#!/usr/bin/env ruby
# frozen_string_literal: true

# DEV接続済みの隔離APIコンテナを経由して、既存のnormal-03検証行だけを
# 2026.07.24.1へ更新する。is_active=falseを維持し、別接続のAPI read-backと
# 公開行不変を確認する。

require "digest"
require "fileutils"
require "json"
require "net/http"
require "open3"
require "pathname"
require "time"
require "uri"

ROOT = Pathname.new(__dir__).parent.expand_path
API_BASE_URL = "http://localhost:8080"
API_CONTAINER = "normal03-isolated-api"
TEMPLATE_UUID = "019f727d-e018-7202-b321-979254b88c56"
TARGET_VERSION = "2026.07.24.1"
TARGET_PREFIX = "templates/normal-03-v1-2026.07.24.1/"
REPORT_PATH = ROOT.join(
  "work/normal-03-2026.07.24.1-dev-candidate/evidence/" \
    "dev-intake/db-stage-report.json",
)
BLOB_REPORT_PATH = ROOT.join(
  "work/normal-03-2026.07.24.1-dev-candidate/evidence/" \
    "dev-intake/blob-stage-report.json",
)
EXPECTED_BEFORE = {
  "id" => TEMPLATE_UUID,
  "template_key" => "normal-03-v1",
  "version" => "2026.07.22.2",
  "is_active" => false,
  "base_ai_file_path" =>
    "templates/normal-03-v1-2026.07.22.2/base_templete.ai",
  "text_bounds_file_path" =>
    "templates/normal-03-v1-2026.07.22.2/adjusted_text_bounds.json",
  "image_replace_config_file_path" =>
    "templates/normal-03-v1-2026.07.22.2/image_replace.config.json",
  "thumbnail_blob_key" =>
    "templates/normal-03-v1-2026.07.22.2/thumbnail.jpg",
}.freeze
EXPECTED_AFTER = {
  "id" => TEMPLATE_UUID,
  "template_key" => "normal-03-v1",
  "version" => TARGET_VERSION,
  "is_active" => false,
  "base_ai_file_path" => "#{TARGET_PREFIX}base_templete.ai",
  "text_bounds_file_path" => "#{TARGET_PREFIX}adjusted_text_bounds.json",
  "image_replace_config_file_path" =>
    "#{TARGET_PREFIX}image_replace.config.json",
  "thumbnail_blob_key" => "#{TARGET_PREFIX}thumbnail.jpg",
}.freeze

PYTHON_UPDATE = <<~'PYTHON'
  import json
  import uuid

  # FastAPIのroute importを通し、relationshipを含む全ORM modelをregistryへ登録する。
  import app.main  # noqa: F401
  from app.core.database import SessionLocal
  from app.models.template import Template

  template_id = uuid.UUID("019f727d-e018-7202-b321-979254b88c56")
  expected_before = {
      "template_key": "normal-03-v1",
      "version": "2026.07.22.2",
      "is_active": False,
      "base_ai_file_path": "templates/normal-03-v1-2026.07.22.2/base_templete.ai",
      "text_bounds_file_path": "templates/normal-03-v1-2026.07.22.2/adjusted_text_bounds.json",
      "image_replace_config_file_path": "templates/normal-03-v1-2026.07.22.2/image_replace.config.json",
      "thumbnail_blob_key": "templates/normal-03-v1-2026.07.22.2/thumbnail.jpg",
  }
  target = {
      "version": "2026.07.24.1",
      "is_active": False,
      "base_ai_file_path": "templates/normal-03-v1-2026.07.24.1/base_templete.ai",
      "text_bounds_file_path": "templates/normal-03-v1-2026.07.24.1/adjusted_text_bounds.json",
      "image_replace_config_file_path": "templates/normal-03-v1-2026.07.24.1/image_replace.config.json",
      "thumbnail_blob_key": "templates/normal-03-v1-2026.07.24.1/thumbnail.jpg",
      "supports_band_override": False,
      "supports_qr": False,
  }

  def snapshot(row):
      return {
          "id": str(row.id),
          "name": row.name,
          "template_key": row.template_key,
          "version": row.version,
          "is_active": row.is_active,
          "base_ai_file_path": row.base_ai_file_path,
          "text_bounds_file_path": row.text_bounds_file_path,
          "image_replace_config_file_path": row.image_replace_config_file_path,
          "thumbnail_blob_key": row.thumbnail_blob_key,
          "supports_band_override": row.supports_band_override,
          "supports_qr": row.supports_qr,
          "updated_at": row.updated_at.isoformat() if row.updated_at else None,
      }

  with SessionLocal() as db:
      row = db.get(Template, template_id)
      if row is None:
          raise RuntimeError("target template is missing")
      before = snapshot(row)
      for key, expected in expected_before.items():
          if before.get(key) != expected:
              raise RuntimeError(
                  f"precondition mismatch: {key} expected={expected!r} "
                  f"actual={before.get(key)!r}"
              )
      collision = (
          db.query(Template)
          .filter(Template.id != template_id)
          .filter(
              (Template.base_ai_file_path == target["base_ai_file_path"])
              | (Template.text_bounds_file_path == target["text_bounds_file_path"])
              | (
                  Template.image_replace_config_file_path
                  == target["image_replace_config_file_path"]
              )
          )
          .first()
      )
      if collision is not None:
          raise RuntimeError(f"target version/path collision: {collision.id}")
      for key, value in target.items():
          setattr(row, key, value)
      db.add(row)
      db.commit()

  with SessionLocal() as readback_db:
      readback = readback_db.get(Template, template_id)
      if readback is None:
          raise RuntimeError("read-back target is missing")
      after = snapshot(readback)
      for key, expected in target.items():
          if after.get(key) != expected:
              raise RuntimeError(
                  f"read-back mismatch: {key} expected={expected!r} "
                  f"actual={after.get(key)!r}"
              )

  print(json.dumps({"status": "pass", "before": before, "after": after}))
PYTHON

def write_json(path, payload)
  FileUtils.mkdir_p(path.dirname)
  File.write(path, JSON.pretty_generate(payload) + "\n")
end

def get_json(path)
  uri = URI.join(API_BASE_URL, path)
  response = Net::HTTP.start(
    uri.hostname,
    uri.port,
    open_timeout: 10,
    read_timeout: 60,
  ) { |http| http.get(uri.request_uri) }
  raise "GET #{path} failed: HTTP #{response.code} #{response.body}" unless
    response.is_a?(Net::HTTPSuccess)

  JSON.parse(response.body)
end

def exact_subset?(actual, expected)
  expected.all? { |key, value| actual[key] == value }
end

def stable_snapshot(rows)
  rows.map do |row|
    row.reject { |key, _value| key == "updated_at" }
  end.sort_by { |row| row.fetch("id") }
end

abort("Blob stage report is missing: #{BLOB_REPORT_PATH}") unless
  BLOB_REPORT_PATH.file?
abort("refusing to overwrite existing DB report: #{REPORT_PATH}") if
  REPORT_PATH.exist?
blob_report = JSON.parse(BLOB_REPORT_PATH.read)
abort("Blob stage is not passing") unless
  blob_report["status"] == "pass" &&
    blob_report["prefix"] == TARGET_PREFIX &&
    blob_report["readBackComplete"] == true

before_target = get_json("/api/v1/templates/#{TEMPLATE_UUID}")
abort("DEV DB precondition mismatch") unless
  exact_subset?(before_target, EXPECTED_BEFORE)
before_active = get_json("/api/v1/templates?is_active=true")
before_inactive = get_json("/api/v1/templates?is_active=false")
before_other_inactive = before_inactive.reject { |row| row["id"] == TEMPLATE_UUID }

stdout, stderr, status = Open3.capture3(
  "docker", "exec", API_CONTAINER,
  "uv", "run", "python", "-c", PYTHON_UPDATE,
)
abort("DEV DB transaction failed: #{stderr}") unless status.success?
transaction = JSON.parse(stdout)
abort("DEV DB transaction did not pass") unless transaction["status"] == "pass"

after_target = get_json("/api/v1/templates/#{TEMPLATE_UUID}")
after_active = get_json("/api/v1/templates?is_active=true")
after_inactive = get_json("/api/v1/templates?is_active=false")
after_other_inactive = after_inactive.reject { |row| row["id"] == TEMPLATE_UUID }

target_pass = exact_subset?(after_target, EXPECTED_AFTER)
active_unchanged = stable_snapshot(after_active) == stable_snapshot(before_active)
other_inactive_unchanged =
  stable_snapshot(after_other_inactive) == stable_snapshot(before_other_inactive)
overall_pass = target_pass && active_unchanged && other_inactive_unchanged

report = {
  "schemaVersion" => 1,
  "generatedAt" => Time.now.iso8601,
  "status" => overall_pass ? "pass" : "fail",
  "environment" => "dev",
  "apiBaseUrl" => API_BASE_URL,
  "apiContainer" => API_CONTAINER,
  "templateUuid" => TEMPLATE_UUID,
  "templateKey" => "normal-03-v1",
  "version" => TARGET_VERSION,
  "blobPrefix" => TARGET_PREFIX,
  "bundleSha256" => blob_report.fetch("bundleSha256"),
  "isActive" => after_target["is_active"],
  "targetGate" => target_pass ? "pass" : "fail",
  "activeRowsUnchanged" => active_unchanged,
  "otherInactiveRowsUnchanged" => other_inactive_unchanged,
  "beforeTarget" => before_target,
  "transactionReadBack" => transaction.fetch("after"),
  "apiReadBack" => after_target,
  "activeTemplateIdsBefore" => before_active.map { |row| row.fetch("id") }.sort,
  "activeTemplateIdsAfter" => after_active.map { |row| row.fetch("id") }.sort,
  "activeSnapshotSha256Before" =>
    Digest::SHA256.hexdigest(JSON.generate(stable_snapshot(before_active))),
  "activeSnapshotSha256After" =>
    Digest::SHA256.hexdigest(JSON.generate(stable_snapshot(after_active))),
  "prodTouched" => false,
}
write_json(REPORT_PATH, report)
abort("DEV DB stage read-back failed: #{REPORT_PATH}") unless overall_pass

puts "normal-03 DEV DB stage pass"
puts "template UUID: #{TEMPLATE_UUID}"
puts "version: #{TARGET_VERSION}"
puts "is_active: #{after_target.fetch('is_active')}"
puts "active rows unchanged: #{active_unchanged}"
puts "report: #{REPORT_PATH}"
