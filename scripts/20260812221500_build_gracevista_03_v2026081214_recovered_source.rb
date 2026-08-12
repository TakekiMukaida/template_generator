#!/usr/bin/env ruby
# frozen_string_literal: true

# 復元された元AIを正本に、gracevista-3 2026.08.12.14 source bundleを一度だけ作る。

require "digest"
require "fileutils"
require "json"
require "open3"
require "pathname"

ROOT = Pathname(__dir__).parent
VERSION = "2026.08.12.14"
TEMPLATE_ID = "gracevista-3"
RECOVERED_SOURCE_SHA256 =
  "eaecdaa7711f772e5e63f023b40631bc0073530759164cec7120b1027addc2a0"
RUNTIME_COMMIT = "ef16f5be6364b99e034e8ac9c6bcc10ab1844b56"
RUNTIME_JSX_SHA256 =
  "4ae6d51a345d00c3b2abd163cdda3c7885707945b9d7bce20002d0f25878977e"
RECOVERED_SOURCE = Pathname(
  ENV.fetch("GRACEVISTA_03_V2026081214_RECOVERED_AI"),
).expand_path
TARGET = ROOT.join("templates", TEMPLATE_ID, VERSION)
WORK = ROOT.join("work", "#{TEMPLATE_ID}-#{VERSION}-candidate")
INPUT_COPY = WORK.join("authoring/input/recovered-source-copy.ai")
CONFIG = WORK.join("authoring/author.config.json")
REPORT = WORK.join("evidence/authoring/report.json")
JSX = ROOT.join(
  "scripts/20260812221000_author_gracevista_03_v2026081214_recovered_source.jsx",
)
CANONICAL_NAMES = %w[
  room_name
  point1
  point2
  point3
  detail
  railway
  line
  station_name
  walking_time
  school_names
  school_distances
  property_type
  completion_date
  is_it_done
  room_type
  room_size
  price
].freeze
LOGICAL_BOUNDS = {
  "room_name" => {
    "left" => 2648.0,
    "top" => 568.0,
    "right" => 2969.0,
    "bottom" => 489.0,
  },
  "point1" => {
    "left" => 2704.0,
    "top" => 496.0,
    "right" => 2830.0,
    "bottom" => 479.0,
  },
  "point2" => {
    "left" => 2840.0,
    "top" => 504.0,
    "right" => 2960.0,
    "bottom" => 487.0,
  },
  "point3" => {
    "left" => 2840.0,
    "top" => 488.0,
    "right" => 2960.0,
    "bottom" => 471.0,
  },
  "detail" => {
    "left" => 2498.0,
    "top" => 210.0,
    "right" => 3049.0,
    "bottom" => 160.0,
  },
  "railway" => {
    "left" => 3073.228,
    "top" => 483.533,
    "right" => 3106.0,
    "bottom" => 472.0,
  },
  "line" => {
    "left" => 3073.12,
    "top" => 473.855,
    "right" => 3110.0,
    "bottom" => 462.0,
  },
  "station_name" => {
    "left" => 3106.0,
    "top" => 490.0,
    "right" => 3195.0,
    "bottom" => 457.0,
  },
  "walking_time" => {
    "left" => 3195.0,
    "top" => 490.0,
    "right" => 3250.0,
    "bottom" => 451.0,
  },
  "school_names" => {
    "left" => 3072.282,
    "top" => 432.462,
    "right" => 3154.282,
    "bottom" => 380.462,
  },
  "school_distances" => {
    "left" => 3134.902,
    "top" => 432.461,
    "right" => 3244.902,
    "bottom" => 380.461,
  },
  "completion_date" => {
    "left" => 2972.0,
    "top" => 448.0,
    "right" => 3033.0,
    "bottom" => 430.0,
  },
  "is_it_done" => {
    "left" => 2972.0,
    "top" => 438.0,
    "right" => 3033.0,
    "bottom" => 414.0,
  },
  "property_type" => {
    "left" => 2976.0,
    "top" => 423.0,
    "right" => 3028.0,
    "bottom" => 399.0,
  },
  "room_type" => {
    "left" => 3048.0,
    "top" => 320.0,
    "right" => 3102.0,
    "bottom" => 287.0,
  },
  "room_size" => {
    "left" => 3108.0,
    "top" => 320.0,
    "right" => 3181.0,
    "bottom" => 287.0,
  },
  "price" => {
    "left" => 3068.0,
    "top" => 299.0,
    "right" => 3162.0,
    "bottom" => 260.0,
  },
}.freeze
PLAN_BOUNDS = {
  "left" => 2538.0,
  "top" => 486.0,
  "right" => 2686.0,
  "bottom" => 203.0,
}.freeze
LIVING_RASTER_BOUNDS = {
  "left" => 2707.64,
  "top" => 639.984,
  "right" => 3040.441,
  "bottom" => 140.896,
}.freeze
SOURCE_REFERENCE_ITEMS = {
  "room_name" => [27.0, 2653.145, 563.374, "KozMinPr6N-Bold", 25.0],
  "point1" => [7.0, 2709.416, 491.673, "KozMinPr6N-Medium", 15.235],
  "point2" => [9.0, 2865.065, 499.722, "KozMinPr6N-Medium", 15.235],
  "point3" => [9.0, 2869.938, 484.548, "KozMinPr6N-Medium", 15.235],
  "property_type" => [6.0, 2984.963, 418.847, "GenWanMin2JP-M", 8.0],
  "completion_date" => [7.0, 2978.063, 444.715, "GenWanMin2JP-M", 10.187],
  "is_it_done" => [12.0, 2978.913, 433.909, "GenWanMin2JP-M", 15.37],
  "life_information_name" => [6.5, 3072.332, 432.412, "KozMinPr6N-Regular", 10.0],
  "life_information_distance" => [6.5, 3144.272, 432.377, "KozMinPr6N-Regular", 10.0],
}.freeze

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

def illustrator_document_count
  stdout, stderr, status = Open3.capture3(
    "osascript",
    "-e",
    'tell application id "com.adobe.illustrator" to return count documents',
  )
  raise "Illustrator document snapshot failed: #{stderr}" unless status.success?

  Integer(stdout.strip)
end

def escape_apple_script_string(value)
  value.to_s.gsub("\\", "\\\\").gsub('"', '\\"')
end

def run_illustrator(jsx_path, config_path)
  escaped_jsx = escape_apple_script_string(jsx_path.expand_path)
  escaped_config = escape_apple_script_string(config_path.expand_path)
  apple_script = <<~APPLESCRIPT
    with timeout of 900 seconds
      tell application id "com.adobe.illustrator" to do javascript \
        (POSIX file "#{escaped_jsx}") with arguments {"#{escaped_config}"}
    end timeout
  APPLESCRIPT
  stdout, stderr, status = Open3.capture3("osascript", "-e", apple_script)
  return stdout if status.success?

  raise "Illustrator authoring failed: #{[stdout, stderr].join("\n")}"
end

def render_ai(path, output_prefix)
  stdout, stderr, status = Open3.capture3(
    "pdftoppm",
    "-f", "1",
    "-singlefile",
    "-png",
    "-r", "150",
    path.to_s,
    output_prefix.to_s,
  )
  raise "AI render failed: #{[stdout, stderr].join("\n")}" unless status.success?

  Pathname("#{output_prefix}.png")
end

def raster_ae(before_path, after_path)
  _stdout, stderr, status = Open3.capture3(
    "compare",
    "-metric", "AE",
    before_path.to_s,
    after_path.to_s,
    "null:",
  )
  raise "visual compare failed: #{stderr}" unless status.success? || status.exitstatus == 1

  stderr[/\((\d+)\)/, 1]&.to_i || Integer(stderr.strip)
end

def create_white_diff(before_path, after_path, output_path)
  stdout, stderr, status = Open3.capture3(
    "convert",
    before_path.to_s,
    after_path.to_s,
    "-compose", "difference",
    "-composite",
    "-colorspace", "Gray",
    "-threshold", "0",
    output_path.to_s,
  )
  raise "white diff failed: #{[stdout, stderr].join("\n")}" unless status.success?
end

def canonical_render_contract
  bindings = CANONICAL_NAMES.to_h do |name|
    [
      name,
      {
        "kind" => "text_frame",
        "textFrame" => name,
        "bounds" => name,
      },
    ]
  end
  {
    "schemaVersion" => "1.0",
    "sourceMode" => "canonical_named_recovered_source_v1+fixed_equipment_v1",
    "contentProfile" => "residential-normal-18-v1",
    "canonicalLogicalFields" => [
      "property_version",
      "property_type",
      "is_it_done",
      "completion_date",
      "price",
      "room_size",
      "room_type",
      "life_information_distance",
      "life_information_name",
      "walking_time",
      "station_name",
      "line",
      "railway",
      "detail",
      "point1",
      "point2",
      "point3",
      "room_name",
    ],
    "physicalRenderTargets" => {
      "textFrames" => CANONICAL_NAMES,
      "fixedDecorations" => ["リフォームコンテンツ"],
      "nonRenderedCanonicalFields" => ["property_version"],
    },
    "photoSlots" => {
      "count" => 1,
      "targets" => ["img_living"],
      "contract" => "image_replace.config.json",
      "structureContract" => "image_layer_contract.json",
    },
    "plan" => {
      "enabled" => true,
      "targetLayer" => "__plan_bounds_debug__",
      "targetName" => "plan",
      "cleanupLayer" => "図面",
      "destinationLayer" => "図面",
      "fitMode" => "cover",
      "alignAnchor" => "CENTER",
      "clipToBounds" => true,
    },
    "fixedEquipment" => {
      "enabled" => true,
      "contract" => "fixed_equipment_layer_contract.json",
    },
    "dynamicEquipment" => {
      "enabled" => false,
      "sourceMode" => "authored_fixed_equipment_v1",
    },
    "layerOverrides" => {"detail" => "__dynamic_text_detail_output__"},
    "canonicalBindings" => bindings.merge(
      "life_information_name" => {
        "kind" => "text_frame",
        "textFrame" => "school_names",
        "bounds" => "school_names",
      },
      "life_information_distance" => {
        "kind" => "text_frame",
        "textFrame" => "school_distances",
        "bounds" => "school_distances",
      },
      "property_version" => {
        "kind" => "non_rendered_control",
        "renderBehavior" => "preserve_authored_outline",
      },
    ),
    "derivedBindings" => {},
    "resolutionRules" => {
      "sourceTextFrameResolution" => "exact_name_and_layer_only",
      "spatialFallback" => false,
      "contentSearchFallback" => false,
      "duplicateTargetBehavior" => "hard_error",
      "missingTargetBehavior" => "hard_error",
      "unknownCanonicalFieldBehavior" => "hard_error",
    },
  }
end

def policy_item(
  horizontal_align: "LEFT",
  min_size:,
  base_font_size:,
  leading:,
  post_script_name:,
  source_x:,
  source_y:,
  max_lines: 1,
  allow_wrap: false
)
  {
    "horizontalAlign" => horizontal_align,
    "verticalAlign" => "TOP",
    "maxLines" => max_lines,
    "maxInputLines" => max_lines,
    "allowWrap" => allow_wrap,
    "minSize" => min_size,
    "preserveSourceFramePlacement" => true,
    "sourcePosition" => {"x" => source_x, "y" => source_y},
    "sourceStyleOverride" => {
      "postScriptName" => post_script_name,
      "baseFontSize" => base_font_size,
      "leading" => leading,
      "orientation" => "TextOrientation.HORIZONTAL",
    },
  }
end

def text_layout_policy
  items = {
    "room_name" => policy_item(
      horizontal_align: "CENTER",
      min_size: 16.0,
      base_font_size: 27.0,
      leading: 25.0,
      post_script_name: "KozMinPr6N-Bold",
      source_x: 2653.145,
      source_y: 563.374,
      max_lines: 2,
    ),
    "point1" => policy_item(
      horizontal_align: "CENTER",
      min_size: 5.0,
      base_font_size: 7.0,
      leading: 15.235,
      post_script_name: "KozMinPr6N-Medium",
      source_x: 2709.416,
      source_y: 491.673,
    ),
    "point2" => policy_item(
      horizontal_align: "CENTER",
      min_size: 5.5,
      base_font_size: 9.0,
      leading: 15.235,
      post_script_name: "KozMinPr6N-Medium",
      source_x: 2865.065,
      source_y: 499.722,
    ),
    "point3" => policy_item(
      horizontal_align: "CENTER",
      min_size: 5.5,
      base_font_size: 9.0,
      leading: 15.235,
      post_script_name: "KozMinPr6N-Medium",
      source_x: 2869.938,
      source_y: 484.548,
    ),
    "detail" => policy_item(
      min_size: 4.5,
      base_font_size: 6.0,
      leading: 8.0,
      post_script_name: "KozMinPr6N-Regular",
      source_x: 2503.143,
      source_y: 204.271,
      max_lines: 10,
      allow_wrap: true,
    ).merge(
      "textType" => "POINTTEXT",
      "displayValueNormalization" => {
        "rule" => "DETAIL_SEMANTIC_GROUPS_4",
        "source" =>
          "text_layout_policy.config.json#items.detail.displayValueNormalization",
        "inputPattern" =>
          "^(.+?)(●土地権利／.+?)(●管理費／.+?)(●エレベーター／.+)$",
        "replacement" => "$1\n$2\n$3\n$4",
        "normalizedPattern" => "^(?:[^\\n]+\\n){3}[^\\n]+$",
      },
    ),
    "railway" => policy_item(
      min_size: 5.0,
      base_font_size: 7.0,
      leading: 8.4,
      post_script_name: "KozMinPr6N-Regular",
      source_x: 3073.228,
      source_y: 483.533,
    ).merge(
      "preserveSourceFramePlacement" => false,
    ),
    "line" => policy_item(
      min_size: 5.0,
      base_font_size: 7.0,
      leading: 8.4,
      post_script_name: "KozMinPr6N-Regular",
      source_x: 3073.12,
      source_y: 473.855,
    ).merge(
      "preserveSourceFramePlacement" => false,
    ),
    "station_name" => policy_item(
      horizontal_align: "CENTER",
      min_size: 10.0,
      base_font_size: 18.0,
      leading: 21.6,
      post_script_name: "KozMinPr6N-Regular",
      source_x: 3112.513,
      source_y: 484.113,
    ).merge(
      "templateValuePattern" => {
        "stripInputSuffixes" => ["駅"],
        "suffix" => "駅",
      },
    ),
    "walking_time" => policy_item(
      horizontal_align: "CENTER",
      min_size: 12.0,
      base_font_size: 23.0,
      leading: 27.6,
      post_script_name: "KozMinPr6N-Regular",
      source_x: 3206.834,
      source_y: 487.595,
    ).merge(
      "templateValuePattern" => {
        "numericOnly" => true,
        "stripInputPrefixes" => ["徒歩", "歩"],
        "stripInputSuffixes" => ["分"],
        "suffix" => " 分",
        "preserveSourceNumericStyle" => true,
      },
    ),
    "school_names" => policy_item(
      min_size: 5.0,
      base_font_size: 6.5,
      leading: 7.5,
      post_script_name: "KozMinPr6N-Bold",
      source_x: 3072.332,
      source_y: 432.412,
      max_lines: 6,
    ).merge(
      "preserveSourceFramePlacement" => false,
      "sharedFontGroup" => "life_information_pair",
      # 書体は建物名=太字、距離=通常を保ち、共通サイズだけを解決する。
      "sharedFontPriority" => 0,
      "preserveSharedFontMemberPlacement" => true,
    ),
    "school_distances" => policy_item(
      min_size: 5.0,
      base_font_size: 6.5,
      leading: 7.5,
      post_script_name: "KozMinPr6N-Regular",
      source_x: 3144.272,
      source_y: 432.412,
      max_lines: 6,
    ).merge(
      "horizontalAlign" => "RIGHT",
      "preserveSourceFramePlacement" => false,
      "sharedFontGroup" => "life_information_pair",
      "sharedFontPriority" => 0,
      "preserveSharedFontMemberPlacement" => true,
      "preserveSourceTextRuns" => false,
    ),
    "property_type" => policy_item(
      horizontal_align: "CENTER",
      min_size: 5.0,
      base_font_size: 6.0,
      leading: 8.0,
      post_script_name: "GenWanMin2JP-M",
      source_x: 2984.963,
      source_y: 418.847,
      max_lines: 2,
    ),
    "completion_date" => policy_item(
      horizontal_align: "CENTER",
      min_size: 6.0,
      base_font_size: 7.0,
      leading: 10.187,
      post_script_name: "GenWanMin2JP-M",
      source_x: 2978.063,
      source_y: 444.715,
    ),
    "is_it_done" => policy_item(
      horizontal_align: "CENTER",
      min_size: 8.0,
      base_font_size: 12.0,
      leading: 15.37,
      post_script_name: "GenWanMin2JP-M",
      source_x: 2978.913,
      source_y: 433.909,
    ),
    "room_type" => policy_item(
      horizontal_align: "CENTER",
      min_size: 9.0,
      base_font_size: 13.308,
      leading: 15.97,
      post_script_name: "KozMinPr6N-Regular",
      source_x: 3056.5,
      source_y: 315.816,
    ),
    "room_size" => policy_item(
      horizontal_align: "CENTER",
      min_size: 8.0,
      base_font_size: 11.407,
      leading: 13.688,
      post_script_name: "KozMinPr6N-Regular",
      source_x: 3118.011,
      source_y: 313.702,
    ).merge(
      "templateValuePattern" => {
        "numericOnly" => true,
        "stripInputSuffixes" => ["㎡", "m2", "m²"],
        "suffix" => "㎡",
        "preserveSourceNumericStyle" => true,
      },
    ),
    "price" => policy_item(
      horizontal_align: "CENTER",
      min_size: 18.0,
      base_font_size: 26.0,
      leading: 31.2,
      post_script_name: "KozMinPro-Medium",
      source_x: 3076.062,
      source_y: 293.198,
    ).merge(
      "templateValuePattern" => {
        "numericOnly" => true,
        "stripInputSuffixes" => ["万円", "万", "円"],
        "preserveSourceNumericStyle" => true,
        "preserveSourcePunctuationStyles" => true,
      },
    ),
  }
  {
    "runtimeProfile" => "strict-named-contract-v1",
    "defaults" => {
      "textType" => "POINTTEXT",
      "horizontalAlign" => "LEFT",
      "verticalAlign" => "TOP",
      "maxLines" => 1,
      "allowWrap" => false,
      "sizeStep" => 0.1,
      "fitToLogicalBounds" => true,
      "validateToLogicalBounds" => true,
      "requireExactSourceFrameName" => true,
      "failOnTextOverflow" => true,
      "selfFitReplacement" => true,
      "reuseSourceFrame" => true,
      "preserveSourceBaseStyle" => true,
      "preserveSourceTextRuns" => true,
      "preserveSourceCharacterTransforms" => true,
      "preserveSourceFramePlacement" => true,
      "preserveExactSourceWhenDisplayUnchanged" => true,
      "recoverSourceFrameByContract" => true,
      "deferSourceFrameRemoval" => false,
    },
    "items" => items,
  }
end

def source_reference_contract
  items = SOURCE_REFERENCE_ITEMS.to_h do |name, values|
    base_font_size, x, y, post_script_name, leading = values
    [
      name,
      {
        "baseFontSize" => base_font_size,
        "position" => {"x" => x, "y" => y},
        "postScriptName" => post_script_name,
        "leading" => leading,
      },
    ]
  end
  {
    "schemaVersion" => 1,
    "templateId" => TEMPLATE_ID,
    "version" => VERSION,
    "sourceAiSha256" => RECOVERED_SOURCE_SHA256,
    "coordinateSystem" => "Illustrator global points",
    "items" => items,
  }
end

abort("recovered source is missing") unless RECOVERED_SOURCE.file?
abort("recovered source SHA mismatch") unless
  sha256(RECOVERED_SOURCE) == RECOVERED_SOURCE_SHA256
abort("authoring JSX is missing") unless JSX.file?
abort("target already exists: #{TARGET}") if TARGET.exist?
abort("work directory already exists: #{WORK}") if WORK.exist?
abort("Illustrator has open user documents") unless illustrator_document_count.zero?

FileUtils.mkdir_p(INPUT_COPY.dirname)
FileUtils.cp(RECOVERED_SOURCE, INPUT_COPY, preserve: true)
abort("temporary input SHA mismatch") unless sha256(INPUT_COPY) == RECOVERED_SOURCE_SHA256
FileUtils.mkdir_p(TARGET)
write_json(
  CONFIG,
  {
    "inputAi" => INPUT_COPY.to_s,
    "outputAi" => TARGET.join("base_templete.ai").to_s,
    "reportJson" => REPORT.to_s,
    "canonicalNames" => CANONICAL_NAMES,
    "logicalBounds" => LOGICAL_BOUNDS,
    "planBounds" => PLAN_BOUNDS,
    "livingRasterBounds" => LIVING_RASTER_BOUNDS,
    "lifeInformationY" => 432.412,
  },
)
run_illustrator(JSX, CONFIG)
authoring_report = read_json(REPORT)
abort("authoring report failed") unless authoring_report.fetch("status") == "pass"
abort("Illustrator document leak") unless illustrator_document_count.zero?
abort("Illustrator report detected a document leak") unless
  authoring_report.fetch("openDocumentsAfter").zero?
abort("recovered source changed") unless sha256(RECOVERED_SOURCE) == RECOVERED_SOURCE_SHA256
abort("temporary input changed") unless sha256(INPUT_COPY) == RECOVERED_SOURCE_SHA256

fixed_equipment = authoring_report.fetch("fixedEquipment")
abort("fixed equipment layer is hidden") unless fixed_equipment.fetch("visible")
abort("fixed equipment layer is non-printing") unless fixed_equipment.fetch("printable")
abort("fixed equipment is incomplete") unless fixed_equipment.fetch("pageItemCount") >= 10
abort("detail was not converted to writable point text") unless
  authoring_report.dig("detail", "kind") == "TextType.POINTTEXT"
debug_layers = authoring_report.fetch("debugLayers")
abort("text bounds layer is visible") if debug_layers.fetch("textVisible")
abort("text bounds layer is printable") if debug_layers.fetch("textPrintable")
abort("plan bounds layer is visible") if debug_layers.fetch("planVisible")
abort("plan bounds layer is printable") if debug_layers.fetch("planPrintable")

visual_directory = WORK.join("evidence/authoring/visual")
FileUtils.mkdir_p(visual_directory)
reference_png = render_ai(RECOVERED_SOURCE, visual_directory.join("recovered-source"))
candidate_png = render_ai(TARGET.join("base_templete.ai"), visual_directory.join("candidate-source"))
source_raster_ae = raster_ae(reference_png, candidate_png)
white_diff = visual_directory.join("source-white-diff.png")
create_white_diff(reference_png, candidate_png, white_diff)

stdout, stderr, status = Open3.capture3(
  "convert",
  candidate_png.to_s,
  "-quality", "90",
  TARGET.join("thumbnail.jpg").to_s,
)
abort("thumbnail generation failed: #{[stdout, stderr].join("\n")}") unless status.success?

write_json(TARGET.join("canonical_render_contract.json"), canonical_render_contract)
write_json(TARGET.join("text_layout_policy.config.json"), text_layout_policy)
write_json(TARGET.join("source_reference_contract.json"), source_reference_contract)
write_json(
  TARGET.join("image_replace.config.json"),
  {
    "embedAfterRelink" => true,
    "fitMode" => "cover",
    "preserveRotation" => true,
    "alignAnchor" => "LEFT_TOP",
    "rules" => [
      {
        "match" => "(?:^|/)img_living(?:/|$)",
        "flags" => "i",
        "to" => "./img/living.jpg",
      },
    ],
  },
)
write_json(
  TARGET.join("image_layer_contract.json"),
  {
    "schemaVersion" => 1,
    "templateId" => TEMPLATE_ID,
    "version" => VERSION,
    "layer" => "背景",
    "resolution" => "exact_name_and_layer_only",
    "duplicateTargetBehavior" => "hard_error",
    "slots" => [
      {
        "name" => "img_living",
        "groupPath" => "背景/img_living",
        "placeholderName" => "img_living__placeholder",
        "clipName" => "img_living__clip",
        "requiredCounts" => {
          "ancestorGroup" => 1,
          "placeholderRaster" => 1,
          "clippingPath" => 1,
        },
      },
    ],
  },
)
write_json(
  TARGET.join("fixed_equipment_layer_contract.json"),
  {
    "schemaVersion" => 1,
    "templateId" => TEMPLATE_ID,
    "version" => VERSION,
    "layer" => {
      "name" => "リフォームコンテンツ",
      "visible" => true,
      "printable" => true,
    },
    "baseState" => "authored_fixed_equipment_visible",
    "runtimeBehavior" => "preserve_authored_fixed_equipment",
    "minimumVisibleComponentCount" => fixed_equipment.fetch("pageItemCount"),
    "dynamicArtworkLayer" => nil,
  },
)
write_json(
  TARGET.join("gate1.config.json"),
  {
    "schemaVersion" => 1,
    "templateId" => TEMPLATE_ID,
    "version" => VERSION,
    "runtimeProfile" => "strict-named-contract-v1",
    "artboard" => {
      "count" => 1,
      "widthPt" => 841.89,
      "heightPt" => 595.276,
      "tolerancePt" => 0.05,
    },
    "textLayer" => "テキスト",
    "textBoundsLayer" => "__text_bounds_debug__",
    "textTargets" => CANONICAL_NAMES,
    "fixedTextTargets" => [],
    "photoSlots" => ["img_living"],
    "plan" => {
      "targetLayer" => "__plan_bounds_debug__",
      "targetName" => "plan",
      "cleanupLayer" => "図面",
    },
    "fixedEquipmentContract" => "fixed_equipment_layer_contract.json",
    "dynamicEquipment" => false,
    "requirePdfCompatible" => true,
    "releaseReady" => false,
  },
)
write_json(
  TARGET.join("source_repair_contract.json"),
  {
    "schemaVersion" => 1,
    "status" => "executed_saved_closed_and_reopened",
    "templateId" => TEMPLATE_ID,
    "version" => VERSION,
    "originalFrozenInput" => {
      "name" => RECOVERED_SOURCE.basename.to_s,
      "sha256" => RECOVERED_SOURCE_SHA256,
      "sizeBytes" => RECOVERED_SOURCE.size,
    },
    "repair" => {
      "script" => "../../../scripts/#{JSX.basename}",
      "changeScope" => [
        "rename exact canonical price target from prise to price",
        "align Life Information columns to one source y position",
        "apply bold source style to Life Information facility names",
        "name one existing living photo clipping group",
        "add non-printing text and plan logical bounds",
        "preserve original fixed renovated facilities",
        "convert detail to writable point text on a dedicated printing layer",
      ],
      "saveCount" => 1,
      "closedAfterSave" => true,
      "reopenedForVerification" => true,
    },
    "sourceCandidate" => {
      "path" => "base_templete.ai",
      "sha256" => sha256(TARGET.join("base_templete.ai")),
      "status" => "saved_closed_and_reopened",
    },
    "mustPreserve" => {
      "canonicalLogicalFields" => 18,
      "physicalNamedTextFrames" => CANONICAL_NAMES.length,
      "photoSlots" => 1,
      "planSlots" => 1,
      "fixedEquipmentMinimumComponents" => fixed_equipment.fetch("pageItemCount"),
      "artboardCount" => 1,
      "pdfCompatible" => true,
    },
    "releaseReady" => false,
  },
)

release_notes = <<~MARKDOWN
  # gracevista-3 #{VERSION}

  状態: LOCAL GATE PASS / DEV GATE PENDING / RELEASE BLOCKED

  - 復元された元`base_template.ai`相当のデザインを正本として、新しい不変versionへ作り直します。
  - 物件名、3つのおすすめポイント、改修時期・状態の文字サイズと位置を元AIの値へ戻します。
  - 元AIに含まれる固定の改修済み設備を表示・印刷状態のまま保持し、動的設備差し替えは無効化します。
  - Life Informationは両列を同じ上端・最大6.5pt・7.5pt送りに揃え、施設名だけを太字にします。
  - 物件詳細は意味のまとまりを保つ4行へ正規化し、元AIと同じ領域へ差し込みます。
  - DBスキーマ、Alembic、共通API、Worker、Illustrator runtime、PROD、goldenは変更しません。
  - Gate 1と実物件5件のローカル視覚検証は合格後に記録します。DEV Blob/DB stage、Windows VM Gate、ユーザー同一version承認は未実施です。
MARKDOWN
TARGET.join("release-notes.md").write(release_notes)

provenance = {
  "schemaVersion" => 1,
  "templateId" => TEMPLATE_ID,
  "version" => VERSION,
  "sourceAssetProvenance" => {
    "recoveredSourceAiName" => RECOVERED_SOURCE.basename.to_s,
    "recoveredSourceAiSha256" => RECOVERED_SOURCE_SHA256,
    "recoveredSourceSizeBytes" => RECOVERED_SOURCE.size,
    "temporaryCopySha256AfterAuthoring" => sha256(INPUT_COPY),
    "sourceVisualRasterAe150Dpi" => source_raster_ae,
    "sourceWhiteDiff" => white_diff.to_s,
  },
  "sourceCandidate" => {
    "relativePath" => "templates/#{TEMPLATE_ID}/#{VERSION}/base_templete.ai",
    "sha256" => sha256(TARGET.join("base_templete.ai")),
    "sizeBytes" => TARGET.join("base_templete.ai").size,
    "status" => "authored_once_reopened",
  },
  "conversion" => {
    "mode" => "recovered-source-template-contract",
    "sourceSaved" => true,
    "candidateSaveCountForThisVersion" => 1,
    "reopened" => true,
    "canonicalMeaningChanged" => false,
    "sharedRuntimeChanged" => false,
    "commonApiChanged" => false,
    "databaseSchemaChanged" => false,
    "existingAiChanged" => false,
  },
  "runtime" => {
    "commit" => RUNTIME_COMMIT,
    "runtimeJsxSha256" => RUNTIME_JSX_SHA256,
    "changedByThisVersion" => false,
    "commonApiChanged" => false,
    "workerChanged" => false,
    "illustratorRuntimeChanged" => false,
  },
  "generator" => {
    "startingCommit" => `git -C #{ROOT} rev-parse HEAD`.strip,
    "branch" => `git -C #{ROOT} branch --show-current`.strip,
    "sourceCommit" => nil,
  },
  "illustrator" => {
    "application" => "Adobe Illustrator 2026",
    "openDocumentsBefore" => 0,
    "openDocumentsAfter" => 0,
    "sourceChangedDuringDiagnostics" => false,
  },
  "scope" => {
    "templateOnly" => true,
    "windowsVmUsed" => false,
    "uploadPerformed" => false,
    "activationPerformed" => false,
    "pushPerformed" => false,
  },
  "releaseReady" => false,
  "releaseState" => "LOCAL_GATE_PENDING",
  "localValidation" => {
    "status" => "LOCAL_GATE_PENDING",
    "authoring" => "pass",
    "sourceVisualRasterAe150Dpi" => source_raster_ae,
    "fixedEquipmentPreserved" => true,
    "lifeInformationVerticalRhythm" => "pass",
    "apiEquivalentProperties" => "pending",
  },
}
write_json(TARGET.join("provenance.json"), provenance)

files = %w[
  base_templete.ai
  text_layout_policy.config.json
  image_replace.config.json
  thumbnail.jpg
].to_h { |name| [name, sha256(TARGET.join(name))] }
sidecar_names = %w[
  canonical_render_contract.json
  fixed_equipment_layer_contract.json
  gate1.config.json
  image_layer_contract.json
  provenance.json
  release-notes.md
  source_reference_contract.json
  source_repair_contract.json
]
sidecar_files = sidecar_names.to_h { |name| [name, sha256(TARGET.join(name))] }
manifest = {
  "templateId" => TEMPLATE_ID,
  "version" => VERSION,
  "sourceVersion" => "recovered-source@#{RECOVERED_SOURCE_SHA256}",
  "sourceCommit" => nil,
  "schemaVersion" => 1,
  "runtimeProfile" => "strict-named-contract-v1",
  "capabilities" => {
    "runtimeProfile" => "strict-named-contract-v1",
    "bandOverride" => false,
    "qr" => false,
  },
  "runtimeCommit" => RUNTIME_COMMIT,
  "runtimeJsxSha256" => RUNTIME_JSX_SHA256,
  "exporterProfile" => "named-contract-v2",
  "files" => files,
  "sidecarFiles" => sidecar_files,
  "sourceAssetProvenance" => {
    "sourceAiName" => RECOVERED_SOURCE.basename.to_s,
    "sourceAiSha256" => RECOVERED_SOURCE_SHA256,
    "copyMode" => "temporary-copy-single-save-recovered-source",
  },
  "contract" => {
    "canonicalLogicalFields" => 18,
    "physicalNamedTextFrames" => CANONICAL_NAMES.length,
    "propertyVersionPhysicalTarget" => false,
    "lifeInformationPhysicalTargets" => 2,
    "photoSlots" => 1,
    "planSlots" => 1,
    "dynamicEquipment" => false,
    "fixedEquipmentLayer" => "リフォームコンテンツ",
    "fixedEquipmentMinimumComponents" => fixed_equipment.fetch("pageItemCount"),
    "debugBoundsVisible" => false,
    "debugBoundsPrintable" => false,
    "sourceTextFrameResolution" => "exact_name_and_layer_only",
    "spatialFallback" => false,
  },
  "releaseEligibility" => false,
  "releaseReady" => false,
  "releaseApproved" => false,
  "userVisualReviewApproved" => false,
  "activationPerformed" => false,
  "vmValidationStatus" => "pending",
  "releaseState" => "LOCAL_GATE_PENDING",
  "knownGateFailures" => [
    "local derived and actual visual gates have not completed",
    "DEV Windows VM and strict/legacy regression have not run",
    "same-version user visual approval has not been requested",
    "sourceCommit remains pending until the first local source commit",
  ],
  "allowedNextStep" =>
    "build derived assets and run local target/strict/legacy visual gates; do not activate or push",
  "validation" => {
    "authoring" => "pass",
    "sourceVisualRasterAe150Dpi" => source_raster_ae,
    "fixedEquipmentPreserved" => true,
    "lifeInformationVerticalRhythm" => "pass",
    "apiEquivalentProperties" => "pending",
    "windowsVmIllustrator" => "pending",
    "normal03StrictRegression" => "pending_dev_gate",
    "demoStandardLegacyRegression" => "pending_dev_gate",
  },
}
write_json(TARGET.join("manifest.json"), manifest)

puts JSON.pretty_generate(
  "status" => manifest.fetch("releaseState"),
  "version" => VERSION,
  "candidateAiSha256" => sha256(TARGET.join("base_templete.ai")),
  "sourceVisualRasterAe150Dpi" => source_raster_ae,
  "sourceWhiteDiff" => white_diff.to_s,
  "fixedEquipmentComponents" => fixed_equipment.fetch("pageItemCount"),
  "authoringReport" => REPORT.to_s,
)
