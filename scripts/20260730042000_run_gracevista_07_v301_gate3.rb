#!/usr/bin/env ruby
# frozen_string_literal: true

# 全caseをIllustrator process-fresh / docs0で直列実行しGate3証跡を保存する。

require "digest"
require "fileutils"
require "json"
require "open3"
require "pathname"
require "time"
require_relative "../lib/residential_flyer_local"

$stdout.sync = true
ROOT = Pathname(__dir__).parent
VERSION = ENV.fetch("GRACEVISTA_VERSION", "2026.07.30.1")
AI_SHA = ENV.fetch("GRACEVISTA_AI_SHA")
RUNTIME_COMMIT = "1de6fa2cf5ca0d801dbcd871ead2a0d577bc1d38"
RUNTIME_JSX_SHA =
  "1afd50468e99c7c37ebd49a49753227c98bb3e5bb2b39aa034bec60a728004f5"
RUNTIME_ROOT = Pathname(
  "/Users/takekimukaida/.codex/worktrees/" \
    "gracevista-runtime-capabilities-20260729/residential-flyer",
)
WORK_DIR = ROOT.join("work/gracevista-7-#{VERSION}-candidate")
JOBS_DIR = WORK_DIR.join("evidence/gate3/jobs")
SUMMARY_PATH = WORK_DIR.join("evidence/gate3/gate3-summary.json")
SOURCE_AI = ROOT.join("templates/gracevista-7", VERSION, "base_templete.ai")
AUDIT_JSX =
  ROOT.join("scripts/20260730040000_audit_gracevista_07_gate3_output.jsx")
TEXT_TARGETS = JSON.parse(
  ROOT.join("templates/gracevista-7", VERSION, "gate1.config.json").read,
).fetch("textTargets")
CASE_IDS = %w[
  source normal-renovation reform long empty error-unknown-logical
  selling-0 selling-1 selling-2 selling-3 selling-4 selling-5
  selling-long selling-excess selling-gap selling-duplicate
  selling-whitespace selling-malformed selling-non-opt
  selling-repeat-a selling-repeat-b
  photo-landscape photo-portrait photo-missing photo-duplicate
  photo-repeat-a photo-repeat-b
  plan-portrait plan-landscape plan-containment plan-cleanup plan-missing
  plan-repeat-a plan-repeat-b
  equipment-zero equipment-one equipment-partial equipment-all
  equipment-unknown equipment-malformed equipment-repeat-a equipment-repeat-b
].freeze
REPEAT_PAIRS = {
  "selling" => %w[selling-repeat-a selling-repeat-b],
  "photo" => %w[photo-repeat-a photo-repeat-b],
  "plan" => %w[plan-repeat-a plan-repeat-b],
  "equipment" => %w[equipment-repeat-a equipment-repeat-b],
}.freeze

def sha256(path)
  Digest::SHA256.file(path).hexdigest
end

def write_json(path, payload)
  FileUtils.mkdir_p(path.dirname)
  path.write("#{JSON.pretty_generate(payload)}\n")
end

def illustrator_pid
  stdout, = Open3.capture2("pgrep", "-x", "Adobe Illustrator")
  return nil if stdout.strip.empty?

  stdout.lines.map(&:strip).reject(&:empty?).map(&:to_i).max
end

def wait_for(condition, timeout_seconds)
  deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + timeout_seconds
  loop do
    return true if condition.call
    return false if Process.clock_gettime(Process::CLOCK_MONOTONIC) >= deadline

    sleep 0.25
  end
end

def illustrator_snapshot
  javascript = <<~JAVASCRIPT.gsub("\n", "")
    (function(){
      var values=["count="+app.documents.length];
      for(var i=0;i<app.documents.length;i++){
        var d=app.documents[i],p="";
        try{p=d.fullName.fsName;}catch(error){}
        values.push(p+"|saved="+d.saved);
      }
      return values.join(String.fromCharCode(10));
    })()
  JAVASCRIPT
  escaped = javascript.gsub("\\", "\\\\\\\\").gsub('"', '\\"')
  stdout, stderr, status = Open3.capture3(
    "osascript",
    "-e",
    "tell application id \"com.adobe.illustrator\" to do javascript \"#{escaped}\"",
  )
  raise "Illustrator snapshot failed: #{stderr}" unless status.success?
  lines = stdout.lines.map(&:strip)
  {
    "count" => Integer(lines.shift.to_s.delete_prefix("count=")),
    "documents" => lines.reject(&:empty?).map do |line|
      path, saved = line.split("|saved=", 2)
      {"path" => path, "saved" => saved == "true"}
    end,
  }
end

def quit_illustrator
  pid = illustrator_pid
  return unless pid

  snapshot = illustrator_snapshot
  raise "refusing to quit Illustrator with open documents: #{snapshot}" unless
    snapshot["count"].zero?
  _stdout, stderr, status = Open3.capture3(
    "osascript",
    "-e",
    'tell application id "com.adobe.illustrator" to quit',
  )
  unless status.success?
    Process.kill("TERM", pid)
  end
  raise "Illustrator did not quit" unless wait_for(-> { illustrator_pid.nil? }, 30)
end

def launch_fresh_illustrator
  quit_illustrator
  _stdout, stderr, status = Open3.capture3(
    "open",
    "/Applications/Adobe Illustrator 2026/Adobe Illustrator.app",
  )
  raise "Illustrator launch failed: #{stderr}" unless status.success?
  raise "Illustrator did not launch" unless
    wait_for(-> { !illustrator_pid.nil? }, 30)
  raise "Illustrator did not reach docs0" unless
    wait_for(
      lambda {
        begin
          illustrator_snapshot["count"].zero?
        rescue StandardError
          false
        end
      },
      60,
    )
  illustrator_pid
end

def close_task_documents(job_dir)
  snapshot = illustrator_snapshot
  return snapshot if snapshot["count"].zero?

  root = job_dir.expand_path.to_s
  foreign = snapshot.fetch("documents").reject do |entry|
    entry.fetch("path").start_with?("#{root}/")
  end
  raise "foreign/user document appeared: #{foreign}" unless foreign.empty?
  escaped_root = root.gsub("\\", "\\\\\\\\").gsub('"', '\\"')
  javascript = <<~JAVASCRIPT.gsub("\n", "")
    (function(){
      var root="#{escaped_root}";
      for(var i=app.documents.length-1;i>=0;i--){
        var d=app.documents[i],p="";
        try{p=d.fullName.fsName;}catch(error){}
        if(p.indexOf(root+"/")===0){d.close(SaveOptions.DONOTSAVECHANGES);}
      }
      return app.documents.length;
    })()
  JAVASCRIPT
  escaped = javascript.gsub("\\", "\\\\\\\\").gsub('"', '\\"')
  _stdout, stderr, status = Open3.capture3(
    "osascript",
    "-e",
    "tell application id \"com.adobe.illustrator\" to do javascript \"#{escaped}\"",
  )
  raise "task cleanup failed: #{stderr}" unless status.success?
  illustrator_snapshot
end

def run_jsx(jsx_path, config_path)
  escaped_jsx =
    ResidentialFlyerLocal.escape_apple_script_string(jsx_path.expand_path)
  escaped_config =
    ResidentialFlyerLocal.escape_apple_script_string(config_path.expand_path)
  apple_script = <<~APPLESCRIPT
    with timeout of 900 seconds
      tell application id "com.adobe.illustrator" to do javascript \
        (POSIX file "#{escaped_jsx}") with arguments {"#{escaped_config}"}
    end timeout
  APPLESCRIPT
  started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
  stdout, stderr, status = Open3.capture3("osascript", "-e", apple_script)
  {
    "success" => status.success?,
    "exitStatus" => status.exitstatus,
    "stdout" => stdout,
    "stderr" => stderr,
    "durationSeconds" =>
      (Process.clock_gettime(Process::CLOCK_MONOTONIC) - started).round(3),
  }
end

def scan_log(path)
  text = path.file? ? path.read : ""
  lines = text.gsub("\r", "\n").lines
  {
    "warning" => lines.count { |line| line.match?(/\[(?:WARN|WARNING)\]/i) },
    "error" => lines.count { |line| line.match?(/\[ERROR\]/i) },
    "fallback" =>
      lines.count { |line| line.match?(/(?:using|applied|selected).{0,30}fallback/i) },
    "missing" =>
      lines.count { |line| line.match?(/(?:required.{0,30}missing|not found)/i) },
    "duplicate" =>
      lines.count do |line|
        line.match?(/duplicate/i) &&
          !line.match?(
            /(?:via source frame duplicate|duplicated source appearance|duplicated (?:single|grouped) source item)/i,
          )
      end,
    "cleanup" =>
      lines.count { |line| line.match?(/cleanup.{0,30}(?:fail|error|remain)/i) },
    "overflow" =>
      lines.count do |line|
        line.match?(/overflow/i) &&
          line.match?(/(?:result=fail|\[(?:WARN|WARNING|ERROR)\])/i)
      end,
  }
end

def render_pdf(pdf_path, png_path)
  FileUtils.mkdir_p(png_path.dirname)
  prefix = png_path.to_s.delete_suffix(".png")
  _stdout, stderr, status = Open3.capture3(
    "pdftoppm", "-png", "-r", "300", "-singlefile",
    pdf_path.to_s, prefix,
  )
  raise "PDF render failed: #{stderr}" unless status.success? && png_path.file?
end

def preserve_rejected_input(input_ai, output_dir, visual_dir)
  rejected_pdf = output_dir.join("rejected-input.pdf")
  FileUtils.cp(input_ai, rejected_pdf, preserve: true)
  render_pdf(rejected_pdf, visual_dir.join("rejected-input-300dpi.png"))
end

def compare_repeat(pair_id, case_ids)
  a = JOBS_DIR.join(case_ids.fetch(0), "visual/final-output-300dpi.png")
  b = JOBS_DIR.join(case_ids.fetch(1), "visual/final-output-300dpi.png")
  diff = JOBS_DIR.parent.join("repeat-#{pair_id}-diff-300dpi.png")
  _stdout, metric, status = Open3.capture3(
    "magick", "compare", "-metric", "AE", a.to_s, b.to_s, diff.to_s,
  )
  token = metric.strip.split.first
  raise "#{pair_id}: missing repeat AE: #{metric}" unless token
  ae = Float(token).round
  {
    "caseA" => case_ids.fetch(0),
    "caseB" => case_ids.fetch(1),
    "rasterAe" => ae,
    "residualCount" => ae,
    "diff" => diff.to_s,
    "pass" => [0, 1].include?(status.exitstatus) && ae.zero?,
  }
end

abort("candidate AI SHA mismatch") unless sha256(SOURCE_AI) == AI_SHA
abort("Gate3 summary already exists") if SUMMARY_PATH.exist?
abort("Gate2 did not pass") unless
  JSON.parse(
    WORK_DIR.join("evidence/gate2/gate2-summary.json").read,
  ).fetch("status") == "pass"
abort("runtime commit mismatch") unless
  Open3.capture2("git", "-C", RUNTIME_ROOT.to_s, "rev-parse", "HEAD")
    .first.strip == RUNTIME_COMMIT
abort("runtime worktree is dirty") unless
  Open3.capture2("git", "-C", RUNTIME_ROOT.to_s, "status", "--porcelain")
    .first.empty?
CASE_IDS.each do |case_id|
  abort("missing job #{case_id}") unless JOBS_DIR.join(case_id).directory?
end

case_results = []
CASE_IDS.each_with_index do |case_id, index|
  raise "#{case_id}: source AI changed before case" unless sha256(SOURCE_AI) == AI_SHA
  job_dir = JOBS_DIR.join(case_id)
  prior_result_path = job_dir.join("run-result.json")
  if prior_result_path.file?
    prior_result = JSON.parse(prior_result_path.read)
    raise "#{case_id}: refusing to resume a failed case" unless prior_result["pass"]
    raise "#{case_id}: resumed source AI SHA mismatch" unless
      prior_result.fetch("sourceAiSha256After") == AI_SHA
    resumed_visual =
      prior_result["expectedError"] || prior_result["preflightError"] ?
        "rejected-input-300dpi.png" :
        "final-output-300dpi.png"
    raise "#{case_id}: resumed output visual missing" unless
      job_dir.join("visual", resumed_visual).file?
    case_results << prior_result
    puts "[#{index + 1}/#{CASE_IDS.length}] #{case_id}: PASS (verified resume)"
    next
  end
  manifest = JSON.parse(job_dir.join("job-manifest.json").read)
  raise "#{case_id}: runtime commit mismatch" unless
    manifest.fetch("runtimeCommit") == RUNTIME_COMMIT
  raise "#{case_id}: runtime JSX mismatch" unless
    manifest.fetch("runtimeJsxSha256") == RUNTIME_JSX_SHA
  expected_error = manifest["expectedError"]
  preflight_error = manifest["preflightError"]
  input_ai = job_dir.join("input/final_templete.ai")
  input_sha_before = sha256(input_ai)
  raise "#{case_id}: input AI SHA mismatch" unless input_sha_before == AI_SHA
  pid_before = launch_fresh_illustrator
  before = illustrator_snapshot
  raise "#{case_id}: nonzero docs before run" unless before["count"].zero?
  output_dir = job_dir.join("output")
  log_path = output_dir.join("inject_content_to_final_output.log")
  if preflight_error
    log_path.write("[ERROR] #{preflight_error}\n")
    run = {
      "success" => false,
      "exitStatus" => 1,
      "stdout" => "",
      "stderr" => preflight_error,
      "durationSeconds" => 0,
      "jsxInvoked" => false,
      "policyBoundary" => "pre-Illustrator actual resolver/API Gate2",
    }
  else
    run = run_jsx(
      job_dir.join("inject_content_to_final_output.jsx"),
      job_dir.join("inject_content_to_final_output.config.json"),
    )
    run["jsxInvoked"] = true
  end
  success_case = expected_error.nil? && preflight_error.nil?
  output_audit = nil
  plan_placement = {
    "expected" => manifest.fetch("planExpected"),
    "pass" => true,
    "residualCount" => 0,
  }
  if success_case && run["success"]
    %w[
      final_output.ai
      final_output.pdf
      inject_content_to_final_output.log
      adjusted_text_bounds.json
    ].each do |name|
      raise "#{case_id}: missing output #{name}" unless output_dir.join(name).file?
    end
    adjusted_output =
      JSON.parse(output_dir.join("adjusted_text_bounds.json").read)
    if manifest.fetch("planExpected")
      plan_summary = adjusted_output.fetch("planReplace")
      target_bounds = plan_summary.fetch("target").fetch("bounds")
      visible_bounds = plan_summary.fetch("visibleBounds")
      tolerance = 1.1
      contained =
        visible_bounds.fetch("left") >=
          target_bounds.fetch("left") - tolerance &&
        visible_bounds.fetch("right") <=
          target_bounds.fetch("right") + tolerance &&
        visible_bounds.fetch("top") <=
          target_bounds.fetch("top") + tolerance &&
        visible_bounds.fetch("bottom") >=
          target_bounds.fetch("bottom") - tolerance
      plan_placement = {
        "expected" => true,
        "enabled" => plan_summary.fetch("enabled"),
        "placed" => plan_summary.fetch("placed"),
        "fitMode" => plan_summary.fetch("fitMode"),
        "targetBounds" => target_bounds,
        "visibleBounds" => visible_bounds,
        "tolerancePt" => tolerance,
        "contained" => contained,
        "pass" =>
          plan_summary.fetch("enabled") &&
          plan_summary.fetch("placed") &&
          plan_summary.fetch("fitMode") == "contain" &&
          contained,
        "residualCount" => contained ? 0 : 1,
      }
    end
    audit_config = job_dir.join("output-audit.config.json")
    audit_output = output_dir.join("output-audit.json")
    adjusted_input =
      JSON.parse(job_dir.join("input/adjusted_text_bounds.json").read)
    selected_equipment_ids =
      adjusted_input.fetch("equipmentSelection").select do |_, selected|
        selected == true
      end.keys
    equipment_components =
      adjusted_input.fetch("equipmentIconMeta").fetch("components")
    selected_equipment_groups = selected_equipment_ids.map do |component_id|
      equipment_components.fetch(component_id).fetch("group")
    end.uniq
    expected_equipment_component_ids =
      selected_equipment_ids +
      equipment_components.filter_map do |component_id, component|
        component_id if
          component.fetch("kind") == "label" &&
          selected_equipment_groups.include?(component.fetch("group"))
      end
    write_json(
      audit_config,
      {
        "inputAi" => output_dir.join("final_output.ai").to_s,
        "outputJson" => audit_output.to_s,
        "textTargets" => TEXT_TARGETS,
        "textTargetExpectedCounts" =>
          adjusted_input.fetch("displayTextMap").to_h do |name, value|
            [name, value.to_s.empty? ? 0 : 1]
          end,
        "emptyTextTargetNames" =>
          adjusted_input.fetch("displayTextMap").filter_map do |name, value|
            name if value.to_s.empty?
          end,
        "selectedEquipmentCount" => manifest.fetch("selectedEquipmentCount"),
        "expectedEquipmentComponentIds" =>
          expected_equipment_component_ids,
        "photoExpected" => manifest.fetch("photoExpected"),
        "planExpected" => manifest.fetch("planExpected"),
      },
    )
    audit_run = run_jsx(AUDIT_JSX, audit_config)
    raise "#{case_id}: output audit JSX failed: #{audit_run}" unless
      audit_run["success"]
    output_audit = JSON.parse(audit_output.read)
    render_pdf(
      output_dir.join("final_output.pdf"),
      job_dir.join("visual/final-output-300dpi.png"),
    )
  elsif !success_case
    preserve_rejected_input(input_ai, output_dir, job_dir.join("visual"))
  end
  after_run = close_task_documents(job_dir)
  quit_illustrator
  counts = scan_log(log_path)
  expected_code = expected_error || preflight_error
  expected_error_observed =
    success_case ||
    (
      !run.fetch("success") &&
      log_path.file? &&
      log_path.read.include?(expected_code)
    )
  unexpected_counts = success_case ? counts : counts.transform_values { 0 }
  audit_pass =
    !success_case ||
    (
      run.fetch("success") &&
      output_audit &&
      output_audit.fetch("status") == "pass" &&
      plan_placement.fetch("pass")
    )
  residual_count =
    (output_audit ? output_audit.fetch("cleanupResidualCount") : 0) +
    plan_placement.fetch("residualCount")
  pass =
    (success_case ? run.fetch("success") : !run.fetch("success")) &&
    expected_error_observed &&
    audit_pass &&
    residual_count.zero? &&
    after_run["count"].zero? &&
    illustrator_pid.nil? &&
    unexpected_counts.values.sum.zero? &&
    sha256(SOURCE_AI) == AI_SHA
  result = {
    "caseId" => case_id,
    "ordinal" => index + 1,
    "expectedError" => expected_error,
    "preflightError" => preflight_error,
    "expectedErrorObserved" => expected_error_observed,
    "run" => run,
    "outputAudit" => output_audit,
    "planPlacement" => plan_placement,
    "illustratorPidBefore" => pid_before,
    "illustratorOpenDocumentsBefore" => before,
    "illustratorOpenDocumentsAfter" => after_run,
    "processStoppedAfterCase" => illustrator_pid.nil?,
    "inputAiSha256Before" => input_sha_before,
    "inputAiSha256After" => sha256(input_ai),
    "temporaryJobInputExpectedMutable" => true,
    "sourceAiSha256After" => sha256(SOURCE_AI),
    "logCounts" => counts,
    "unexpectedCounts" => unexpected_counts,
    "cleanupResidualCount" => residual_count,
    "pass" => pass,
    "releaseReady" => false,
  }
  write_json(job_dir.join("run-result.json"), result)
  case_results << result
  puts "[#{index + 1}/#{CASE_IDS.length}] #{case_id}: #{pass ? 'PASS' : 'FAIL'}"
  unless pass
    write_json(
      SUMMARY_PATH,
      {
        "schemaVersion" => 1,
        "status" => "fail",
        "version" => VERSION,
        "sourceAiSha256" => AI_SHA,
        "runtimeCommit" => RUNTIME_COMMIT,
        "runtimeJsxSha256" => RUNTIME_JSX_SHA,
        "cases" => case_results,
        "lastPassedCase" =>
          case_results.reverse.find { |entry| entry["pass"] }&.fetch("caseId"),
        "releaseReady" => false,
      },
    )
    exit 1
  end
end

repeat_results = REPEAT_PAIRS.to_h do |pair_id, case_ids|
  [pair_id, compare_repeat(pair_id, case_ids)]
end
aggregate = Hash.new(0)
case_results.each do |entry|
  entry.fetch("unexpectedCounts").each { |key, value| aggregate[key] += value }
end
residual_count =
  case_results.sum { |entry| entry.fetch("cleanupResidualCount") } +
  repeat_results.values.sum { |entry| entry.fetch("residualCount") }
status =
  case_results.all? { |entry| entry["pass"] } &&
  repeat_results.values.all? { |entry| entry["pass"] } &&
  aggregate.values.sum.zero? &&
  residual_count.zero? &&
  sha256(SOURCE_AI) == AI_SHA
summary = {
  "schemaVersion" => 1,
  "status" => status ? "pass" : "fail",
  "version" => VERSION,
  "sourceAi" => SOURCE_AI.to_s,
  "sourceAiSha256Before" => AI_SHA,
  "sourceAiSha256After" => sha256(SOURCE_AI),
  "runtimeCommit" => RUNTIME_COMMIT,
  "runtimeJsxSha256" => RUNTIME_JSX_SHA,
  "caseOrder" => CASE_IDS,
  "processFreshCaseCount" => case_results.length,
  "cases" => case_results,
  "repeat" => repeat_results,
  "unexpectedCounts" => aggregate,
  "residualCount" => residual_count,
  "sourceChangedDuringDiagnostics" => false,
  "windowsVmUsed" => false,
  "residentialIntakeChanged" => false,
  "uploadPerformed" => false,
  "activationPerformed" => false,
  "pushPerformed" => false,
  "goldenUpdated" => false,
  "releaseReady" => false,
  "generatedAt" => Time.now.utc.iso8601,
}
write_json(SUMMARY_PATH, summary)
puts JSON.pretty_generate(
  "status" => summary["status"],
  "processFreshCaseCount" => summary["processFreshCaseCount"],
  "repeat" => summary["repeat"],
  "unexpectedCounts" => summary["unexpectedCounts"],
  "residualCount" => summary["residualCount"],
)
exit(status ? 0 : 1)
