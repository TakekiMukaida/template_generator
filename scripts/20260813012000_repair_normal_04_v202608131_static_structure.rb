#!/usr/bin/env ruby
# frozen_string_literal: true

# normal-04候補のfresh strict auditで確定した構造issueだけを1回の保存で修復する。
require "digest"
require "fileutils"
require "json"
require "open3"
require "pathname"
require_relative "lib/20260813010000_normal_04_v202608131_source_release"

ROOT = Pathname.new(__dir__).join("..").expand_path
CONFIG = Normal04V202608131SourceRelease.config.freeze
CANDIDATE_DIRECTORY = ROOT.join(
  "templates",
  CONFIG.fetch("templateId"),
  CONFIG.fetch("version"),
)
CANDIDATE_AI = CANDIDATE_DIRECTORY.join("base_templete.ai")
WORK_DIRECTORY = ROOT.join("work/normal-04-v202608131/static-repair")
REPAIR_JSX = WORK_DIRECTORY.join("repair-static-structure.jsx")
REPAIR_REPORT = WORK_DIRECTORY.join("repair-static-structure.json")
EXPECTED_BEFORE_SHA256 =
  Normal04V202608131SourceRelease::AUTHORITATIVE_SOURCE_AI_SHA256

def escape_apple_script_string(value)
  value.to_s.gsub("\\", "\\\\").gsub('"', '\\"')
end

def execute_illustrator!(jsx_path)
  escaped_jsx = escape_apple_script_string(jsx_path)
  apple_script = <<~APPLESCRIPT
    with timeout of 1200 seconds
      tell application id "com.adobe.illustrator" to do javascript (POSIX file "#{escaped_jsx}")
    end timeout
  APPLESCRIPT
  output, error, status = Open3.capture3("osascript", "-e", apple_script)
  raise "Illustrator repair failed:\n#{output}\n#{error}" unless status.success?

  output.strip
end

def repair_jsx(candidate_ai:, repair_report:, policy:)
  jsx = <<~'JSX'
    (function () {
      if (typeof DialogModes === "undefined") var DialogModes = { NO: 3 };

      function stringify(value) {
        if (value === null || value === undefined) return "null";
        if (typeof value === "string") {
          return '"' + String(value).replace(/\\/g, "\\\\").replace(/"/g, '\\"') + '"';
        }
        if (typeof value === "number" || typeof value === "boolean") return String(value);
        if (value instanceof Array) {
          var arrayParts = [];
          for (var arrayIndex = 0; arrayIndex < value.length; arrayIndex += 1) {
            arrayParts.push(stringify(value[arrayIndex]));
          }
          return "[" + arrayParts.join(",") + "]";
        }
        var objectParts = [];
        for (var key in value) {
          if (value.hasOwnProperty(key)) {
            objectParts.push(stringify(key) + ":" + stringify(value[key]));
          }
        }
        return "{" + objectParts.join(",") + "}";
      }

      function ensureFolder(folder) {
        if (folder.exists) return;
        ensureFolder(folder.parent);
        if (!folder.create()) throw new Error("Cannot create folder: " + folder.fsName);
      }

      function writeJson(file, payload) {
        ensureFolder(file.parent);
        file.encoding = "UTF-8";
        if (!file.open("w")) throw new Error("Cannot write report: " + file.fsName);
        file.write(stringify(payload));
        file.close();
      }

      function exactRootLayer(documentRef, name) {
        var matches = [];
        for (var index = 0; index < documentRef.layers.length; index += 1) {
          if (String(documentRef.layers[index].name || "") === String(name)) {
            matches.push(documentRef.layers[index]);
          }
        }
        if (matches.length !== 1) {
          throw new Error("root layer must resolve exactly once: " + name);
        }
        return matches[0];
      }

      function exactNamedItem(documentRef, name, typename) {
        var matches = [];
        for (var index = 0; index < documentRef.pageItems.length; index += 1) {
          var item = documentRef.pageItems[index];
          if (String(item.name || "") !== String(name)) continue;
          if (typename && String(item.typename || "") !== String(typename)) continue;
          matches.push(item);
        }
        if (matches.length !== 1) {
          throw new Error(
            "item must resolve exactly once: " + name + "/" + typename +
              " count=" + matches.length
          );
        }
        return matches[0];
      }

      function directChildren(group) {
        var children = [];
        for (var index = 0; index < group.pageItems.length; index += 1) {
          if (group.pageItems[index].parent === group) children.push(group.pageItems[index]);
        }
        return children;
      }

      function bounds(values) {
        return [Number(values[0]), Number(values[1]), Number(values[2]), Number(values[3])];
      }

      function sameBounds(first, second) {
        for (var index = 0; index < first.length; index += 1) {
          if (Math.abs(Number(first[index]) - Number(second[index])) > 0.001) return false;
        }
        return true;
      }

      function includes(values, expected) {
        for (var index = 0; index < values.length; index += 1) {
          if (String(values[index]) === String(expected)) return true;
        }
        return false;
      }

      var candidateFile = new File(__CANDIDATE_AI__);
      var reportFile = new File(__REPAIR_REPORT__);
      var policy = __REPAIR_POLICY__;
      if (app.documents.length !== 0) throw new Error("open Illustrator documents must be zero");
      var previousLevel = app.userInteractionLevel;
      var previousDialogs = app.displayDialogs;
      var documentRef = null;
      var saved = false;
      try {
        app.userInteractionLevel = UserInteractionLevel.DONTDISPLAYALERTS;
        app.displayDialogs = DialogModes.NO;
        documentRef = app.open(candidateFile);
        if (documentRef.fullName.fsName !== candidateFile.fsName) {
          throw new Error("opened document path differs from candidate path");
        }
        var layerRecords = [];
        for (var layerIndex = 0;
          layerIndex < policy.hiddenNonprintingLayers.length;
          layerIndex += 1) {
          var layerName = policy.hiddenNonprintingLayers[layerIndex];
          var layer = exactRootLayer(documentRef, layerName);
          layerRecords.push({
            name: layerName,
            visibleBefore: !!layer.visible,
            printableBefore: !!layer.printable
          });
          layer.visible = false;
          layer.printable = false;
        }

        var photoRecords = [];
        var geometryChanged = false;
        for (var photoIndex = 0;
          photoIndex < policy.unnamedRasterSlots.length;
          photoIndex += 1) {
          var slotName = policy.unnamedRasterSlots[photoIndex];
          var group = exactNamedItem(documentRef, slotName, "GroupItem");
          var raster = exactNamedItem(documentRef, slotName, "RasterItem");
          if (!group.clipped) throw new Error("photo group is not clipped: " + slotName);
          var groupBoundsBefore = bounds(group.visibleBounds);
          var rasterBoundsBefore = bounds(raster.visibleBounds);
          var flattened = includes(policy.flattenSingleRasterSlots, slotName);
          if (flattened) {
            var nestedGroup = raster.parent;
            if (String(nestedGroup.typename || "") !== "GroupItem" ||
              nestedGroup.parent !== group || directChildren(nestedGroup).length !== 1) {
              throw new Error("unexpected nested raster hierarchy: " + slotName);
            }
            raster.move(group, ElementPlacement.PLACEATEND);
            if (nestedGroup.pageItems.length !== 0) {
              throw new Error("nested photo group is not empty after flatten: " + slotName);
            }
            nestedGroup.remove();
          } else if (raster.parent !== group) {
            throw new Error("unexpected direct raster hierarchy: " + slotName);
          }
          raster.name = "";
          var direct = directChildren(group);
          var directMaskCount = 0;
          var directRasterCount = 0;
          for (var directIndex = 0; directIndex < direct.length; directIndex += 1) {
            if (String(direct[directIndex].typename || "") === "PathItem" &&
              direct[directIndex].clipping) directMaskCount += 1;
            if (String(direct[directIndex].typename || "") === "RasterItem") {
              directRasterCount += 1;
            }
          }
          if (directMaskCount !== 1 || directRasterCount !== 1) {
            throw new Error("repaired clipping hierarchy is invalid: " + slotName);
          }
          var groupBoundsAfter = bounds(group.visibleBounds);
          var rasterBoundsAfter = bounds(raster.visibleBounds);
          var slotGeometryChanged =
            !sameBounds(groupBoundsBefore, groupBoundsAfter) ||
              !sameBounds(rasterBoundsBefore, rasterBoundsAfter);
          if (slotGeometryChanged) geometryChanged = true;
          photoRecords.push({
            name: slotName,
            flattened: flattened,
            groupBoundsBefore: groupBoundsBefore,
            groupBoundsAfter: groupBoundsAfter,
            rasterBoundsBefore: rasterBoundsBefore,
            rasterBoundsAfter: rasterBoundsAfter,
            geometryChanged: slotGeometryChanged
          });
        }
        if (geometryChanged || policy.allowGeometryChange) {
          if (geometryChanged) throw new Error("photo geometry changed during repair");
        }
        documentRef.save();
        saved = true;
        writeJson(reportFile, {
          status: "pass",
          candidateSaveCount: 1,
          geometryChanged: false,
          layers: layerRecords,
          photos: photoRecords
        });
        documentRef.close(SaveOptions.DONOTSAVECHANGES);
        documentRef = null;
        return "normal-04 static repair=pass saveCount=1";
      } finally {
        try {
          if (documentRef) documentRef.close(SaveOptions.DONOTSAVECHANGES);
        } catch (_) {}
        try { app.userInteractionLevel = previousLevel; } catch (_) {}
        try { app.displayDialogs = previousDialogs; } catch (_) {}
        if (!saved && reportFile.exists) reportFile.remove();
      }
    }());
  JSX
  jsx
    .sub("__CANDIDATE_AI__", candidate_ai.to_s.to_json)
    .sub("__REPAIR_REPORT__", repair_report.to_s.to_json)
    .sub("__REPAIR_POLICY__", JSON.generate(policy))
end

raise "candidate AI is missing: #{CANDIDATE_AI}" unless CANDIDATE_AI.file?
raise "repair already ran: #{REPAIR_REPORT}" if REPAIR_REPORT.exist?
before_ai_sha256 = Digest::SHA256.file(CANDIDATE_AI).hexdigest
raise "candidate does not match the audited authoritative SHA-256" unless
  before_ai_sha256 == EXPECTED_BEFORE_SHA256

FileUtils.mkdir_p(WORK_DIRECTORY)
policy = Normal04V202608131SourceRelease.static_repair_policy
REPAIR_JSX.write(
  repair_jsx(
    candidate_ai: CANDIDATE_AI,
    repair_report: REPAIR_REPORT,
    policy:,
  ),
)
illustrator_result = execute_illustrator!(REPAIR_JSX)
raise "repair report is missing" unless REPAIR_REPORT.file?
repair_report = JSON.parse(REPAIR_REPORT.read)
after_ai_sha256 = Digest::SHA256.file(CANDIDATE_AI).hexdigest
raise "repair did not change candidate AI" if after_ai_sha256 == before_ai_sha256
repair_report["beforeAiSha256"] = before_ai_sha256
repair_report["afterAiSha256"] = after_ai_sha256
repair_report["illustratorResult"] = illustrator_result
repair_report["policy"] = policy
REPAIR_REPORT.write("#{JSON.pretty_generate(repair_report)}\n")

metadata_result = Normal04V202608131SourceRelease.apply_static_repair_metadata(
  target_directory: CANDIDATE_DIRECTORY,
  repair_report:,
)
puts JSON.pretty_generate(
  "status" => "pass",
  "templateId" => CONFIG.fetch("templateId"),
  "version" => CONFIG.fetch("version"),
  "beforeAiSha256" => before_ai_sha256,
  "afterAiSha256" => after_ai_sha256,
  "candidateSaveCount" => repair_report.fetch("candidateSaveCount"),
  "geometryChanged" => repair_report.fetch("geometryChanged"),
  "metadata" => metadata_result,
  "evidence" => REPAIR_REPORT.to_s,
)
