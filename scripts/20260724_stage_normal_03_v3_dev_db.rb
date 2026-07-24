#!/usr/bin/env ruby
# frozen_string_literal: true

# DEV接続済みの隔離APIコンテナからnormal-03 2026.07.24.3 candidateを
# 新UUID・is_active=falseで挿入する。2026.07.24.1行とactive行は変更しない。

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
PREDECESSOR_UUID = "019f727d-e018-7202-b321-979254b88c56"
PREDECESSOR_KEY = "normal-03-v1"
PREDECESSOR_VERSION = "2026.07.24.1"
PREVIOUS_CANDIDATE_UUID = "019f9375-97df-75d6-b220-3c1d3cf1be11"
PREVIOUS_CANDIDATE_KEY = "normal-03-v1-candidate-202607242"
PREVIOUS_CANDIDATE_VERSION = "2026.07.24.2"
TARGET_VERSION = "2026.07.24.3"
TARGET_KEY = "normal-03-v1-candidate-202607243"
TARGET_PREFIX = "templates/normal-03-v1-2026.07.24.3/"
REPORT_PATH = ROOT.join(
  "work/normal-03-2026.07.24.3-candidate/evidence/" \
    "dev-intake/db-stage-report.json",
)
BLOB_REPORT_PATH = ROOT.join(
  "work/normal-03-2026.07.24.3-candidate/evidence/" \
    "dev-intake/blob-stage-report.json",
)

PYTHON_INSERT = <<~'PYTHON'
  import json
  import uuid

  import app.main  # noqa: F401
  from app.core.database import SessionLocal
  from app.models.template import Template
  from app.models.template_property_photo_slot import TemplatePropertyPhotoSlot
  from app.models.template_slot_property_photo_recommendation import (
      TemplateSlotPropertyPhotoRecommendation,
  )

  predecessor_id = uuid.UUID("019f727d-e018-7202-b321-979254b88c56")
  previous_candidate_id = uuid.UUID("019f9375-97df-75d6-b220-3c1d3cf1be11")
  target_key = "normal-03-v1-candidate-202607243"
  target_version = "2026.07.24.3"
  target_prefix = "templates/normal-03-v1-2026.07.24.3/"

  def snapshot(row):
      return {
          "id": str(row.id),
          "name": row.name,
          "template_key": row.template_key,
          "version": row.version,
          "display_order": row.display_order,
          "thumbnail_url": row.thumbnail_url,
          "thumbnail_blob_key": row.thumbnail_blob_key,
          "ai_file_path": row.ai_file_path,
          "base_ai_file_path": row.base_ai_file_path,
          "text_bounds_file_path": row.text_bounds_file_path,
          "image_replace_config_file_path": row.image_replace_config_file_path,
          "price_min": row.price_min,
          "price_max": row.price_max,
          "image_slot_count": row.image_slot_count,
          "floorplan_shape": row.floorplan_shape,
          "life_info_slot_count": row.life_info_slot_count,
          "orientation": row.orientation,
          "taste": row.taste,
          "category": row.category,
          "photo_selection_mode": row.photo_selection_mode,
          "base_hue": row.base_hue,
          "supports_band_override": row.supports_band_override,
          "supports_qr": row.supports_qr,
          "is_active": row.is_active,
          "created_at": row.created_at.isoformat() if row.created_at else None,
          "updated_at": row.updated_at.isoformat() if row.updated_at else None,
      }

  with SessionLocal() as db:
      predecessor = db.get(Template, predecessor_id)
      if predecessor is None:
          raise RuntimeError("predecessor template is missing")
      previous_candidate = db.get(Template, previous_candidate_id)
      if previous_candidate is None:
          raise RuntimeError("2026.07.24.2 candidate is missing")
      before_predecessor = snapshot(predecessor)
      before_previous_candidate = snapshot(previous_candidate)
      required_predecessor = {
          "template_key": "normal-03-v1",
          "version": "2026.07.24.1",
          "is_active": False,
          "base_ai_file_path": (
              "templates/normal-03-v1-2026.07.24.1/base_templete.ai"
          ),
      }
      for key, expected in required_predecessor.items():
          if before_predecessor.get(key) != expected:
              raise RuntimeError(
                  f"predecessor mismatch: {key} "
                  f"expected={expected!r} actual={before_predecessor.get(key)!r}"
              )
      required_previous_candidate = {
          "template_key": "normal-03-v1-candidate-202607242",
          "version": "2026.07.24.2",
          "is_active": False,
          "base_ai_file_path": (
              "templates/normal-03-v1-2026.07.24.2/base_templete.ai"
          ),
      }
      for key, expected in required_previous_candidate.items():
          if before_previous_candidate.get(key) != expected:
              raise RuntimeError(
                  f"2026.07.24.2 candidate mismatch: {key} "
                  f"expected={expected!r} "
                  f"actual={before_previous_candidate.get(key)!r}"
              )
      if db.query(Template).filter(Template.template_key == target_key).first():
          raise RuntimeError("target candidate key already exists")
      target_paths = {
          "base_ai_file_path": target_prefix + "base_templete.ai",
          "text_bounds_file_path": target_prefix + "adjusted_text_bounds.json",
          "image_replace_config_file_path": (
              target_prefix + "image_replace.config.json"
          ),
          "thumbnail_blob_key": target_prefix + "thumbnail.jpg",
      }
      collision = (
          db.query(Template)
          .filter(
              (Template.base_ai_file_path == target_paths["base_ai_file_path"])
              | (
                  Template.text_bounds_file_path
                  == target_paths["text_bounds_file_path"]
              )
              | (
                  Template.image_replace_config_file_path
                  == target_paths["image_replace_config_file_path"]
              )
          )
          .first()
      )
      if collision is not None:
          raise RuntimeError(f"target version/path collision: {collision.id}")

      candidate = Template(
          name="normal-03-v1 2026.07.24.3 candidate",
          template_key=target_key,
          version=target_version,
          display_order=predecessor.display_order,
          thumbnail_url=predecessor.thumbnail_url,
          thumbnail_blob_key=target_paths["thumbnail_blob_key"],
          ai_file_path=None,
          base_ai_file_path=target_paths["base_ai_file_path"],
          text_bounds_file_path=target_paths["text_bounds_file_path"],
          image_replace_config_file_path=(
              target_paths["image_replace_config_file_path"]
          ),
          price_min=predecessor.price_min,
          price_max=predecessor.price_max,
          image_slot_count=predecessor.image_slot_count,
          floorplan_shape=predecessor.floorplan_shape,
          life_info_slot_count=predecessor.life_info_slot_count,
          orientation=predecessor.orientation,
          taste=predecessor.taste,
          category=predecessor.category,
          photo_selection_mode=predecessor.photo_selection_mode,
          base_hue=predecessor.base_hue,
          supports_band_override=False,
          supports_qr=False,
          is_active=False,
      )
      db.add(candidate)
      db.flush()

      slot_count = 0
      recommendation_count = 0
      for source_slot in predecessor.property_photo_slots:
          target_slot = TemplatePropertyPhotoSlot(
              template_id=candidate.id,
              property_photo_type_id=source_slot.property_photo_type_id,
              display_order=source_slot.display_order,
          )
          db.add(target_slot)
          db.flush()
          slot_count += 1
          for source_recommendation in source_slot.recommendations:
              db.add(
                  TemplateSlotPropertyPhotoRecommendation(
                      template_property_photo_slot_id=target_slot.id,
                      property_photo_id=source_recommendation.property_photo_id,
                      display_order=source_recommendation.display_order,
                  )
              )
              recommendation_count += 1

      db.commit()
      candidate_id = candidate.id

  with SessionLocal() as readback_db:
      predecessor = readback_db.get(Template, predecessor_id)
      previous_candidate = readback_db.get(Template, previous_candidate_id)
      candidate = readback_db.get(Template, candidate_id)
      if candidate is None:
          raise RuntimeError("candidate read-back is missing")
      after_predecessor = snapshot(predecessor)
      after_previous_candidate = snapshot(previous_candidate)
      after_candidate = snapshot(candidate)
      if before_predecessor != after_predecessor:
          raise RuntimeError("predecessor changed during candidate insertion")
      if before_previous_candidate != after_previous_candidate:
          raise RuntimeError("2026.07.24.2 candidate changed during insertion")
      expected_candidate = {
          "template_key": target_key,
          "version": target_version,
          "is_active": False,
          "base_ai_file_path": target_paths["base_ai_file_path"],
          "text_bounds_file_path": target_paths["text_bounds_file_path"],
          "image_replace_config_file_path": (
              target_paths["image_replace_config_file_path"]
          ),
          "thumbnail_blob_key": target_paths["thumbnail_blob_key"],
          "supports_band_override": False,
          "supports_qr": False,
          "image_slot_count": 4,
      }
      for key, expected in expected_candidate.items():
          if after_candidate.get(key) != expected:
              raise RuntimeError(
                  f"candidate mismatch: {key} "
                  f"expected={expected!r} actual={after_candidate.get(key)!r}"
              )
      if len(candidate.property_photo_slots) != 4:
          raise RuntimeError(
              f"candidate photo slot count={len(candidate.property_photo_slots)}"
          )
      actual_recommendation_count = sum(
          len(slot.recommendations) for slot in candidate.property_photo_slots
      )
      if actual_recommendation_count != recommendation_count:
          raise RuntimeError(
              "candidate recommendation count mismatch: "
              f"{actual_recommendation_count} != {recommendation_count}"
          )

  print(
      json.dumps(
          {
              "status": "pass",
              "candidateId": str(candidate_id),
              "beforePredecessor": before_predecessor,
              "afterPredecessor": after_predecessor,
              "beforePreviousCandidate": before_previous_candidate,
              "afterPreviousCandidate": after_previous_candidate,
              "afterCandidate": after_candidate,
              "photoSlotCount": slot_count,
              "recommendationCount": recommendation_count,
          }
      )
  )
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

def stable_snapshot(rows)
  rows.map do |row|
    row.reject { |key, _value| %w[created_at updated_at].include?(key) }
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

before_predecessor = get_json("/api/v1/templates/#{PREDECESSOR_UUID}")
abort("predecessor API precondition mismatch") unless
  before_predecessor["template_key"] == PREDECESSOR_KEY &&
    before_predecessor["version"] == PREDECESSOR_VERSION &&
    before_predecessor["is_active"] == false
before_previous_candidate = get_json(
  "/api/v1/templates/#{PREVIOUS_CANDIDATE_UUID}",
)
abort("2026.07.24.2 candidate API precondition mismatch") unless
  before_previous_candidate["template_key"] == PREVIOUS_CANDIDATE_KEY &&
    before_previous_candidate["version"] == PREVIOUS_CANDIDATE_VERSION &&
    before_previous_candidate["is_active"] == false
before_active = get_json("/api/v1/templates?is_active=true")

stdout, stderr, status = Open3.capture3(
  "docker", "exec", API_CONTAINER,
  "uv", "run", "python", "-c", PYTHON_INSERT,
)
abort("DEV DB transaction failed: #{stderr}") unless status.success?
transaction = JSON.parse(stdout)
abort("DEV DB transaction did not pass") unless transaction["status"] == "pass"

candidate_id = transaction.fetch("candidateId")
after_candidate = get_json("/api/v1/templates/#{candidate_id}")
after_predecessor = get_json("/api/v1/templates/#{PREDECESSOR_UUID}")
after_previous_candidate = get_json(
  "/api/v1/templates/#{PREVIOUS_CANDIDATE_UUID}",
)
after_active = get_json("/api/v1/templates?is_active=true")

candidate_pass =
  after_candidate["template_key"] == TARGET_KEY &&
  after_candidate["version"] == TARGET_VERSION &&
  after_candidate["is_active"] == false &&
  after_candidate["base_ai_file_path"] == "#{TARGET_PREFIX}base_templete.ai" &&
  after_candidate["text_bounds_file_path"] ==
    "#{TARGET_PREFIX}adjusted_text_bounds.json" &&
  after_candidate["image_replace_config_file_path"] ==
    "#{TARGET_PREFIX}image_replace.config.json" &&
  after_candidate["supports_band_override"] == false &&
  after_candidate["supports_qr"] == false
predecessor_unchanged =
  stable_snapshot([after_predecessor]) == stable_snapshot([before_predecessor])
previous_candidate_unchanged =
  stable_snapshot([after_previous_candidate]) ==
    stable_snapshot([before_previous_candidate])
active_unchanged =
  stable_snapshot(after_active) == stable_snapshot(before_active)
overall_pass =
  candidate_pass && predecessor_unchanged &&
    previous_candidate_unchanged && active_unchanged

report = {
  "schemaVersion" => 1,
  "generatedAt" => Time.now.iso8601,
  "status" => overall_pass ? "pass" : "fail",
  "environment" => "dev",
  "apiBaseUrl" => API_BASE_URL,
  "apiContainer" => API_CONTAINER,
  "candidateTemplateUuid" => candidate_id,
  "candidateTemplateKey" => TARGET_KEY,
  "runtimeTemplateKeyAfterApproval" => PREDECESSOR_KEY,
  "version" => TARGET_VERSION,
  "blobPrefix" => TARGET_PREFIX,
  "bundleSha256" => blob_report.fetch("bundleSha256"),
  "isActive" => after_candidate["is_active"],
  "candidateGate" => candidate_pass ? "pass" : "fail",
  "predecessorUnchanged" => predecessor_unchanged,
  "previousCandidateUnchanged" => previous_candidate_unchanged,
  "activeRowsUnchanged" => active_unchanged,
  "predecessor" => after_predecessor,
  "previousCandidate" => after_previous_candidate,
  "transactionReadBack" => transaction.fetch("afterCandidate"),
  "apiReadBack" => after_candidate,
  "photoSlotCount" => transaction.fetch("photoSlotCount"),
  "recommendationCount" => transaction.fetch("recommendationCount"),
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

puts "normal-03 2026.07.24.3 DEV DB candidate stage pass"
puts "candidate UUID: #{candidate_id}"
puts "candidate key: #{TARGET_KEY}"
puts "version: #{TARGET_VERSION}"
puts "is_active: #{after_candidate.fetch('is_active')}"
puts "predecessor unchanged: #{predecessor_unchanged}"
puts "2026.07.24.2 candidate unchanged: #{previous_candidate_unchanged}"
puts "active rows unchanged: #{active_unchanged}"
puts "report: #{REPORT_PATH}"
