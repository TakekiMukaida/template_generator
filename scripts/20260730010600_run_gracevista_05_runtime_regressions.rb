#!/usr/bin/env ruby
# frozen_string_literal: true

# 指定5 predecessorをprocess-freshで直列回帰し、旧runtime baselineとpixel比較する。

require "digest"
require "fileutils"
require "json"
require "open3"
require "pathname"
require "time"
require_relative "../lib/residential_flyer_local"

$stdout.sync = true

ROOT = Pathname(__dir__).parent
RUNTIME_COMMIT = "1de6fa2cf5ca0d801dbcd871ead2a0d577bc1d38"
RUNTIME_JSX_SHA = "1afd50468e99c7c37ebd49a49753227c98bb3e5bb2b39aa034bec60a728004f5"
EVIDENCE_DIR = ROOT.join(
  "work/gracevista-5-2026.07.29.2-candidate/evidence/runtime-regression",
)
JOBS_DIR = EVIDENCE_DIR.join("jobs")
SUMMARY_PATH = EVIDENCE_DIR.join("runtime-regression-summary.json")
BASELINE_ROOT = Pathname(
  "/Users/takekimukaida/.codex/worktrees/4d6c/templete_generator/" \
    "work/gracevista-4-2026.07.29.8-candidate/evidence",
)
CASES = {
  "gracevista-02-v297-long" => {
    source: Pathname(
      "/Users/takekimukaida/.codex/worktrees/e9f7/templete_generator/" \
        "templates/gracevista-2/2026.07.29.7/base_templete.ai",
    ),
    sha: "f0c90e1a9d4286a6da36564a0567e7d44f96814cbf785091187fafc4fc4564c3",
    profile: "strict-named-contract-v1",
    baseline: BASELINE_ROOT.join(
      "runtime-regression/jobs/gracevista-02-v297-long/final-output-300dpi.png",
    ),
  },
  "gracevista-03-v2913-normal" => {
    source: Pathname(
      "/Users/takekimukaida/.codex/worktrees/059e/templete_generator/" \
        "templates/gracevista-3/2026.07.29.13/base_templete.ai",
    ),
    sha: "0c2c1249015dbae9ce05884c03902728902bf64435311fdd6fc6f80b70725abd",
    profile: "strict-named-contract-v1",
    baseline: BASELINE_ROOT.join(
      "runtime-regression/jobs/gracevista-03-v2913-normal/final-output-300dpi.png",
    ),
  },
  "gracevista-04-v298-normal" => {
    source: Pathname(
      "/Users/takekimukaida/.codex/worktrees/4d6c/templete_generator/" \
        "templates/gracevista-4/2026.07.29.8/base_templete.ai",
    ),
    sha: "54a3e00176f165aa7c3a719b7463171bf1f016f11086db80f3e5d4bcf06b1db9",
    profile: "strict-named-contract-v1",
    baseline: BASELINE_ROOT.join(
      "gate3/jobs/normal-renovation/visual/final-output-300dpi.png",
    ),
  },
  "normal-03-strict" => {
    source: Pathname(
      "/Users/takekimukaida/Documents/Internship/AITech/auto-flyer/" \
        "residential-flyer/storage/blob-assets/templates/" \
        "normal-03-v1-2026.07.28.2/base_templete.ai",
    ),
    sha: "97eb6cb45eaba8477d06d24be0f6d1a059fc972ebe7638b3bf8b5f896d1f6589",
    profile: "strict-named-contract-v1",
    baseline: BASELINE_ROOT.join(
      "runtime-regression/jobs/normal-03-strict/final-output-300dpi.png",
    ),
  },
  "demo-standard-pre-profile" => {
    source: Pathname(
      "/Users/takekimukaida/Documents/Internship/AITech/auto-flyer/" \
        "residential-flyer/storage/blob-assets/templates/" \
        "demo-standard/2026.07.20.6/base_templete.ai",
    ),
    sha: "5caa892680cb97a8a6865c6d8316401193989c6e98f3937092b4843f0bcad780",
    profile: "legacy-spatial-v1",
    baseline: BASELINE_ROOT.join(
      "runtime-regression/jobs/demo-standard-pre-profile/final-output-300dpi.png",
    ),
  },
}.freeze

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
  return unless illustrator_pid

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
  raise "Illustrator did not launch" unless wait_for(-> { !illustrator_pid.nil? }, 30)
  raise "Illustrator did not reach 0-doc state" unless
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

def expected_baseline_lines(case_id, path)
  return [] unless case_id == "demo-standard-pre-profile" && path.file?

  allowed = [
    "[WARN] canonical source frame was not resolved before injection for property_version",
    "[WARN] source frame not found for property_version; continuing with JSON style only",
    "[WARN] source frame not found for railway; continuing with JSON style only",
  ]
  path.read.gsub("\r", "\n").lines.map(&:strip).select do |line|
    allowed.include?(line)
  end
end

def render_pdf(pdf_path, png_path)
  prefix = png_path.to_s.delete_suffix(".png")
  _stdout, stderr, status = Open3.capture3(
    "pdftoppm", "-png", "-r", "300", "-singlefile", pdf_path.to_s, prefix,
  )
  raise "PDF render failed: #{stderr}" unless status.success? && png_path.file?
end

def compare_visuals(baseline, candidate, visual_dir)
  FileUtils.mkdir_p(visual_dir)
  baseline_copy = visual_dir.join("baseline-300dpi.png")
  candidate_copy = visual_dir.join("candidate-300dpi.png")
  diff = visual_dir.join("diff-300dpi.png")
  overlay = visual_dir.join("overlay-300dpi.png")
  FileUtils.cp(baseline, baseline_copy)
  FileUtils.cp(candidate, candidate_copy)
  _stdout, stderr, status = Open3.capture3(
    "magick", "compare", "-metric", "AE",
    baseline_copy.to_s, candidate_copy.to_s, diff.to_s,
  )
  ae_token = stderr[/\A\d+/]
  raise "ImageMagick AE metric missing: #{stderr}" unless ae_token
  ae = Integer(ae_token)
  raise "ImageMagick compare failed: #{stderr}" unless status.success? || status.exitstatus == 1
  _stdout, overlay_stderr, overlay_status = Open3.capture3(
    "magick", baseline_copy.to_s, candidate_copy.to_s,
    "-compose", "blend", "-define", "compose:args=50",
    "-composite", overlay.to_s,
  )
  raise "overlay failed: #{overlay_stderr}" unless overlay_status.success?
  {"absoluteErrorPixels" => ae, "diff" => diff.to_s, "overlay" => overlay.to_s}
end

abort("runtime regression summary already exists") if SUMMARY_PATH.exist?
CASES.each do |case_id, spec|
  abort("#{case_id}: immutable source SHA mismatch") unless
    spec.fetch(:source).file? && sha256(spec.fetch(:source)) == spec.fetch(:sha)
  abort("#{case_id}: baseline missing") unless spec.fetch(:baseline).file?
  job_dir = JOBS_DIR.join(case_id)
  abort("#{case_id}: missing job") unless job_dir.directory?
  abort("#{case_id}: input AI SHA mismatch") unless
    sha256(job_dir.join("input/final_templete.ai")) == spec.fetch(:sha)
  abort("#{case_id}: runtime JSX SHA mismatch") unless
    sha256(job_dir.join("inject_content_to_final_output.jsx")) == RUNTIME_JSX_SHA
end

results = CASES.map.with_index do |(case_id, spec), index|
  job_dir = JOBS_DIR.join(case_id)
  pid = launch_fresh_illustrator
  before = illustrator_snapshot
  raise "#{case_id}: nonzero docs before run" unless before.fetch("count").zero?
  run = run_jsx(
    job_dir.join("inject_content_to_final_output.jsx"),
    job_dir.join("inject_content_to_final_output.config.json"),
  )
  after = close_task_documents(job_dir)
  quit_illustrator
  output = job_dir.join("output")
  required = %w[
    final_output.ai
    final_output.pdf
    inject_content_to_final_output.log
    adjusted_text_bounds.json
  ]
  missing_outputs = required.reject { |name| output.join(name).file? }
  log_path = output.join("inject_content_to_final_output.log")
  raw_counts = scan_log(log_path)
  baseline_lines = expected_baseline_lines(case_id, log_path)
  unexpected_counts = raw_counts.dup
  unexpected_counts["warning"] -= baseline_lines.length
  unexpected_counts["missing"] -= baseline_lines.count do |line|
    line.match?(/(?:required.{0,30}missing|not found)/i)
  end
  rendered = job_dir.join("final-output-300dpi.png")
  if output.join("final_output.pdf").file?
    render_pdf(output.join("final_output.pdf"), rendered)
  end
  visual = rendered.file? ?
    compare_visuals(spec.fetch(:baseline), rendered, job_dir.join("visual")) :
    {"absoluteErrorPixels" => nil}
  source_sha_after = sha256(spec.fetch(:source))
  result = {
    "caseId" => case_id,
    "ordinal" => index + 1,
    "runtimeCommit" => RUNTIME_COMMIT,
    "runtimeJsxSha256" => RUNTIME_JSX_SHA,
    "profile" => spec.fetch(:profile),
    "sourceAi" => spec.fetch(:source).to_s,
    "sourceAiSha256Before" => spec.fetch(:sha),
    "sourceAiSha256After" => source_sha_after,
    "inputAiSha256Before" => spec.fetch(:sha),
    "inputAiSha256After" => sha256(job_dir.join("input/final_templete.ai")),
    "temporaryJobInputMutatedByRuntimePreparation" =>
      sha256(job_dir.join("input/final_templete.ai")) != spec.fetch(:sha),
    "run" => run,
    "illustratorPid" => pid,
    "illustratorOpenDocumentsBefore" => before,
    "illustratorOpenDocumentsAfter" => after,
    "processStoppedAfterCase" => illustrator_pid.nil?,
    "missingOutputs" => missing_outputs,
    "rawLogCounts" => raw_counts,
    "expectedLegacyBaselineLines" => baseline_lines,
    "unexpectedCounts" => unexpected_counts,
    "visualComparison" => visual,
    "pass" =>
      run.fetch("success") &&
      after.fetch("count").zero? &&
      illustrator_pid.nil? &&
      missing_outputs.empty? &&
      unexpected_counts.values.sum.zero? &&
      source_sha_after == spec.fetch(:sha) &&
      visual.fetch("absoluteErrorPixels") == 0,
    "releaseReady" => false,
  }
  write_json(job_dir.join("run-result.json"), result)
  puts "[#{index + 1}/#{CASES.length}] #{case_id}: #{result.fetch("pass") ? "PASS" : "FAIL"}"
  result
ensure
  quit_illustrator if illustrator_pid && illustrator_snapshot.fetch("count").zero?
end

aggregate = Hash.new(0)
results.each do |result|
  result.fetch("unexpectedCounts").each { |key, value| aggregate[key] += value }
end
summary = {
  "schemaVersion" => 1,
  "status" => results.all? { |result| result.fetch("pass") } ? "pass" : "fail",
  "runtimeCommit" => RUNTIME_COMMIT,
  "runtimeJsxSha256" => RUNTIME_JSX_SHA,
  "processFreshCaseCount" => results.length,
  "cases" => results,
  "unexpectedCounts" => aggregate,
  "repeatPixelAbsoluteError" =>
    results.to_h { |result| [result.fetch("caseId"), result.dig("visualComparison", "absoluteErrorPixels")] },
  "windowsVmUsed" => false,
  "uploadPerformed" => false,
  "activationPerformed" => false,
  "pushPerformed" => false,
  "releaseReady" => false,
  "generatedAt" => Time.now.utc.iso8601,
}
write_json(SUMMARY_PATH, summary)
puts JSON.pretty_generate(
  "status" => summary.fetch("status"),
  "unexpectedCounts" => aggregate,
  "repeatPixelAbsoluteError" => summary.fetch("repeatPixelAbsoluteError"),
)
exit(summary.fetch("status") == "pass" ? 0 : 1)
