#!/usr/bin/env ruby
# frozen_string_literal: true

# 各caseをIllustrator process-fresh / 0 docsで完全直列実行し、Gate3証跡を保存する。

require "digest"
require "fileutils"
require "json"
require "open3"
require "pathname"
require_relative "../lib/residential_flyer_local"

$stdout.sync = true

ROOT = Pathname(__dir__).parent
VERSION = ENV.fetch("GRACEVISTA_VERSION", "2026.07.29.5")
AI_SHA = ENV.fetch(
  "GRACEVISTA_AI_SHA256",
  "eee3c3fe5e2a652de1c94b731d22329570c89c34c98c09f6ce5ba07f79ea4e1e",
)
WORK_DIR = ROOT.join("work/gracevista-4-#{VERSION}-candidate")
JOBS_DIR = WORK_DIR.join("evidence/gate3/jobs")
SUMMARY_PATH = WORK_DIR.join("evidence/gate3/gate3-summary.json")
SOURCE_AI = ROOT.join("templates/gracevista-4", VERSION, "base_templete.ai")
CASE_IDS = %w[
  source
  normal-renovation
  reform
  long
  empty
  bus-complete
  bus-empty
  bus-long
  bus-partial
  bus-malformed
  bus-negative
  bus-excess
  bus-repeat-a
  bus-repeat-b
  life-0
  life-1
  life-2
  life-3
  life-4
  life-partial
  equipment-zero
  equipment-one
  equipment-partial
  equipment-all
  equipment-unknown
  equipment-malformed
  equipment-repeat
  photo-plan
].freeze

def sha256(path)
  Digest::SHA256.file(path).hexdigest
end

def write_json(path, payload)
  FileUtils.mkdir_p(path.dirname)
  path.write("#{JSON.pretty_generate(payload)}\n")
end

def illustrator_pid
  stdout, _stderr, status = Open3.capture3("pgrep", "-x", "Adobe Illustrator")
  return nil unless status.success?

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
  count = Integer(lines.shift.to_s.delete_prefix("count="))
  {
    "count" => count,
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
    snapshot.fetch("count").zero?
  _stdout, stderr, status = Open3.capture3(
    "osascript",
    "-e",
    'tell application id "com.adobe.illustrator" to quit',
  )
  raise "Illustrator quit failed: #{stderr}" unless status.success?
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
  raise "Illustrator did not reach 0-doc ready state" unless
    wait_for(
      lambda {
        begin
          illustrator_snapshot.fetch("count").zero?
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
  return snapshot if snapshot.fetch("count").zero?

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
  raise "task document cleanup failed: #{stderr}" unless status.success?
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

abort("candidate AI SHA mismatch") unless sha256(SOURCE_AI) == AI_SHA
abort("Gate3 summary already exists") if SUMMARY_PATH.exist?
CASE_IDS.each do |case_id|
  abort("missing job #{case_id}") unless JOBS_DIR.join(case_id).directory?
end

case_results = []
CASE_IDS.each_with_index do |case_id, index|
  raise "#{case_id}: source AI changed before case" unless
    sha256(SOURCE_AI) == AI_SHA
  job_dir = JOBS_DIR.join(case_id)
  manifest = JSON.parse(job_dir.join("job-manifest.json").read)
  expected_error = manifest["expectedError"]
  preflight_error = manifest["preflightError"]
  input_ai = job_dir.join("input/final_templete.ai")
  input_sha_before = sha256(input_ai)
  raise "#{case_id}: input AI SHA mismatch" unless input_sha_before == AI_SHA
  pid_before = launch_fresh_illustrator
  before = illustrator_snapshot
  raise "#{case_id}: nonzero docs before run" unless before.fetch("count").zero?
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
      "policyBoundary" => "pre-Illustrator actual resolver",
    }
  else
    run = run_jsx(
      job_dir.join("inject_content_to_final_output.jsx"),
      job_dir.join("inject_content_to_final_output.config.json"),
    )
    run["jsxInvoked"] = true
  end
  after_run = close_task_documents(job_dir)
  cleanup_count = after_run.fetch("count")
  pid_after_run = illustrator_pid
  quit_illustrator
  process_stopped = illustrator_pid.nil?
  counts = scan_log(log_path)
  success_case = expected_error.nil? && preflight_error.nil?
  expected_code = expected_error || preflight_error
  unexpected_error =
    success_case ? !run.fetch("success") : run.fetch("success")
  expected_error_observed =
    success_case ||
    (
      !run.fetch("success") &&
      log_path.file? &&
      log_path.read.include?(expected_code)
    )
  if success_case
    %w[
      final_output.ai
      final_output.pdf
      inject_content_to_final_output.log
      adjusted_text_bounds.json
    ].each do |name|
      raise "#{case_id}: missing output #{name}" unless output_dir.join(name).file?
    end
    render_pdf(
      output_dir.join("final_output.pdf"),
      job_dir.join("visual/final-output-300dpi.png"),
    )
  else
    preserve_rejected_input(input_ai, output_dir, job_dir.join("visual"))
  end
  unexpected_counts = success_case ? counts : counts.transform_values { 0 }
  pass =
    !unexpected_error &&
    expected_error_observed &&
    cleanup_count.zero? &&
    process_stopped &&
    unexpected_counts.values.sum.zero? &&
    sha256(SOURCE_AI) == AI_SHA
  result = {
    "caseId" => case_id,
    "ordinal" => index + 1,
    "expectedError" => expected_error,
    "preflightError" => preflight_error,
    "expectedErrorObserved" => expected_error_observed,
    "run" => run,
    "illustratorPidBefore" => pid_before,
    "illustratorPidAfterRun" => pid_after_run,
    "illustratorOpenDocumentsBefore" => before.fetch("count"),
    "illustratorOpenDocumentsAfter" => cleanup_count,
    "processStoppedAfterCase" => process_stopped,
    "inputAiSha256Before" => input_sha_before,
    "inputAiSha256After" => sha256(input_ai),
    "temporaryJobInputMutatedByRuntimePreparation" => sha256(input_ai) != AI_SHA,
    "sourceAiSha256After" => sha256(SOURCE_AI),
    "logCounts" => counts,
    "unexpectedCounts" => unexpected_counts,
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
        "cases" => case_results,
        "lastPassedCase" =>
          case_results.reverse.find { |entry| entry["pass"] }&.fetch("caseId"),
        "releaseReady" => false,
      },
    )
    exit 1
  end
end

repeat_a = JOBS_DIR.join("bus-repeat-a/visual/final-output-300dpi.png")
repeat_b = JOBS_DIR.join("bus-repeat-b/visual/final-output-300dpi.png")
_stdout, repeat_metric, repeat_status = Open3.capture3(
  "magick", "compare", "-metric", "AE",
  repeat_a.to_s, repeat_b.to_s, "null:",
)
repeat_ae = repeat_metric[/\((\d+)\)/, 1]&.to_i
repeat_ae ||= Float(repeat_metric.strip.split.first).round
repeat_pass =
  (repeat_status.success? || repeat_status.exitstatus == 1) && repeat_ae.zero?
aggregate = Hash.new(0)
case_results.each do |entry|
  entry.fetch("unexpectedCounts").each { |key, value| aggregate[key] += value }
end
status =
  case_results.all? { |entry| entry["pass"] } &&
  repeat_pass &&
  aggregate.values.sum.zero? &&
  sha256(SOURCE_AI) == AI_SHA
summary = {
  "schemaVersion" => 1,
  "status" => status ? "pass" : "fail",
  "version" => VERSION,
  "sourceAi" => SOURCE_AI.to_s,
  "sourceAiSha256Before" => AI_SHA,
  "sourceAiSha256After" => sha256(SOURCE_AI),
  "runtimeJsxSha256" =>
    JSON.parse(JOBS_DIR.join("source/job-manifest.json").read)
      .fetch("runtimeJsxSha256"),
  "caseOrder" => CASE_IDS,
  "processFreshCaseCount" => case_results.length,
  "cases" => case_results,
  "repeat" => {
    "caseA" => "bus-repeat-a",
    "caseB" => "bus-repeat-b",
    "rasterAe" => repeat_ae,
    "residualCount" => repeat_ae,
    "pass" => repeat_pass,
  },
  "unexpectedCounts" => aggregate,
  "sourceChangedDuringDiagnostics" => false,
  "windowsVmUsed" => false,
  "uploadPerformed" => false,
  "activationPerformed" => false,
  "pushPerformed" => false,
  "releaseReady" => false,
}
write_json(SUMMARY_PATH, summary)
puts JSON.pretty_generate(
  "status" => summary["status"],
  "processFreshCaseCount" => summary["processFreshCaseCount"],
  "repeat" => summary["repeat"],
  "unexpectedCounts" => summary["unexpectedCounts"],
)
exit(status ? 0 : 1)
