#!/usr/bin/env ruby
# frozen_string_literal: true

# GraceVistaの未検証テンプレートへ正本と同じ文字列を差し込み、
# PDF互換ページとの300dpi完全一致（白色差分0）を検査する。

require "digest"
require "fileutils"
require "json"
require "open3"
require "optparse"
require "pathname"
require "time"
require_relative "../lib/gracevista_source_parity"

ROOT = Pathname(__dir__).parent.expand_path
DEFAULT_RUNTIME_ROOT = Pathname(
  "/Users/takekimukaida/.codex/worktrees/" \
    "gracevista-local-runtime-20260815/residential-flyer",
)
DEFAULT_SOURCE_ROOT = ROOT.join(
  "work/uncommitted-template-source-archive-20260729/templates",
)
DEFAULT_OUTPUT_ROOT = ROOT.join(
  "work/gracevista-09-16-source-parity-20260816-initial",
)
SOURCE_VERSIONS = (9..15).to_h { |number| [number, "2026.07.22.1"] }
  .merge(16 => "2026.07.23.1")

module GracevistaSourceParityRunner
  module_function

  def sha256(path)
    Digest::SHA256.file(path).hexdigest
  end

  def read_json(path)
    JSON.parse(path.read)
  end

  def write_json(path, payload)
    FileUtils.mkdir_p(path.dirname)
    path.write("#{JSON.pretty_generate(payload)}\n")
  end

  def capture!(*command)
    stdout, stderr, status = Open3.capture3(*command.map(&:to_s))
    return [stdout, stderr] if status.success?

    raise "command failed: #{command.join(' ')}\n#{stdout}\n#{stderr}"
  end

  def runtime_identity(runtime_root)
    commit, = capture!("git", "-C", runtime_root, "rev-parse", "HEAD")
    status, = capture!("git", "-C", runtime_root, "status", "--porcelain")
    raise "runtime worktree is dirty: #{runtime_root}" unless status.empty?

    runtime_jsx = runtime_root.join(
      "packages/backend/illustrator/dist/inject_content_to_final_output.jsx",
    )
    raise "runtime JSX is missing: #{runtime_jsx}" unless runtime_jsx.file?

    {
      "root" => runtime_root.to_s,
      "commit" => commit.strip,
      "jsxPath" => runtime_jsx.to_s,
      "jsxSha256" => sha256(runtime_jsx),
    }
  end

  def illustrator_running?
    _stdout, _stderr, status = Open3.capture3(
      "pgrep",
      "-f",
      "/Adobe Illustrator.app/Contents/MacOS/Adobe Illustrator$",
    )
    status.success?
  end

  def apple_escape(value)
    value.to_s.gsub("\\", "\\\\").gsub('"', '\\"')
  end

  def illustrator_snapshot
    javascript = <<~JAVASCRIPT.gsub("\n", "")
      (function(){
        var values=["COUNT="+app.documents.length];
        for(var i=0;i<app.documents.length;i++){
          var document=app.documents[i],path="";
          try{path=document.fullName.fsName;}catch(error){}
          values.push(path+"|saved="+document.saved);
        }
        return values.join(String.fromCharCode(10));
      }())
    JAVASCRIPT
    stdout, stderr, status = Open3.capture3(
      "osascript",
      "-e",
      "tell application id \"com.adobe.illustrator\" to do javascript " \
        "\"#{apple_escape(javascript)}\"",
    )
    raise "Illustrator snapshot failed: #{stderr}" unless status.success?

    lines = stdout.lines.map(&:strip)
    count_line = lines.shift.to_s
    raise "Illustrator snapshot returned no count" unless count_line.start_with?("COUNT=")

    {
      "count" => Integer(count_line.delete_prefix("COUNT=")),
      "documents" => lines.reject(&:empty?).map do |line|
        path, saved = line.split("|saved=", 2)
        {"path" => path, "saved" => saved == "true"}
      end,
    }
  end

  def ensure_illustrator_running
    unless illustrator_running?
      capture!(
        "open",
        "/Applications/Adobe Illustrator 2026/Adobe Illustrator.app",
      )
    end
    deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + 120
    loop do
      begin
        return illustrator_snapshot
      rescue StandardError
        raise if Process.clock_gettime(Process::CLOCK_MONOTONIC) >= deadline

        sleep 0.5
      end
    end
  end

  def run_jsx(jsx_path, config_path)
    apple_script = <<~APPLESCRIPT
      with timeout of 3600 seconds
        tell application id "com.adobe.illustrator" to do javascript \
          (POSIX file "#{apple_escape(jsx_path.expand_path)}") \
          with arguments {"#{apple_escape(config_path.expand_path)}"}
      end timeout
    APPLESCRIPT
    started_at = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    stdout, stderr, status = Open3.capture3("osascript", "-e", apple_script)
    {
      "success" => status.success?,
      "exitStatus" => status.exitstatus,
      "stdout" => stdout,
      "stderr" => stderr,
      "durationSeconds" => (
        Process.clock_gettime(Process::CLOCK_MONOTONIC) - started_at
      ).round(3),
    }
  end

  def close_task_documents(job_directory)
    snapshot = illustrator_snapshot
    return snapshot if snapshot.fetch("count").zero?

    task_root = job_directory.expand_path.to_s
    foreign_documents = snapshot.fetch("documents").reject do |entry|
      entry.fetch("path").start_with?("#{task_root}/")
    end
    unless foreign_documents.empty?
      raise "foreign Illustrator documents are open: #{foreign_documents}"
    end

    javascript = <<~JAVASCRIPT.gsub("\n", "")
      (function(){
        var root="#{apple_escape(task_root)}";
        for(var i=app.documents.length-1;i>=0;i--){
          var document=app.documents[i],path="";
          try{path=document.fullName.fsName;}catch(error){}
          if(path.indexOf(root+"/")===0){
            document.close(SaveOptions.DONOTSAVECHANGES);
          }
        }
        return app.documents.length;
      }())
    JAVASCRIPT
    stdout, stderr, status = Open3.capture3(
      "osascript",
      "-e",
      "tell application id \"com.adobe.illustrator\" to do javascript " \
        "\"#{apple_escape(javascript)}\"",
    )
    raise "task document cleanup failed: #{stdout}\n#{stderr}" unless status.success?

    illustrator_snapshot
  end

  def export_text_bounds(
    source_ai:,
    source_directory:,
    job_directory:,
    exporter_jsx:
  )
    export_directory = job_directory.join("export")
    FileUtils.mkdir_p(export_directory)
    input_ai = job_directory.join("input/final_templete.ai")
    output_json = export_directory.join("base_text_bounds.json")
    config_path = export_directory.join("export-text-bounds.config.json")
    write_json(
      config_path,
      {
        "inputAi" => input_ai.to_s,
        "outputJson" => output_json.to_s,
        "targetLayer" => "__text_bounds_debug__",
        "requireName" => true,
        "layoutPolicyJson" => source_directory
          .join("text_layout_policy.config.json").to_s,
        "logFile" => export_directory.join("export-text-bounds.log").to_s,
        "closeDocumentAfterExport" => true,
        "quitAppAtEnd" => false,
      },
    )

    before = illustrator_snapshot
    raise "Illustrator documents are open before export: #{before}" unless
      before.fetch("count").zero?
    source_sha_before = sha256(source_ai)
    input_sha_before = sha256(input_ai)
    attempts = []
    call = nil
    cleanup = nil
    accumulated_exact_entries = {}
    latest_exported = nil
    3.times do |attempt_index|
      call = run_jsx(exporter_jsx, config_path)
      cleanup = close_task_documents(job_directory)
      current_exact_source_mismatch_names = []
      remaining_exact_source_names = []
      if call.fetch("success") && output_json.file?
        latest_exported = read_json(output_json)
        current_exact_source_mismatch_names = latest_exported.fetch("textBounds").filter_map do |entry|
          source_name = entry.dig("sourceTextFrame", "name")
          entry.fetch("name") unless source_name == entry.fetch("name")
        end
        accumulated_exact_entries, remaining_exact_source_names =
          GracevistaSourceParity.accumulate_exact_source_entries(
            accumulated_exact_entries,
            latest_exported,
          )
      end
      call = call.merge(
        "attempt" => attempt_index + 1,
        "currentExactSourceMismatchNames" => current_exact_source_mismatch_names,
        "exactSourceMismatchNames" => remaining_exact_source_names,
      )
      attempts << call
      break if call.fetch("success") &&
        output_json.file? &&
        remaining_exact_source_names.empty?
    end
    if call.fetch("success") &&
        latest_exported &&
        call.fetch("exactSourceMismatchNames").empty?
      write_json(
        output_json,
        GracevistaSourceParity.apply_exact_source_entries(
          latest_exported,
          accumulated_exact_entries,
        ),
      )
    end
    source_sha_after = sha256(source_ai)
    input_sha_after = sha256(input_ai)
    raise "source AI changed during export" unless source_sha_before == source_sha_after
    raise "temporary input AI changed during export" unless input_sha_before == input_sha_after
    unless call.fetch("success") &&
        output_json.file? &&
        call.fetch("exactSourceMismatchNames").empty?
      raise "text bounds export failed exact-name gate after retries: #{attempts}"
    end

    {
      "call" => call,
      "attempts" => attempts,
      "openDocumentsBefore" => before,
      "openDocumentsAfter" => cleanup,
      "sourceSha256Before" => source_sha_before,
      "sourceSha256After" => source_sha_after,
      "inputSha256Before" => input_sha_before,
      "inputSha256After" => input_sha_after,
      "outputJson" => output_json.to_s,
      "outputSha256" => sha256(output_json),
    }
  end

  def build_adjusted(
    source_directory:,
    job_directory:,
    runtime_identity:,
    template_asset_builder:
  )
    exported = read_json(job_directory.join("export/base_text_bounds.json"))
    policy = GracevistaSourceParity.same_content_layout_policy(
      read_json(source_directory.join("text_layout_policy.config.json")),
    )
    equipment = read_json(source_directory.join("equipment_slot_contract.json"))
    canonical = read_json(source_directory.join("canonical_render_contract.json"))
    manifest = read_json(source_directory.join("manifest.json"))
    exported_names = exported.fetch("textBounds").map { |entry| entry.fetch("name") }
    contract_names = canonical.dig("physicalRenderTargets", "textFrames")
    unless exported_names.sort == contract_names.sort
      raise "exported text targets do not match the canonical contract"
    end

    adjusted = GracevistaSourceParity.same_content_layout_policy(
      template_asset_builder.merge_exported_text_bounds(
        exported_text_bounds: exported,
        existing_adjusted_text_bounds: nil,
        layout_policy_config: policy,
      ),
    )
    equipment_payload = GracevistaSourceParity.equipment_payload(equipment)
    adjusted["displayTextMap"] = GracevistaSourceParity.same_content_display_map(
      exported,
      layout_policy: policy,
    )
    adjusted["displayRunsMap"] = {}
    adjusted["layoutDirectives"] = {}
    adjusted["equipmentIconLayoutProfile"] = equipment
    adjusted["equipmentIconMeta"] = equipment_payload.fetch("meta")
    adjusted["equipmentSelection"] = equipment_payload.fetch("selection")
    adjusted["canonicalRenderContract"] = canonical
    adjusted["runtimeProfile"] = GracevistaSourceParity.runtime_profile(
      policy: policy,
      manifest: manifest,
      canonical: canonical,
    )
    adjusted["sourceAiSha256"] = sha256(
      job_directory.join("input/final_templete.ai"),
    )
    adjusted["runtimeCommit"] = runtime_identity.fetch("commit")
    adjusted["runtimeCapabilities"] = {
      "supportsBandOverride" => false,
      "supportsQr" => false,
    }
    adjusted["outputPurpose"] = "same-content-source-white-difference-zero"
    output_path = job_directory.join("input/adjusted_text_bounds.json")
    write_json(output_path, adjusted)
    output_path
  end

  def prepare_runtime_job(job_directory, runtime_jsx)
    FileUtils.cp(runtime_jsx, job_directory.join("inject_content_to_final_output.jsx"))
    config_path = job_directory.join("inject_content_to_final_output.config.json")
    write_json(
      config_path,
      {
        "inputAi" => "./input/final_templete.ai",
        "targetTextBoundsJson" => "./input/adjusted_text_bounds.json",
        "adjustedTextBoundsJson" => "./output/adjusted_text_bounds.json",
        "outputAi" => "./output/final_output.ai",
        "outputPdf" => "./output/final_output.pdf",
        "logFile" => "./output/inject_content_to_final_output.log",
        "bandReplace" => {"enabled" => false},
        "qrReplace" => {"enabled" => false},
        "planReplace" => {"enabled" => false},
        "closeDocumentAfterExport" => true,
        "quitAppAtEnd" => false,
        "selfFitting" => true,
      },
    )
    config_path
  end

  def render_pdf_compatible_page(input_path, output_path, dpi)
    prefix = output_path.to_s.delete_suffix(".png")
    capture!(
      "pdftoppm", "-png", "-r", dpi, "-singlefile",
      input_path, prefix,
    )
    raise "rendered PNG is missing: #{output_path}" unless output_path.file?
  end

  def image_dimensions(path)
    output, = capture!("magick", "identify", "-format", "%w|%h", path)
    width, height = output.split("|", 2).map { |value| Integer(value) }
    {"width" => width, "height" => height}
  end

  def absolute_error_pixels(source_image, candidate_image, diff_image)
    _stdout, stderr, status = Open3.capture3(
      "magick", "compare", "-metric", "AE",
      source_image.to_s, candidate_image.to_s, diff_image.to_s,
    )
    unless [0, 1].include?(status.exitstatus)
      raise "image comparison failed: #{stderr}"
    end
    token = stderr[/\(([^)]+)\)/, 1] || stderr.strip.split.first
    raise "absolute error metric is missing: #{stderr}" unless token

    Float(token).round
  end

  def build_visual_evidence(source_image, candidate_image, visual_directory)
    overlay = visual_directory.join("overlay-50.png")
    absolute_difference = visual_directory.join("absolute-diff.png")
    contact_sheet = visual_directory.join("source-candidate-diff-contact-sheet.png")
    capture!(
      "magick", source_image, candidate_image,
      "-compose", "blend", "-define", "compose:args=50",
      "-composite", overlay,
    )
    capture!(
      "magick", source_image, candidate_image,
      "-compose", "difference", "-composite", absolute_difference,
    )
    capture!(
      "magick", source_image, candidate_image, absolute_difference,
      "+append", "-resize", "40%", contact_sheet,
    )
    {
      "overlay50" => overlay.to_s,
      "absoluteDifference" => absolute_difference.to_s,
      "contactSheet" => contact_sheet.to_s,
    }
  end

  def source_version(number)
    SOURCE_VERSIONS.fetch(number)
  end

  def run_template(
    number:,
    version:,
    source_root:,
    output_root:,
    runtime_identity:,
    exporter_jsx:,
    template_asset_builder:,
    dpi:
  )
    template_id = "gracevista-#{number}"
    source_directory = source_root.join(template_id, version)
    source_ai = source_directory.join("base_templete.ai")
    job_directory = output_root.join(template_id)
    input_directory = job_directory.join("input")
    output_directory = job_directory.join("output")
    visual_directory = job_directory.join("visual")
    [input_directory, output_directory, visual_directory].each do |directory|
      FileUtils.mkdir_p(directory)
    end
    required = %w[
      base_templete.ai
      canonical_render_contract.json
      equipment_slot_contract.json
      image_replace.config.json
      manifest.json
      text_layout_policy.config.json
    ].map { |relative_path| source_directory.join(relative_path) }
    missing = required.reject(&:file?)
    raise "required source files are missing: #{missing}" unless missing.empty?

    FileUtils.cp(source_ai, input_directory.join("final_templete.ai"), preserve: true)
    source_sha_before = sha256(source_ai)
    export_result = export_text_bounds(
      source_ai: source_ai,
      source_directory: source_directory,
      job_directory: job_directory,
      exporter_jsx: exporter_jsx,
    )
    adjusted_input = build_adjusted(
      source_directory: source_directory,
      job_directory: job_directory,
      runtime_identity: runtime_identity,
      template_asset_builder: template_asset_builder,
    )
    config_path = prepare_runtime_job(
      job_directory,
      Pathname(runtime_identity.fetch("jsxPath")),
    )

    input_ai = input_directory.join("final_templete.ai")
    output_pdf = output_directory.join("final_output.pdf")
    output_ai = output_directory.join("final_output.ai")
    output_adjusted = output_directory.join("adjusted_text_bounds.json")
    output_log = output_directory.join("inject_content_to_final_output.log")
    runtime_outputs = [output_pdf, output_ai, output_adjusted, output_log]
    runtime_attempts = []
    before = nil
    after = nil
    input_sha_before = nil
    input_sha_after = nil
    call = nil
    3.times do |runtime_attempt_index|
      FileUtils.cp(source_ai, input_ai, preserve: true)
      runtime_outputs.each { |path| FileUtils.rm_f(path) }
      before = illustrator_snapshot
      raise "Illustrator documents are open before runtime: #{before}" unless
        before.fetch("count").zero?
      input_sha_before = sha256(input_ai)
      call = run_jsx(
        job_directory.join("inject_content_to_final_output.jsx"),
        config_path,
      )
      after = close_task_documents(job_directory)
      input_sha_after = sha256(input_ai)
      call = call.merge(
        "attempt" => runtime_attempt_index + 1,
        "temporaryInputSha256Before" => input_sha_before,
        "temporaryInputSha256After" => input_sha_after,
        "outputsPresent" => runtime_outputs.all?(&:file?),
      )
      runtime_attempts << call
      break if call.fetch("success") && runtime_outputs.all?(&:file?)
    end
    source_sha_after = sha256(source_ai)
    unless call.fetch("success") &&
        runtime_outputs.all?(&:file?)
      raise "runtime failed or outputs are missing after retries: #{runtime_attempts}"
    end

    source_image = visual_directory.join("source-#{dpi}dpi.png")
    candidate_image = visual_directory.join("candidate-#{dpi}dpi.png")
    compare_diff = visual_directory.join("compare-diff-#{dpi}dpi.png")
    render_pdf_compatible_page(source_ai, source_image, dpi)
    render_pdf_compatible_page(output_pdf, candidate_image, dpi)
    source_dimensions = image_dimensions(source_image)
    candidate_dimensions = image_dimensions(candidate_image)
    absolute_error = absolute_error_pixels(
      source_image,
      candidate_image,
      compare_diff,
    )
    visuals = build_visual_evidence(source_image, candidate_image, visual_directory)
    log_counts = GracevistaSourceParity.scan_log(output_log.read)
    adjusted_output = read_json(output_adjusted)
    fits_failures = adjusted_output.fetch("items", {}).filter_map do |name, item|
      name unless item["fits"] == true
    end
    gate = GracevistaSourceParity.evaluate(
      absolute_error_pixels: absolute_error,
      dimensions_equal: source_dimensions == candidate_dimensions,
      warnings: log_counts.fetch("warnings"),
      errors: log_counts.fetch("errors"),
      fallbacks: log_counts.fetch("fallbacks"),
      missing: log_counts.fetch("missing"),
      duplicates: log_counts.fetch("duplicates"),
      cleanup_failures: log_counts.fetch("cleanupFailures"),
      overflows: log_counts.fetch("overflows"),
      source_sha_before: source_sha_before,
      source_sha_after: source_sha_after,
      open_documents_before: before.fetch("count"),
      open_documents_after: after.fetch("count"),
    )
    unless fits_failures.empty?
      gate.fetch("failures") << "fits"
    end
    gate["status"] = "fail" unless gate.fetch("failures").empty?

    report = gate.merge(
      "schemaVersion" => 1,
      "templateId" => template_id,
      "version" => version,
      "sourceAi" => source_ai.to_s,
      "runtime" => runtime_identity,
      "dpi" => dpi,
      "textTargetCount" => read_json(adjusted_input).fetch("textBounds").length,
      "fitsFailures" => fits_failures,
      "temporaryInputSha256Before" => input_sha_before,
      "temporaryInputSha256After" => input_sha_after,
      "export" => export_result,
      "runtimeCall" => call,
      "runtimeAttempts" => runtime_attempts,
      "sourceDimensions" => source_dimensions,
      "candidateDimensions" => candidate_dimensions,
      "sourceRaster" => source_image.to_s,
      "candidateRaster" => candidate_image.to_s,
      "visualEvidence" => visuals,
      "outputAiSha256" => sha256(output_ai),
      "outputPdfSha256" => sha256(output_pdf),
      "adjustedInputSha256" => sha256(adjusted_input),
      "adjustedOutputSha256" => sha256(output_adjusted),
      "runtimeLogSha256" => sha256(output_log),
    )
    write_json(job_directory.join("report.json"), report)
    report
  rescue StandardError => error
    cleanup = begin
      close_task_documents(job_directory)
    rescue StandardError => cleanup_error
      {"error" => cleanup_error.message}
    end
    report = {
      "schemaVersion" => 1,
      "status" => "fail",
      "templateId" => template_id,
      "version" => version,
      "sourceAi" => source_ai.to_s,
      "sourceAiSha256" => source_ai.file? ? sha256(source_ai) : nil,
      "errorClass" => error.class.name,
      "error" => error.message,
      "cleanup" => cleanup,
    }
    write_json(job_directory.join("report.json"), report)
    report
  end
end

options = {
  runtime_root: DEFAULT_RUNTIME_ROOT,
  source_root: DEFAULT_SOURCE_ROOT,
  output_root: DEFAULT_OUTPUT_ROOT,
  templates: (9..16).to_a,
  dpi: 300,
  version: nil,
}
OptionParser.new do |parser|
  parser.banner = "Usage: ruby scripts/20260816041500_run_gracevista_source_parity.rb [options]"
  parser.on("--runtime-root DIR", "clean residential-flyer runtime worktree") do |value|
    options[:runtime_root] = Pathname(value).expand_path
  end
  parser.on("--source-root DIR", "GraceVista source bundle root") do |value|
    options[:source_root] = Pathname(value).expand_path
  end
  parser.on("--output-root DIR", "fresh evidence directory") do |value|
    options[:output_root] = Pathname(value).expand_path
  end
  parser.on("--templates LIST", "comma-separated template numbers") do |value|
    options[:templates] = value.split(",").map { |entry| Integer(entry) }
  end
  parser.on("--dpi DPI", Integer, "comparison resolution") do |value|
    options[:dpi] = value
  end
  parser.on("--version VERSION", "use one version for every selected template") do |value|
    options[:version] = value
  end
end.parse!

output_root = options.fetch(:output_root)
abort("refusing to overwrite evidence: #{output_root}") if output_root.exist?
FileUtils.mkdir_p(output_root)

runtime_root = options.fetch(:runtime_root)
runtime_identity = GracevistaSourceParityRunner.runtime_identity(runtime_root)
require runtime_root.join("scripts/vm_test/lib/template_asset_builder").to_s
initial_snapshot = GracevistaSourceParityRunner.ensure_illustrator_running
unless initial_snapshot.fetch("count").zero?
  abort("Illustrator has user documents open: #{initial_snapshot}")
end

exporter_jsx = ROOT.join("scripts/export_text_bounds.jsx")
abort("text bounds exporter is missing: #{exporter_jsx}") unless exporter_jsx.file?
results = options.fetch(:templates).map.with_index do |number, index|
  puts "[#{index + 1}/#{options.fetch(:templates).length}] gracevista-#{number}: start"
  $stdout.flush
  result = GracevistaSourceParityRunner.run_template(
    number: number,
    version: GracevistaSourceParity.source_version(
      number: number,
      explicit_version: options.fetch(:version),
      known_versions: SOURCE_VERSIONS,
    ),
    source_root: options.fetch(:source_root),
    output_root: output_root,
    runtime_identity: runtime_identity,
    exporter_jsx: exporter_jsx,
    template_asset_builder: TemplateAssetBuilder,
    dpi: options.fetch(:dpi),
  )
  puts(
    "[#{index + 1}/#{options.fetch(:templates).length}] " \
      "gracevista-#{number}: #{result.fetch('status').upcase} " \
      "AE=#{result['absoluteErrorPixels'] || '-'} " \
      "#{result['error']}",
  )
  $stdout.flush
  result
end
final_snapshot = GracevistaSourceParityRunner.illustrator_snapshot
summary = {
  "schemaVersion" => 1,
  "generatedAt" => Time.now.iso8601,
  "status" => results.all? { |result| result["status"] == "pass" } ? "pass" : "fail",
  "scope" => "GraceVista same-content local source parity, not a release decision",
  "runtime" => runtime_identity,
  "dpi" => options.fetch(:dpi),
  "initialIllustratorSnapshot" => initial_snapshot,
  "finalIllustratorSnapshot" => final_snapshot,
  "templates" => results,
  "releaseReady" => false,
  "vmValidationStatus" => "pending",
  "uploadPerformed" => false,
  "activationPerformed" => false,
  "pushPerformed" => false,
}
GracevistaSourceParityRunner.write_json(output_root.join("summary.json"), summary)
puts "summary=#{output_root.join('summary.json')}"
puts "status=#{summary.fetch('status')}"
exit(summary.fetch("status") == "pass" ? 0 : 1)
