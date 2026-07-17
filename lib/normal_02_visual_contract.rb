# frozen_string_literal: true

require "digest"
require "json"

module Normal02VisualContract
  REQUIRED_NAMES = %w[
    property_version property_type is_it_done completion_date price room_size
    room_type life_information_distance life_information_name walking_time
    station_name line railway detail point3 point2 point1 room_name
  ].freeze

  SOURCE_REFERENCE = {
    "property_type" => {
      "postScriptName" => "GenWanMin2JP-SB",
      "baseFontSize" => 16.216,
      "justification" => "Justification.CENTER",
      "sourceBounds" => [155.434, -63.026, 311.917, -86.231]
    },
    "completion_date" => {
      "postScriptName" => "GenWanMin2JP-SB",
      "baseFontSize" => 12.4,
      "justification" => "Justification.CENTER",
      "sourceBounds" => [149.754, -38.579, 299.516, -61.647]
    },
    "price" => {
      "postScriptName" => "KozMinPro-Medium",
      "baseFontSize" => 24.801,
      "justification" => "Justification.LEFT",
      "sourceBounds" => [540.477, -453.658, 604.06, -485.064]
    },
    "room_size" => {
      "postScriptName" => "KozMinPro-ExtraLight",
      "baseFontSize" => 9.539,
      "justification" => "Justification.RIGHT",
      "sourceBounds" => [582.088, -434.876, 612.548, -449.161]
    },
    "room_type" => {
      "postScriptName" => "KozMinPro-ExtraLight",
      "baseFontSize" => 12.4,
      "justification" => "Justification.RIGHT",
      "sourceBounds" => [528.971, -432.176, 562.162, -450.747]
    },
    "room_name" => {
      "postScriptName" => "GenWanMin2JP-M",
      "baseFontSize" => 25.755,
      "justification" => "Justification.LEFT",
      "sourceBounds" => [200.08, -357.523, 489.283, -394.301]
    },
    "point1" => {
      "postScriptName" => "GenWanMin2JP-SB",
      "baseFontSize" => 9.539,
      "justification" => "Justification.CENTER",
      "sourceBounds" => [219.486, -393.105, 311.905, -406.756]
    },
    "point2" => {
      "postScriptName" => "GenWanMin2JP-SB",
      "baseFontSize" => 9.539,
      "justification" => "Justification.CENTER",
      "sourceBounds" => [353.96, -393.104, 471.372, -406.755]
    },
    "walking_time" => {
      "postScriptName" => "GenWanMin2JP-SB",
      "baseFontSize" => 23.847,
      "justification" => "Justification.LEFT",
      "sourceBounds" => [104.38, -469.255, 118.187, -503.547]
    },
    "station_name" => {
      "postScriptName" => "GenWanMin2JP-SB",
      "baseFontSize" => 17.17,
      "justification" => "Justification.LEFT",
      "sourceBounds" => [41.815, -474.111, 93.165, -498.682]
    },
    "life_information_name" => {
      "postScriptName" => "GenWanMin2JP-SB",
      "baseFontSize" => 6.677,
      "justification" => "Justification.LEFT",
      "sourceBounds" => [152.515, -459.539, 226.517, -497.71]
    },
    "life_information_distance" => {
      "postScriptName" => "GenWanMin2JP-SB",
      "baseFontSize" => 6.677,
      "justification" => "Justification.RIGHT",
      "sourceBounds" => [235.869, -459.539, 289.558, -497.71]
    },
    "detail" => {
      "postScriptName" => "KozGoPr6N-Medium",
      "baseFontSize" => 7.0,
      "justification" => "Justification.FULLJUSTIFYLASTLINELEFT",
      "sourceBounds" => [672.914, -332.672, 819.617, -499.511]
    }
  }.freeze

  RUNTIME_REFERENCE = {
    "property_version" => {
      "bounds" => [350.2, -13.4, 729.7, -135.2]
    },
    "property_type" => {
      "postScriptName" => "GenWanMin2JP-SB",
      "baseFontSize" => 16.216,
      "justification" => "Justification.CENTER",
      "bounds" => [155.434, -63.026, 320.0, -86.231]
    },
    "completion_date" => {
      "postScriptName" => "GenWanMin2JP-SB",
      "baseFontSize" => 12.4,
      "justification" => "Justification.CENTER",
      "bounds" => [149.754, -38.579, 320.0, -61.647]
    },
    "room_type" => {
      "postScriptName" => "KozMinPro-ExtraLight",
      "baseFontSize" => 12.4,
      "justification" => "Justification.RIGHT",
      "bounds" => [528.971, -432.176, 582.0, -450.747]
    },
    "room_size" => {
      "postScriptName" => "KozMinPro-ExtraLight",
      "baseFontSize" => 9.539,
      "justification" => "Justification.RIGHT",
      "bounds" => [582.088, -434.876, 647.0, -445.865]
    },
    "room_name" => {
      "postScriptName" => "GenWanMin2JP-M",
      "baseFontSize" => 25.755,
      "justification" => "Justification.LEFT",
      "bounds" => [200.08, -357.523, 510.0, -394.301]
    },
    "point1" => {
      "postScriptName" => "GenWanMin2JP-SB",
      "baseFontSize" => 9.539,
      "justification" => "Justification.CENTER",
      "bounds" => [219.486, -393.105, 344.0, -406.756]
    },
    "point2" => {
      "postScriptName" => "GenWanMin2JP-SB",
      "baseFontSize" => 9.539,
      "justification" => "Justification.CENTER",
      "bounds" => [330.0, -393.104, 493.0, -406.755]
    },
    "point3" => {
      "postScriptName" => "GenWanMin2JP-SB",
      "baseFontSize" => 9.539,
      "justification" => "Justification.CENTER",
      "bounds" => [407.848, -393.104, 493.0, -406.755]
    },
    "railway" => {
      "postScriptName" => "GenWanMin2JP-SB",
      "baseFontSize" => 8.108,
      "justification" => "Justification.LEFT",
      "bounds" => [41.815, -459.736, 140.0, -471.339]
    },
    "walking_time" => {
      "postScriptName" => "GenWanMin2JP-SB",
      "baseFontSize" => 23.847,
      "justification" => "Justification.LEFT",
      "bounds" => [104.38, -469.255, 140.0, -503.547]
    },
    "life_information_distance" => {
      "postScriptName" => "GenWanMin2JP-SB",
      "baseFontSize" => 6.677,
      "justification" => "Justification.RIGHT",
      "bounds" => [228.0, -459.539, 289.607, -499.0]
    },
    "detail" => {
      "postScriptName" => "KozGoPr6N-Medium",
      "baseFontSize" => 7.0,
      "justification" => "Justification.FULLJUSTIFYLASTLINELEFT",
      "bounds" => [672.914, -332.672, 819.617, -499.511]
    }
  }.freeze

  VIRTUAL_COMPOSITE_NAMES = %w[is_it_done point3 line].freeze
  LIFE_INFORMATION_NAMES = %w[
    life_information_name life_information_distance
  ].freeze
  LIFE_INFORMATION_EXTENDED_TOP_DELTA_PT = 10.0
  SOURCE_SPOT_COLOR_NAMES = %w[room_name point1 point2 point3].freeze
  RUNTIME_SHELL_CONTENTS = {
    "room_type" => "3LDK",
    "room_size" => "77.51",
    "point2" => "オートロック・宅配ボックス付き"
  }.freeze
  PROPERTY_VERSION_INK_BOUNDS = [350.725, -13.89, 729.199, -134.628].freeze
  SOURCE_FONT_SIZE_REFERENCE = {
    "property_type" => 16.216,
    "completion_date" => 12.4,
    "price" => 24.801,
    "room_size" => 9.539,
    "room_type" => 12.4,
    "room_name" => 25.755,
    "point1" => 9.539,
    "point2" => 9.539,
    "walking_time" => 23.847,
    "station_name" => 17.17,
    "railway" => 8.108,
    "life_information_name" => 6.677,
    "life_information_distance" => 6.677,
    "detail" => 7.0
  }.freeze
  SOURCE_FONT_SIZE_RUN_REFERENCE = {}.freeze
  SOURCE_HORIZONTAL_SCALE_REFERENCE = {
    "room_size" => 130.0,
    "room_type" => 130.0
  }.freeze
  SOURCE_VERTICAL_SCALE_REFERENCE = {
    "room_size" => 130.0,
    "room_type" => 130.0
  }.freeze

  module_function

  def load_entries(path)
    document = JSON.parse(File.read(path))
    document.fetch("textBounds").to_h { |entry| [entry.fetch("name"), entry] }
  end

  def errors(path, source_path: path, tolerance: 0.75)
    entries = load_entries(path)
    source_entries = load_entries(source_path)
    issues = []
    missing_names = REQUIRED_NAMES - entries.keys
    extra_names = entries.keys - REQUIRED_NAMES
    issues << "不足キー: #{missing_names.join(', ')}" unless missing_names.empty?
    issues << "余分なキー: #{extra_names.join(', ')}" unless extra_names.empty?

    RUNTIME_REFERENCE.each do |name, expected|
      actual = entries[name]
      next unless actual

      %w[postScriptName justification].each do |key|
        next unless expected.key?(key)
        next if actual[key] == expected[key]

        issues << "#{name}.#{key}: expected=#{expected[key]} actual=#{actual[key]}"
      end

      if expected["minimumFontSize"]
        if actual["baseFontSize"].to_f < expected["minimumFontSize"]
          issues << "#{name}.baseFontSize: minimum=#{expected['minimumFontSize']} actual=#{actual['baseFontSize']}"
        end
      elsif expected.key?("baseFontSize") && !near?(actual["baseFontSize"], expected["baseFontSize"], tolerance)
        issues << "#{name}.baseFontSize: expected=#{expected['baseFontSize']} actual=#{actual['baseFontSize']}"
      end

      actual_bounds = actual.fetch("bounds").values_at("left", "top", "right", "bottom")
      expected["bounds"].zip(actual_bounds).each_with_index do |(expected_value, actual_value), index|
        next if near?(actual_value, expected_value, tolerance)

        labels = %w[left top right bottom]
        issues << "#{name}.bounds.#{labels[index]}: expected=#{expected_value} actual=#{actual_value}"
      end
    end

    SOURCE_REFERENCE.each do |name, expected|
      actual = source_entries[name]
      next unless actual

      %w[postScriptName justification].each do |key|
        next if actual[key] == expected[key]

        issues << "source.#{name}.#{key}: expected=#{expected[key]} actual=#{actual[key]}"
      end

      if expected["minimumFontSize"]
        if actual["baseFontSize"].to_f < expected["minimumFontSize"]
          issues << "source.#{name}.baseFontSize: minimum=#{expected['minimumFontSize']} actual=#{actual['baseFontSize']}"
        end
      elsif !near?(actual["baseFontSize"], expected["baseFontSize"], tolerance)
        issues << "source.#{name}.baseFontSize: expected=#{expected['baseFontSize']} actual=#{actual['baseFontSize']}"
      end

      source_bounds = actual.fetch("sourceTextFrame").fetch("geometricBounds")
      actual_bounds = source_bounds.values_at("left", "top", "right", "bottom")
      expected["sourceBounds"].zip(actual_bounds).each_with_index do |(expected_value, actual_value), index|
        next if near?(actual_value, expected_value, tolerance)

        labels = %w[left top right bottom]
        issues << "source.#{name}.bounds.#{labels[index]}: expected=#{expected_value} actual=#{actual_value}"
      end
    end

    RUNTIME_SHELL_CONTENTS.each do |name, expected_contents|
      actual = source_entries[name]
      next unless actual

      actual_contents = actual.dig("sourceTextFrame", "contents")
      next if actual_contents == expected_contents

      issues << "source.#{name}.contents: expected=#{expected_contents} actual=#{actual_contents}"
    end

    SOURCE_SPOT_COLOR_NAMES.each do |name|
      actual = entries[name]
      next unless actual
      next if actual.dig("fillColor", "model") == "spot"

      issues << "#{name}.fillColor.model: expected=spot actual=#{actual.dig('fillColor', 'model')}"
    end

    property_version = entries["property_version"]
    unless property_version&.dig("staticOutline", "text") == "Renovation"
      issues << "property_versionが元AIの固定アウトラインとして宣言されていません"
    end

    issues
  end

  def runtime_errors(path)
    document = JSON.parse(File.read(path))
    items = document.fetch("items")
    issues = []

    require_runtime_text(issues, items, "property_type", line_count: 1, minimum_font_size: 16.216)
    require_runtime_text(issues, items, "completion_date", line_count: 1, minimum_font_size: 12.4)
    require_runtime_text(issues, items, "room_type", line_count: 1, minimum_font_size: 12.4)
    require_runtime_text(issues, items, "room_name", line_count: 1, minimum_font_size: 25.755)
    require_runtime_text(issues, items, "walking_time", line_count: 1, minimum_font_size: 23.847)
    require_runtime_text(issues, items, "station_name", line_count: 1, minimum_font_size: 17.17)
    require_runtime_text(issues, items, "point1", line_count: 1, minimum_font_size: 7.2)
    require_runtime_text(issues, items, "point2", line_count: 1, minimum_font_size: 7.2)
    require_runtime_lines_at_most(issues, items, "life_information_name", maximum: 6)
    require_runtime_lines_at_most(issues, items, "life_information_distance", maximum: 6)
    require_runtime_font_at_least(issues, items, "life_information_name", minimum: 6.677)
    require_runtime_font_at_least(issues, items, "life_information_distance", minimum: 6.677)
    require_runtime_horizontal_scale(issues, items, "room_name", minimum: 85.0)
    require_runtime_horizontal_scale(issues, items, "station_name", minimum: 85.0)
    require_runtime_horizontal_scale(issues, items, "detail", minimum: 95.0)
    require_runtime_horizontal_scale(issues, items, "point2", minimum: 80.0)
    require_walking_time_suffix_alignment(issues, items)
    SOURCE_FONT_SIZE_REFERENCE.each do |name, expected|
      require_runtime_font_matches(issues, items, name, expected: expected)
    end

    require_source_top_anchor(issues, items)

    property_version = items.fetch("property_version")
    unless property_version.fetch("finalText", "").empty? && property_version["fits"] == true
      issues << "property_versionが固定アウトラインと二重表示になっています"
    end

    VIRTUAL_COMPOSITE_NAMES.each do |name|
      item = items.fetch(name)
      next if item.fetch("finalText", "").empty? &&
        item["fits"] == true &&
        item["virtualCompositePart"] == true

      issues << "#{name}が複合TextFrameの仮想入力として処理されていません"
    end

    detail = items.fetch("detail")
    unless detail.fetch("finalText", "").start_with?("【物件概要】")
      issues << "detailから【物件概要】見出しが欠落しています"
    end

    issues
  end

  def runtime_life_information_errors(result_path, expected_path)
    items = JSON.parse(File.read(result_path)).fetch("items")
    expected_display = JSON.parse(File.read(expected_path)).fetch("displayTextMap")
    %w[life_information_name life_information_distance].filter_map do |name|
      expected_lines = normalized_life_information_lines(
        name,
        expected_display.fetch(name, "")
      )
      actual_lines = normalized_life_information_lines(
        name,
        items.fetch(name).fetch("finalText", "")
      )
      next if actual_lines == expected_lines

      missing_lines = expected_lines - actual_lines
      extra_lines = actual_lines - expected_lines
      "#{name}.finalText: expectedLines=#{expected_lines.length} " \
        "actualLines=#{actual_lines.length} missing=#{missing_lines.inspect} " \
        "extra=#{extra_lines.inspect}"
    end
  rescue JSON::ParserError, KeyError => error
    ["Life Informationの文字列検査データが不正です: #{error.message}"]
  end

  def property_version_ink_errors(path, tolerance: 0.5)
    return ["property_versionの実インク輪郭検査結果がありません: #{path}"] unless File.file?(path)

    document = JSON.parse(File.read(path))
    issues = []
    unless document["renderingMode"] == "STATIC_SOURCE_OUTLINE" && document["postScriptName"].nil?
      issues << "property_versionがフォント推測で置換されています"
    end

    actual_bounds = document.fetch("measuredGeometricBounds")
    PROPERTY_VERSION_INK_BOUNDS.zip(actual_bounds).each_with_index do |(expected, actual), index|
      next if near?(actual, expected, tolerance)

      label = %w[left top right bottom][index]
      issues << "property_version.inkBounds.#{label}: expected=#{expected} actual=#{actual}"
    end
    source_pixel_count = document.dig("sourcePixelBounds", "solidPixelCount")
    measured_pixel_count = document.dig("measuredPixelBounds", "solidPixelCount")
    if source_pixel_count.to_i <= 0 || measured_pixel_count.to_i <= 0
      issues << "property_versionの線幅検査に必要な塗りピクセル数がありません"
    else
      pixel_ratio = measured_pixel_count.to_f / source_pixel_count
      unless pixel_ratio.between?(0.85, 1.15)
        issues << "property_versionの線幅が元アウトラインと異なります: pixelRatio=#{pixel_ratio.round(3)}"
      end
    end
    issues
  rescue JSON::ParserError, KeyError => error
    ["property_versionの実インク輪郭検査結果が不正です: #{error.message}"]
  end

  def text_frame_metadata_errors(path, tolerance: 0.01)
    document = JSON.parse(File.read(path))
    frames = document.fetch("textFrames").to_h do |frame|
      [frame.fetch("name", ""), frame]
    end
    SOURCE_FONT_SIZE_REFERENCE.filter_map do |name, expected|
      frame = frames[name]
      next "metadata.#{name}: TextFrameがありません" unless frame

      actual = frame.dig("fontSizes", "max")
      next if near?(actual, expected, tolerance)

      "metadata.#{name}.fontSizes.max: expected=#{expected} actual=#{actual}"
    end
  rescue JSON::ParserError, KeyError => error
    ["TextFrameメタデータが不正です: #{error.message}"]
  end

  def base_template_hash_errors(manifest_path, base_template_path)
    manifest = JSON.parse(File.read(manifest_path))
    expected = manifest.dig("source", "baseTemplateSha256")
    actual = Digest::SHA256.file(base_template_path).hexdigest
    return [] if expected == actual

    ["base_templete.aiのSHA-256がmanifestと一致しません: expected=#{expected} actual=#{actual}"]
  rescue JSON::ParserError, Errno::ENOENT => error
    ["base_templete.aiのSHA-256検査に失敗しました: #{error.message}"]
  end

  def source_reference_errors(result_path, bounds_path, expected_display_path)
    return ["元ネタ同一情報の最終出力がありません: #{result_path}"] unless File.file?(result_path)
    return ["元ネタ同一情報の期待値がありません: #{expected_display_path}"] unless File.file?(expected_display_path)

    items = JSON.parse(File.read(result_path)).fetch("items")
    bounds = load_entries(bounds_path)
    expected_display = JSON.parse(File.read(expected_display_path)).fetch("displayTextMap")
    issues = []

    expected_display.each do |name, expected_text|
      item = items.fetch(name)
      actual_text = item.fetch("finalText", "")
      comparable_actual_text = normalize_reference_text(name, actual_text)
      if comparable_actual_text != expected_text
        issues << "#{name}.finalText: expected=#{expected_text.inspect} actual=#{actual_text.inspect}"
      end
      next if expected_text.empty?

      expected = bounds.fetch(name)
      require_reference_typography(issues, name, item, expected)
    end
    require_reference_area_bounds(issues, items, bounds, "detail")
    issues
  rescue JSON::ParserError, KeyError => error
    ["元ネタ同一情報の検査データが不正です: #{error.message}"]
  end

  def require_reference_area_bounds(issues, items, bounds, name, tolerance: 0.05)
    actual_bounds = items.fetch(name).fetch("visibleBounds")
    expected_bounds = bounds.fetch(name).fetch("sourceTextFrame").fetch("visibleBounds")
    %w[left top right bottom].each do |edge|
      next if near?(actual_bounds.fetch(edge), expected_bounds.fetch(edge), tolerance)

      issues << "#{name}.areaBounds.#{edge}: expected=#{expected_bounds.fetch(edge)} actual=#{actual_bounds.fetch(edge)}"
    end
  end

  def require_runtime_text(issues, items, name, line_count:, minimum_font_size:)
    item = items.fetch(name)
    if item.fetch("lineCount", 0) != line_count
      issues << "#{name}.lineCount: expected=#{line_count} actual=#{item['lineCount']}"
    end
    if item.fetch("fontSize", 0).to_f < minimum_font_size
      issues << "#{name}.fontSize: minimum=#{minimum_font_size} actual=#{item['fontSize']}"
    end
  end

  def require_runtime_lines_at_most(issues, items, name, maximum:)
    line_count = items.fetch(name).fetch("lineCount", 0)
    return if line_count <= maximum

    issues << "#{name}.lineCount: maximum=#{maximum} actual=#{line_count}"
  end

  def require_runtime_font_at_least(issues, items, name, minimum:)
    font_size = items.fetch(name).fetch("fontSize", 0).to_f
    return if font_size + 1e-6 >= minimum

    issues << "#{name}.fontSize: minimum=#{minimum} actual=#{font_size}"
  end

  def require_runtime_horizontal_scale(issues, items, name, minimum:)
    horizontal_scale = items.fetch(name).fetch("horizontalScale", 100).to_f
    return if horizontal_scale + 1e-6 >= minimum

    issues << "#{name}.horizontalScale: minimum=#{minimum} actual=#{horizontal_scale}"
  end

  def require_walking_time_suffix_alignment(issues, items)
    item = items.fetch("walking_time")
    return if item.fetch("unchangedSourceFramePreserved", false)

    suffix = item["linkedSuffix"]
    unless suffix
      issues << "walking_time.linkedSuffix: 『分』の追従結果がありません"
      return
    end

    text = item.fetch("finalText", "").gsub(/\s+/, "")
    expected_tracking = text.length > 1 ? 0 : 300
    actual_tracking = item.dig("appliedStyle", "requested", "tracking")
    unless actual_tracking.to_f == expected_tracking
      issues << "walking_time.tracking: expected=#{expected_tracking} actual=#{actual_tracking}"
    end

    number_right = item.dig("visibleBounds", "right")
    suffix_left = suffix.dig("visibleBounds", "left")
    suffix_right = suffix.dig("visibleBounds", "right")
    actual_overlap = number_right.to_f - suffix_left.to_f
    unless near?(actual_overlap, 3.648, 0.2)
      issues << "walking_time.linkedSuffix.overlapPt: expected=3.648 actual=#{actual_overlap.round(3)}"
    end
    if suffix_right.to_f > 140.2
      issues << "walking_time.linkedSuffix.right: maximum=140.2 actual=#{suffix_right}"
    end
    issues << "walking_time.linkedSuffix.fits=false" unless suffix["fits"] == true
  end

  def require_runtime_font_matches(issues, items, name, expected:, tolerance: 0.01)
    font_size = items.fetch(name).fetch("fontSize", 0).to_f
    return if near?(font_size, expected, tolerance)

    issues << "#{name}.fontSize: expected=#{expected} actual=#{font_size}"
  end

  def require_reference_typography(issues, name, item, expected, tolerance: 0.2)
    expected_font_size = SOURCE_FONT_SIZE_REFERENCE.fetch(
      name,
      expected.fetch("baseFontSize")
    ).to_f
    actual_font_size = item.fetch("fontSize", 0).to_f
    unless near?(actual_font_size, expected_font_size, 0.01)
      issues << "#{name}.fontSize: expected=#{expected_font_size} actual=#{actual_font_size}"
    end

    expected_font = expected.fetch("postScriptName")
    actual_font = item.dig("appliedStyle", "requested", "postScriptName")
    issues << "#{name}.postScriptName: expected=#{expected_font} actual=#{actual_font}" unless actual_font == expected_font

    expected_position = expected.dig("sourceTextFrame", "position")
    actual_position = item.fetch("position", {})
    axes = name == "life_information_distance" ? %w[y] : %w[x y]
    axes.each do |axis|
      next if near?(actual_position[axis], expected_position&.fetch(axis, nil), tolerance)

      issues << "#{name}.position.#{axis}: expected=#{expected_position&.fetch(axis, nil)} actual=#{actual_position[axis]}"
    end
    if name == "life_information_distance"
      expected_right = expected.dig("sourceTextFrame", "visibleBounds", "right")
      actual_right = item.dig("visibleBounds", "right")
      unless near?(actual_right, expected_right, tolerance)
        issues << "#{name}.visibleBounds.right: expected=#{expected_right} actual=#{actual_right}"
      end
    end

    expected_color = effective_color_signature(expected.fetch("fillColor"))
    actual_color = effective_color_signature(item.dig("appliedStyle", "requested", "fillColor"))
    issues << "#{name}.fillColor: expected=#{expected_color} actual=#{actual_color}" unless actual_color == expected_color

    expected_horizontal_scale = SOURCE_HORIZONTAL_SCALE_REFERENCE.fetch(name, 100.0)
    horizontal_scale = item.fetch("horizontalScale", 100).to_f
    unless near?(horizontal_scale, expected_horizontal_scale, 0.01)
      issues << "#{name}.horizontalScale: expected=#{expected_horizontal_scale} actual=#{horizontal_scale}"
    end
    expected_vertical_scale = SOURCE_VERTICAL_SCALE_REFERENCE.fetch(name, 100.0)
    vertical_scale = item.fetch("verticalScale", 100).to_f
    unless near?(vertical_scale, expected_vertical_scale, 0.01)
      issues << "#{name}.verticalScale: expected=#{expected_vertical_scale} actual=#{vertical_scale}"
    end

    expected_font_size_runs = SOURCE_FONT_SIZE_RUN_REFERENCE[name]
    return unless expected_font_size_runs

    actual_font_size_runs = item.dig("fontSizes", "unique").to_a.map(&:to_f).sort
    sizes_match = actual_font_size_runs.length == expected_font_size_runs.length &&
      expected_font_size_runs.zip(actual_font_size_runs).all? do |expected_size, actual_size|
        near?(actual_size, expected_size, 0.01)
      end
    return if sizes_match

    issues << "#{name}.fontSizes.unique: expected=#{expected_font_size_runs} actual=#{actual_font_size_runs}"
  end

  def normalize_reference_text(name, text)
    return text unless name == "life_information_distance"

    text.split("\n").map { |line| line.sub(/\A・+/, "") }.join("\n")
  end

  def normalized_life_information_lines(name, text)
    normalized = normalize_reference_text(name, text.to_s.tr("\r", "\n"))
    normalized.split("\n").map(&:strip).reject(&:empty?)
  end

  def effective_color_signature(color)
    return nil unless color

    model = color["model"]
    return effective_color_signature(color["baseColor"]) if model == "spot"
    return "cmyk:#{%w[cyan magenta yellow black].map { |key| color[key].to_f }.join(',')}" if model == "cmyk"
    return "rgb:#{%w[red green blue].map { |key| color[key].to_f }.join(',')}" if model == "rgb"
    return "gray:#{color['gray'].to_f}" if model == "gray"
    return "none" if model == "none"

    "#{color['typename']}:#{color['raw']}"
  end

  def require_source_top_anchor(issues, items, tolerance: 0.2)
    items.each do |name, item|
      next if name == "property_version" || item.fetch("finalText", "").empty?

      source_y = item.dig("appliedStyle", "sourceFrameMatched", "position", "y")
      actual_y = item.dig("position", "y")
      next if source_y.nil? || actual_y.nil?
      next if near?(actual_y, source_y, tolerance)
      if LIFE_INFORMATION_NAMES.include?(name) && item.fetch("lineCount", 0) > 4
        extended_y = source_y.to_f + LIFE_INFORMATION_EXTENDED_TOP_DELTA_PT
        next if near?(actual_y, extended_y, tolerance)
      end

      issues << "#{name}.position.y: source=#{source_y} actual=#{actual_y}"
    end
  end

  def near?(actual, expected, tolerance)
    !actual.nil? && (actual.to_f - expected.to_f).abs <= tolerance
  end

  def bounds_intersect?(first, second)
    left = [first[0], second[0]].max
    top = [first[1], second[1]].min
    right = [first[2], second[2]].min
    bottom = [first[3], second[3]].max
    right > left && top > bottom
  end
end
