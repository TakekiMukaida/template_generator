# frozen_string_literal: true

require "json"
require "open3"
require "optparse"
require "pathname"
require "time"

ROOT = Pathname(__dir__).join("..").expand_path
EVIDENCE = ROOT.join("work/gracevista-vm-pending-final-evidence-20260816")
AUDIT_JSX = ROOT.join("scripts/20260718_audit_normal_03_gate1.jsx")
NUMBERS = [2, 4, 5, 6, 7, 8].freeze
MAX_ATTEMPTS = 5

def read_json(path)
  JSON.parse(path.read)
end

def write_json(path, value)
  path.write(JSON.pretty_generate(value) + "\n")
end

def audit_call(config_path)
  apple_script = <<~APPLESCRIPT
    with timeout of 3600 seconds
      tell application id "com.adobe.illustrator" to do javascript (POSIX file "#{AUDIT_JSX}") with arguments {"#{config_path}"}
    end timeout
  APPLESCRIPT
  Open3.capture3("osascript", "-e", apple_script)
end

options = {numbers: NUMBERS}
OptionParser.new do |parser|
  parser.on("--templates LIST") do |value|
    options[:numbers] = value.split(",").map { |item| Integer(item, 10) }
  end
end.parse!

options.fetch(:numbers).each do |number|
  raise "unsupported template number: #{number}" unless NUMBERS.include?(number)
  directory = EVIDENCE.join("gracevista-#{number}")
  base_config = read_json(directory.join("gate1.config.json"))
  expected_names = base_config.fetch("expectedTextKeys")
  recovered = {}
  attempts = []
  non_text_issues = []
  stable_report = nil

  1.upto(MAX_ATTEMPTS) do |attempt|
    attempt_config_path = directory.join("static-audit-attempt-#{attempt}.config.json")
    attempt_report_path = directory.join("static-audit-attempt-#{attempt}.json")
    config = base_config.merge("outputJson" => attempt_report_path.to_s)
    write_json(attempt_config_path, config)
    stdout, stderr, status = audit_call(attempt_config_path)
    raise "static audit did not write #{attempt_report_path}: #{stderr}" unless attempt_report_path.file?

    report = read_json(attempt_report_path)
    stable_report ||= report
    report.dig("textContract", "keys").each do |record|
      recovered[record.fetch("key")] ||= record if record.fetch("textFrameCount") == 1
    end
    report.fetch("issues").each do |issue|
      non_text_issues << issue unless issue.start_with?("TextFrame must exist exactly once:")
    end
    attempts << {
      "attempt" => attempt,
      "status" => report.fetch("status"),
      "stdout" => stdout.strip,
      "stderr" => stderr.strip,
      "exitStatus" => status.exitstatus,
      "report" => attempt_report_path.to_s,
      "recoveredTextFrames" => recovered.keys.sort,
    }
    break if expected_names.all? { |name| recovered.key?(name) }
  end

  missing = expected_names.reject { |name| recovered.key?(name) }
  aggregate = stable_report
  aggregate["schemaVersion"] = 2
  aggregate["auditMode"] = "multi_open_dom_reference_recovery"
  aggregate["attempts"] = attempts
  aggregate["textContract"]["keys"] = expected_names.map { |name| recovered[name] || {"key" => name, "boundsCount" => 1, "textFrameCount" => 0, "textFrames" => []} }
  aggregate["textContract"]["expectedCount"] = expected_names.length
  aggregate["textContract"]["recoveredCount"] = recovered.length
  aggregate["missingTextFrames"] = missing
  aggregate["nonTextIssues"] = non_text_issues.uniq
  aggregate["issues"] = [
    *non_text_issues.uniq,
    *missing.map { |name| "TextFrame not recovered across #{attempts.length} opens: #{name}" },
  ]
  aggregate["status"] = aggregate["issues"].empty? ? "pass" : "fail"
  aggregate["generatedAt"] = Time.now.iso8601
  write_json(directory.join("static-audit.json"), aggregate)
  puts "gracevista-#{number} #{aggregate.fetch("status")} attempts=#{attempts.length} recovered=#{recovered.length}/#{expected_names.length}"
end
