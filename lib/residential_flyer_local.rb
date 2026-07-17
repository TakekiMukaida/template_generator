# frozen_string_literal: true

require "digest"
require "base64"
require "fileutils"
require "json"
require "open3"
require "pathname"
require "time"

module ResidentialFlyerLocal
  JSX_FILENAME = "inject_content_to_final_output.jsx"
  CONFIG_FILENAME = "inject_content_to_final_output.config.json"
  PROVENANCE_FILENAME = "provenance.json"
  REQUIRED_OUTPUT_FILENAMES = %w[
    final_output.ai
    final_output.pdf
    inject_content_to_final_output.log
    adjusted_text_bounds.json
  ].freeze
  EXPECTED_CONFIG_PATHS = {
    "inputAi" => "./input/final_templete.ai",
    "targetTextBoundsJson" => "./input/adjusted_text_bounds.json",
    "adjustedTextBoundsJson" => "./output/adjusted_text_bounds.json",
    "outputAi" => "./output/final_output.ai",
    "outputPdf" => "./output/final_output.pdf",
    "logFile" => "./output/inject_content_to_final_output.log"
  }.freeze

  class Error < StandardError; end

  module_function

  def escape_apple_script_string(value)
    value.to_s.gsub("\\") { "\\\\" }.gsub('"') { '\\"' }
  end

  def apple_script_for(jsx_path, timeout_seconds:, inline_files: {})
    escaped_path = escape_apple_script_string(Pathname.new(jsx_path).expand_path)
    arguments = inline_files.flat_map do |path, contents|
      [
        %Q{"#{escape_apple_script_string(Pathname.new(path).expand_path)}"},
        %Q{"#{Base64.strict_encode64(contents.to_s)}"}
      ]
    end.join(", ")
    arguments_clause = arguments.empty? ? "" : " with arguments {#{arguments}}"
    <<~APPLESCRIPT
      with timeout of #{Integer(timeout_seconds)} seconds
        tell application id "com.adobe.illustrator" to do javascript (POSIX file "#{escaped_path}")#{arguments_clause}
      end timeout
    APPLESCRIPT
  end

  def font_apple_script_for(post_script_names, timeout_seconds:)
    names_json = JSON.generate(post_script_names)
    javascript = <<~JAVASCRIPT.strip
      (function () {
        var names = #{names_json};
        var found = [];
        var missing = [];
        for (var i = 0; i < names.length; i++) {
          try {
            found.push(app.textFonts.getByName(names[i]).name);
          } catch (error) {
            missing.push(names[i]);
          }
        }
        if (missing.length > 0) {
          throw new Error("Missing required fonts: " + missing.join(", "));
        }
        return "found=" + found.join(",");
      }());
    JAVASCRIPT
    escaped_javascript = escape_apple_script_string(javascript)
    <<~APPLESCRIPT
      with timeout of #{Integer(timeout_seconds)} seconds
        tell application id "com.adobe.illustrator" to do javascript "#{escaped_javascript}"
      end timeout
    APPLESCRIPT
  end

  class Runner
    attr_reader :job_dir, :runtime_dir

    def initialize(
      job_dir:,
      runtime_dir:,
      property_json: nil,
      required_fonts_json: nil,
      timeout_seconds: 600,
      check_fonts: true,
      command_runner: Open3.method(:capture3)
    )
      @job_dir = Pathname.new(job_dir).expand_path
      @runtime_dir = Pathname.new(runtime_dir).expand_path
      @input_dir = @job_dir.join("input")
      @output_dir = @job_dir.join("output")
      @property_json = optional_path(
        property_json,
        default: @input_dir.join("property_input.json")
      )
      @required_fonts_json = optional_path(
        required_fonts_json,
        default: @input_dir.join("required_fonts.json")
      )
      @timeout_seconds = Integer(timeout_seconds)
      @check_fonts = check_fonts
      @command_runner = command_runner
    end

    def prepare!
      validate_source_inputs!
      validate_runtime_integrity!
      validate_config_contract!
      @output_dir.mkpath
      stage_runtime!
      materialize_final_template!
      materialize_property_payload!
      clear_stale_outputs!
      validate_materialized_payload!
      self
    end

    def run!
      started_at = Time.now
      prepare!
      check_required_fonts! if @check_fonts
      illustrator_result = execute_apple_script!(
        ResidentialFlyerLocal.apple_script_for(
          @job_dir.join(JSX_FILENAME),
          timeout_seconds: @timeout_seconds,
          inline_files: runtime_inline_files
        ),
        label: "Illustrator JSX"
      )
      materialize_fallback_outputs!(illustrator_result)
      validate_outputs!
      write_run_report!(started_at:)
      output_paths
    end

    def check_required_fonts!
      return [] unless @required_fonts_json&.file?

      document = parse_json_object(@required_fonts_json)
      names = document.fetch("postScriptNames", [])
      unless names.is_a?(Array) && names.all? { |name| name.is_a?(String) && !name.empty? }
        raise Error, "required_fonts.json の postScriptNames は文字列配列にしてください"
      end
      return [] if names.empty?

      execute_apple_script!(
        ResidentialFlyerLocal.font_apple_script_for(
          names,
          timeout_seconds: [@timeout_seconds, 120].min
        ),
        label: "フォント検査"
      )
      names
    end

    def output_paths
      REQUIRED_OUTPUT_FILENAMES.to_h do |filename|
        [filename, @output_dir.join(filename)]
      end
    end

    private

    def optional_path(value, default:)
      return Pathname.new(value).expand_path if value
      return default if default.file?

      nil
    end

    def validate_source_inputs!
      required_paths = [
        @runtime_dir.join(JSX_FILENAME),
        @runtime_dir.join(CONFIG_FILENAME),
        @input_dir.join("base_templete.ai"),
        template_bounds_path
      ]
      required_paths << @property_json if @property_json
      missing = required_paths.reject(&:file?)
      return if missing.empty?

      raise Error, "必要な入力ファイルがありません:\n#{missing.map { |path| "- #{path}" }.join("\n")}" 
    end

    def validate_runtime_integrity!
      provenance_path = @runtime_dir.join(PROVENANCE_FILENAME)
      return unless provenance_path.file?

      document = parse_json_object(provenance_path)
      file_entries = document.fetch("files", {})
      mismatches = file_entries.filter_map do |filename, entry|
        next unless entry.is_a?(Hash) && entry["sha256"]

        path = @runtime_dir.join(filename)
        actual = path.file? ? Digest::SHA256.file(path).hexdigest : "missing"
        next if actual == entry["sha256"]

        "#{filename}: expected=#{entry['sha256']} actual=#{actual}"
      end
      return if mismatches.empty?

      raise Error, "本番runtimeのSHA-256がprovenanceと一致しません:\n#{mismatches.join("\n")}" 
    end

    def validate_config_contract!
      config = parse_json_object(@runtime_dir.join(CONFIG_FILENAME))
      mismatches = EXPECTED_CONFIG_PATHS.filter_map do |key, expected|
        actual = config[key]
        next if actual == expected

        "#{key}: expected=#{expected.inspect} actual=#{actual.inspect}"
      end
      return if mismatches.empty?

      raise Error, "configが本番Workerの相対パス契約と一致しません:\n#{mismatches.join("\n")}" 
    end

    def stage_runtime!
      FileUtils.cp(@runtime_dir.join(JSX_FILENAME), @job_dir.join(JSX_FILENAME))
      FileUtils.cp(@runtime_dir.join(CONFIG_FILENAME), @job_dir.join(CONFIG_FILENAME))
    end

    def materialize_final_template!
      FileUtils.cp(
        @input_dir.join("base_templete.ai"),
        @input_dir.join("final_templete.ai")
      )
    end

    def materialize_property_payload!
      return unless @property_json

      property_payload = parse_json_object(@property_json)
      materialized = if property_payload["textBounds"].is_a?(Array)
        property_payload
      else
        merge_property_overlay(parse_json_object(template_bounds_path), property_payload)
      end
      @input_dir.join("adjusted_text_bounds.json").write(
        JSON.pretty_generate(materialized) + "\n"
      )
    end

    def merge_property_overlay(template_payload, property_payload)
      merged = template_payload.merge(property_payload)
      %w[displayTextMap displayRunsMap].each do |key|
        template_value = template_payload[key]
        property_value = property_payload[key]
        next unless template_value.is_a?(Hash) || property_value.is_a?(Hash)

        merged[key] = (template_value.is_a?(Hash) ? template_value : {})
          .merge(property_value.is_a?(Hash) ? property_value : {})
      end

      summary = merged["summary"]
      if summary.is_a?(Hash)
        summary["displayTextCount"] = merged.fetch("displayTextMap", {}).length
        summary["displayRunsTargetCount"] = merged.fetch("displayRunsMap", {}).length
      end
      merged
    end

    def clear_stale_outputs!
      REQUIRED_OUTPUT_FILENAMES.each do |filename|
        FileUtils.rm_f(@output_dir.join(filename))
      end
      FileUtils.rm_f(@output_dir.join("local_run.json"))
    end

    def validate_materialized_payload!
      payload = parse_json_object(@input_dir.join("adjusted_text_bounds.json"))
      unless payload["textBounds"].is_a?(Array) && payload["displayTextMap"].is_a?(Hash)
        raise Error,
          "input/adjusted_text_bounds.json は textBounds 配列と displayTextMap オブジェクトが必要です"
      end
    end

    def template_bounds_path
      preserved = @input_dir.join("adjusted_text_bounds.template.json")
      return preserved if preserved.file?

      @input_dir.join("adjusted_text_bounds.json")
    end

    def execute_apple_script!(apple_script, label:)
      stdout, stderr, status = @command_runner.call("osascript", "-e", apple_script)
      return stdout if status.success?

      details = [stdout, stderr].reject(&:empty?).join("\n")
      raise Error, "#{label}に失敗しました#{details.empty? ? '' : ":\n#{details}"}"
    rescue Errno::ENOENT => error
      raise Error, "osascriptを実行できません: #{error.message}"
    end

    def validate_outputs!
      missing = output_paths.values.reject { |path| path.file? && path.size.positive? }
      unless missing.empty?
        raise Error, "Illustrator出力が不足しています:\n#{missing.map { |path| "- #{path}" }.join("\n")}" 
      end

      log = @output_dir.join("inject_content_to_final_output.log").read
      errors = log.tr("\r", "\n").lines.grep(/^(?:\[ERROR\]|ERROR:)/)
      return if errors.empty?

      raise Error, "Illustratorログにエラーがあります:\n#{errors.join}"
    end

    def runtime_inline_files
      paths = [
        @job_dir.join(CONFIG_FILENAME),
        @input_dir.join("adjusted_text_bounds.json"),
        @input_dir.join("image_replace.config.json")
      ]
      paths.select(&:file?).to_h { |path| [path, path.read] }
    end

    def materialize_fallback_outputs!(illustrator_result)
      text = illustrator_result.to_s.strip
      return if text.empty?

      payload = JSON.parse(text)
      fallback_log = payload["fallbackLogText"].to_s
      fallback_adjusted = payload["fallbackAdjustedText"].to_s
      @output_dir.join("inject_content_to_final_output.log").write(fallback_log) unless fallback_log.empty?
      @output_dir.join("adjusted_text_bounds.json").write(fallback_adjusted) unless fallback_adjusted.empty?
      runtime_error = payload["runtimeError"].to_s
      raise Error, "Illustrator runtimeに失敗しました:\n#{runtime_error}" unless runtime_error.empty?
    rescue JSON::ParserError => error
      missing_sidecars = %w[
        inject_content_to_final_output.log
        adjusted_text_bounds.json
      ].reject { |filename| @output_dir.join(filename).file? }
      return if missing_sidecars.empty?

      raise Error, "Illustrator fallback resultを解析できません: #{error.message}"
    end

    def write_run_report!(started_at:)
      finished_at = Time.now
      report = {
        "startedAt" => started_at.iso8601,
        "finishedAt" => finished_at.iso8601,
        "durationSeconds" => (finished_at - started_at).round(3),
        "jobDirectory" => @job_dir.to_s,
        "runtime" => {
          JSX_FILENAME => Digest::SHA256.file(@job_dir.join(JSX_FILENAME)).hexdigest,
          CONFIG_FILENAME => Digest::SHA256.file(@job_dir.join(CONFIG_FILENAME)).hexdigest
        },
        "outputs" => output_paths.transform_values(&:to_s)
      }
      @output_dir.join("local_run.json").write(JSON.pretty_generate(report) + "\n")
    end

    def parse_json_object(path)
      parsed = JSON.parse(path.read)
      return parsed if parsed.is_a?(Hash)

      raise Error, "JSONオブジェクトではありません: #{path}"
    rescue JSON::ParserError => error
      raise Error, "JSONの解析に失敗しました: #{path}: #{error.message}"
    end
  end
end
