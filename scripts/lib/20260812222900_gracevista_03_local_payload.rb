# frozen_string_literal: true

require "set"

# gracevista-03 のローカル評価入力を、実APIと同じテンプレート実キーへ整形する。
module Gracevista03LocalPayload
  DISPLAY_KEY_ALIASES = {
    "price" => %w[price prise sales_price sale_price property_price],
    "life_information_name" => %w[life_information_name school_names],
    "life_information_distance" => %w[
      life_information_distance
      school_distances
      life_information
    ],
  }.freeze

  module_function

  def adapt_display_map(display_map, text_bounds_payload)
    text_bound_names = extract_text_bound_names(text_bounds_payload)
    display_map.each_with_object({}) do |(name, value), result|
      result[resolve_template_display_key(name, text_bound_names)] = value
    end
  end

  def adapt_layout_directives(layout_directives, text_bounds_payload)
    text_bound_names = extract_text_bound_names(text_bounds_payload)
    adapted = deep_copy(layout_directives)
    directives = adapted["textBounds"]
    return adapted unless directives.is_a?(Hash)

    adapted["textBounds"] = directives.each_with_object({}) do |(name, directive), result|
      resolved_name = resolve_template_display_key(name, text_bound_names)
      result[resolved_name] = directive if text_bound_names.include?(resolved_name)
    end
    drop_redundant_life_information_expansion(adapted, text_bounds_payload)
  end

  def deep_copy(value)
    Marshal.load(Marshal.dump(value))
  end
  private_class_method :deep_copy

  def extract_text_bound_names(payload)
    Array(payload["textBounds"]).filter_map do |entry|
      entry["name"] if entry.is_a?(Hash) && entry["name"].is_a?(String)
    end.to_set
  end
  private_class_method :extract_text_bound_names

  def resolve_template_display_key(name, text_bound_names)
    aliases = DISPLAY_KEY_ALIASES.fetch(name, [name])
    aliases.find { |candidate| text_bound_names.include?(candidate) } || name
  end
  private_class_method :resolve_template_display_key

  def drop_redundant_life_information_expansion(directives, text_bounds_payload)
    row_count = directives.dig("conditions", "lifeInformationRowsCount")
    return directives unless row_count.is_a?(Integer)

    line_limits = Array(text_bounds_payload["textBounds"]).each_with_object({}) do |entry, result|
      next unless entry.is_a?(Hash) && entry["name"].is_a?(String)

      policy = entry["layoutPolicy"]
      next unless policy.is_a?(Hash)

      result[entry["name"]] = [policy["maxLines"], policy["maxInputLines"]]
    end
    directives["textBounds"] = directives.fetch("textBounds").select do |name, _directive|
      max_lines, max_input_lines = line_limits.fetch(name, [nil, nil])
      next true unless max_lines.is_a?(Integer) && max_lines.positive?

      effective_row_count = if max_input_lines.is_a?(Integer) && max_input_lines.positive?
        [row_count, max_input_lines].min
      else
        row_count
      end
      max_lines < effective_row_count
    end
    if directives.fetch("textBounds").empty? && directives["linkedObjects"].is_a?(Hash)
      directives["linkedObjects"] = directives.fetch("linkedObjects").reject do |name, _directive|
        name == "lifeInformationHeading"
      end
    end
    directives
  end
  private_class_method :drop_redundant_life_information_expansion
end
