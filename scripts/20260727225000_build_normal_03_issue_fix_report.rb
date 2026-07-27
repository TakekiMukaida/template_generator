#!/usr/bin/env ruby
# frozen_string_literal: true

# normal-03の実物件出力2件について、今回指摘された6項目を同一証跡で判定する。

require "json"
require "open3"
require "pathname"

ROOT = Pathname(__dir__).parent
VERSION = ENV.fetch("NORMAL03_VERSION", "2026.07.27.2")
WORK = ROOT.join("work", "normal-03-#{VERSION}-candidate")
EVIDENCE = WORK.join("evidence", "source-parity-recovery")
LOCAL_JOBS = WORK.join("local-layout-jobs")
CHARACTER_STYLES = EVIDENCE.join("character-styles.json")
POINT_AUDIT = WORK.join(
  "evidence",
  "local-static",
  "point-background-audit.json",
)
REPORT = EVIDENCE.join("issue-fix-report.json")
EXPECTED_POINT_BOUNDS = {
  "fixed_point1_background" => {
    "left" => 204.222,
    "top" => -389.744,
    "right" => 327.17,
    "bottom" => -405.637,
  },
  "fixed_point2_point3_background" => {
    "left" => 329.805,
    "top" => -389.954,
    "right" => 494.106,
    "bottom" => -405.427,
  },
}.freeze
EXPECTED_ROOM_SIZE_UNIT_BOUNDS = {
  "left" => 612.196,
  "top" => -437.704,
  "right" => 619.919,
  "bottom" => -445.712,
}.freeze
OUTPUTS = {
  "chisan-output" => {
    "job" => "chisan-ichijoji-307",
    "afterImage" => "after-chisan-#{VERSION}-full-300dpi.png",
  },
  "eclair-output" => {
    "job" => "eclair-komatsushima-301",
    "afterImage" => "after-#{VERSION}-full-300dpi.png",
  },
}.freeze

def read_json(path)
  JSON.parse(path.read)
end

def close_number?(actual, expected, tolerance = 0.001)
  (actual.to_f - expected.to_f).abs <= tolerance
end

def bounds_match?(actual, expected)
  expected.all? do |key, value|
    close_number?(actual.fetch(key), value)
  end
end

def named_page_items(metadata, name)
  metadata.fetch("pageItems").select do |item|
    item["name"] == name
  end
end

def character_frame(character_styles, label, name)
  document = character_styles.fetch("documents").find do |entry|
    entry.fetch("label") == label
  end
  raise "character style document is missing: #{label}" unless document

  frame = document.fetch("frames").find do |entry|
    entry.fetch("name") == name
  end
  raise "character style frame is missing: #{label}/#{name}" unless frame

  frame
end

def character_style_matches?(character, font:, size:, scale:)
  character.fetch("postScriptName") == font &&
    close_number?(character.fetch("fontSize"), size) &&
    close_number?(character.fetch("horizontalScale"), scale) &&
    close_number?(character.fetch("verticalScale"), scale)
end

def room_type_source_style?(frame)
  frame.fetch("characters").all? do |character|
    scale = character.fetch("text").match?(/\d/) ? 130 : 100
    character_style_matches?(
      character,
      font: "KozMinPro-ExtraLight",
      size: 12.4,
      scale: scale,
    )
  end
end

def price_source_style?(frame)
  frame.fetch("characters").all? do |character|
    character_style_matches?(
      character,
      font: "KozMinPro-Medium",
      size: 24.801,
      scale: 100,
    )
  end
end

def completion_numeric_style?(frame)
  frame.fetch("characters").all? do |character|
    scale = character.fetch("text").match?(/\d/) ? 130 : 100
    character_style_matches?(
      character,
      font: "GenWanMin2JP-SB",
      size: 12.4,
      scale: scale,
    )
  end
end

def sales_label_pixel_difference(source_image, after_image)
  crop = "110x130+2130+1880"
  _output, error, status = Open3.capture3(
    "magick",
    "compare",
    "-metric",
    "AE",
    "#{source_image}[#{crop}]",
    "#{after_image}[#{crop}]",
    "null:",
  )
  raise "ImageMagick compare failed: #{error}" unless status.success?

  error[/\A\d+/].to_i
end

def log_issues(log_path)
  log_path.read.split(/\r?\n|\r/).filter_map do |line|
    next if line.strip.empty?

    case line
    when /\[WARN(?:ING)?\]|\bWARN(?:ING)?:/i
      ["warning", line]
    when /\[ERROR\]|\bERROR:/i
      ["error", line]
    when /\bFALLBACK\b/i
      ["fallback", line]
    end
  end
end

required_paths = [
  CHARACTER_STYLES,
  POINT_AUDIT,
  EVIDENCE.join("comparison", "source-full-300dpi.png"),
]
OUTPUTS.each do |label, output|
  required_paths.concat(
    [
      EVIDENCE.join("#{label.sub('-output', '')}-output-metadata.json"),
      EVIDENCE.join("comparison", output.fetch("afterImage")),
      LOCAL_JOBS.join(
        output.fetch("job"),
        "output",
        "adjusted_text_bounds.json",
      ),
      LOCAL_JOBS.join(
        output.fetch("job"),
        "output",
        "inject_content_to_final_output.log",
      ),
    ],
  )
end
missing_paths = required_paths.reject(&:file?)
abort("required evidence is missing:\n#{missing_paths.join("\n")}") unless
  missing_paths.empty?
abort("refusing to overwrite #{REPORT}") if REPORT.exist?

character_styles = read_json(CHARACTER_STYLES)
point_audit = read_json(POINT_AUDIT)
source_image = EVIDENCE.join("comparison", "source-full-300dpi.png")
warnings = []
errors = []
fallbacks = []
overflows = []
outputs = OUTPUTS.to_h do |label, output|
  job = output.fetch("job")
  adjusted = read_json(
    LOCAL_JOBS.join(job, "output", "adjusted_text_bounds.json"),
  )
  metadata = read_json(
    EVIDENCE.join("#{label.sub('-output', '')}-output-metadata.json"),
  )
  room_name = adjusted.dig("items", "room_name")
  point_backgrounds_source_parity =
    point_audit.fetch("status") == "pass" &&
    point_audit.fetch("issues").empty? &&
    EXPECTED_POINT_BOUNDS.all? do |name, bounds|
      items = named_page_items(metadata, name)
      items.length == 1 &&
        bounds_match?(items.first.fetch("visibleBounds"), bounds)
    end
  room_size_units = named_page_items(metadata, "fixed_room_size_unit")
  sales_label_difference = sales_label_pixel_difference(
    source_image,
    EVIDENCE.join("comparison", output.fetch("afterImage")),
  )

  adjusted.fetch("items").each do |name, item|
    next if item.fetch("fits", true) && item["warning"].nil?

    overflows << {
      "output" => label,
      "name" => name,
      "fits" => item["fits"],
      "warning" => item["warning"],
      "overflow" => item.dig("validation", "overflow"),
    }
  end
  log_issues(
    LOCAL_JOBS.join(job, "output", "inject_content_to_final_output.log"),
  ).each do |kind, line|
    entry = {"output" => label, "line" => line}
    warnings << entry if kind == "warning"
    errors << entry if kind == "error"
    fallbacks << entry if kind == "fallback"
  end

  room_type = character_frame(character_styles, label, "room_type")
  price = character_frame(character_styles, label, "price")
  completion = character_frame(
    character_styles,
    label,
    "completion_date_and_is_it_done",
  )
  [
    label,
    {
      "roomNameOneLine" =>
        room_name.fetch("fits") &&
        room_name.fetch("lineCount") == 1 &&
        !room_name.fetch("finalText").match?(/[\r\n]/),
      "pointBackgroundsSourceParity" => point_backgrounds_source_parity,
      "roomTypeSourceStyle" => room_type_source_style?(room_type),
      "roomSizeUnitPresent" =>
        room_size_units.length == 1 &&
        room_size_units.first.fetch("typename") == "CompoundPathItem" &&
        bounds_match?(
          room_size_units.first.fetch("visibleBounds"),
          EXPECTED_ROOM_SIZE_UNIT_BOUNDS,
        ),
      "salesLabelSourcePixelParity" => sales_label_difference.zero?,
      "priceSourceStyle" => price_source_style?(price),
      "completionNumericStyle" => completion_numeric_style?(completion),
      "evidence" => {
        "roomName" => {
          "text" => room_name.fetch("finalText"),
          "lineCount" => room_name.fetch("lineCount"),
          "fits" => room_name.fetch("fits"),
        },
        "salesLabelAbsoluteErrorPixels" => sales_label_difference,
        "roomType" => room_type.fetch("contents"),
        "completion" => completion.fetch("contents"),
      },
    },
  ]
end

all_checks_pass = outputs.values.all? do |output|
  output.reject { |key, _value| key == "evidence" }.values.all?(true)
end
status =
  if all_checks_pass &&
      warnings.empty? &&
      errors.empty? &&
      fallbacks.empty? &&
      overflows.empty?
    "pass"
  else
    "fail"
  end
report = {
  "schemaVersion" => 1,
  "templateId" => "normal-03",
  "version" => VERSION,
  "status" => status,
  "warnings" => warnings,
  "errors" => errors,
  "fallbacks" => fallbacks,
  "overflows" => overflows,
  "outputs" => outputs,
}
REPORT.write("#{JSON.pretty_generate(report)}\n")

puts "normal-03 #{VERSION} issue fix report status=#{status}"
puts "outputs=#{outputs.length}"
exit(status == "pass" ? 0 : 1)
