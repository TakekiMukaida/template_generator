# frozen_string_literal: true

require "fileutils"
require "json"
require "open3"
require "pathname"
require "shellwords"
require_relative "../lib/residential_flyer_local"

root = Pathname.new(__dir__).parent.expand_path
config_path = Pathname.new(
  ARGV.fetch(0, root.join("templates/normal-01/2026.07.19.1/gate1.config.json").to_s),
).expand_path
evidence_dir = config_path.dirname.join("evidence")
FileUtils.mkdir_p(evidence_dir)

def apple_script_for(jsx_path, config_path)
  escaped_jsx = ResidentialFlyerLocal.escape_apple_script_string(jsx_path)
  escaped_config = ResidentialFlyerLocal.escape_apple_script_string(config_path)
  <<~APPLESCRIPT
    with timeout of 900 seconds
      tell application id "com.adobe.illustrator" to do javascript (POSIX file "#{escaped_jsx}") with arguments {"#{escaped_config}"}
    end timeout
  APPLESCRIPT
end

invocations = [
  {
    "name" => "gate1",
    "jsx" => root.join("scripts/20260719_audit_normal_01_gate1.jsx"),
    "config" => config_path,
  },
  {
    "name" => "export-text-bounds",
    "jsx" => root.join("scripts/export_text_bounds.jsx"),
    "config" => config_path.dirname.join("export-text-bounds.config.json"),
  },
]

invocations.each do |invocation|
  arguments = [
    "osascript",
    "-e",
    apple_script_for(invocation.fetch("jsx"), invocation.fetch("config")),
  ]
  stdout, stderr, status = Open3.capture3(*arguments)
  name = invocation.fetch("name")
  evidence_dir.join("#{name}.stdout.log").binwrite(stdout)
  evidence_dir.join("#{name}.stderr.log").binwrite(stderr)
  evidence_dir.join("#{name}-command.json").write(
    JSON.pretty_generate(
      "command" => Shellwords.join(arguments),
      "exitStatus" => status.exitstatus,
      "stdout" => stdout,
      "stderr" => stderr,
    ) + "\n",
  )
  puts stdout
  warn stderr unless stderr.empty?
  exit status.exitstatus unless status.success?
end
