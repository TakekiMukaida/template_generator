#!/usr/bin/env ruby
# frozen_string_literal: true

# 元アウトラインとライブ文字を同じ300dpi座標で白マスク化して評価する。

require "digest"
require "fileutils"
require "json"
require "open3"
require "optparse"
require "pathname"
require "time"

module Normal01PropertyTypeWhiteDifference
  MINIMUM_IOU_PERCENT = 50.0
  MINIMUM_WHITE_PIXEL_RATIO_PERCENT = 90.0
  MAXIMUM_WHITE_PIXEL_RATIO_PERCENT = 110.0
  MAXIMUM_WIDTH_DELTA_PX = 4
  MAXIMUM_HEIGHT_DELTA_PX = 2
  PAGE_CROP = "900x150+1700+610"
  MASK_CROP = "840x120+30+10"
  GRAYSCALE_THRESHOLD_PERCENT = 80

  module_function

  def evaluate(
    source_white_pixels:,
    candidate_white_pixels:,
    overlap_white_pixels:,
    union_white_pixels:,
    source_bounds:,
    candidate_bounds:
  )
    intersection_over_union_percent =
      Float(overlap_white_pixels) / Float(union_white_pixels) * 100
    white_pixel_ratio_percent =
      Float(candidate_white_pixels) / Float(source_white_pixels) * 100
    width_delta_px =
      Integer(candidate_bounds.fetch("width")) - Integer(source_bounds.fetch("width"))
    height_delta_px =
      Integer(candidate_bounds.fetch("height")) - Integer(source_bounds.fetch("height"))
    failures = []
    failures << "intersectionOverUnionPercent" if
      intersection_over_union_percent < MINIMUM_IOU_PERCENT
    unless white_pixel_ratio_percent.between?(
      MINIMUM_WHITE_PIXEL_RATIO_PERCENT,
      MAXIMUM_WHITE_PIXEL_RATIO_PERCENT,
    )
      failures << "whitePixelRatioPercent"
    end
    failures << "widthDeltaPx" if width_delta_px.abs > MAXIMUM_WIDTH_DELTA_PX
    failures << "heightDeltaPx" if height_delta_px.abs > MAXIMUM_HEIGHT_DELTA_PX

    {
      "status" => failures.empty? ? "pass" : "fail",
      "failures" => failures,
      "sourceWhitePixelCount" => Integer(source_white_pixels),
      "candidateWhitePixelCount" => Integer(candidate_white_pixels),
      "exactOverlapPixelCount" => Integer(overlap_white_pixels),
      "unionPixelCount" => Integer(union_white_pixels),
      "absoluteDifferencePixelCount" =>
        Integer(source_white_pixels) + Integer(candidate_white_pixels) -
          (2 * Integer(overlap_white_pixels)),
      "intersectionOverUnionPercent" => intersection_over_union_percent.round(4),
      "dicePercent" => (
        2 * Float(overlap_white_pixels) /
        (Float(source_white_pixels) + Float(candidate_white_pixels)) * 100
      ).round(4),
      "whitePixelRatioPercent" => white_pixel_ratio_percent.round(4),
      "widthDeltaPx" => width_delta_px,
      "heightDeltaPx" => height_delta_px,
      "thresholds" => {
        "minimumIntersectionOverUnionPercent" => MINIMUM_IOU_PERCENT,
        "minimumWhitePixelRatioPercent" => MINIMUM_WHITE_PIXEL_RATIO_PERCENT,
        "maximumWhitePixelRatioPercent" => MAXIMUM_WHITE_PIXEL_RATIO_PERCENT,
        "maximumAbsoluteWidthDeltaPx" => MAXIMUM_WIDTH_DELTA_PX,
        "maximumAbsoluteHeightDeltaPx" => MAXIMUM_HEIGHT_DELTA_PX,
      },
    }
  end

  def run!(
    source_ai:,
    candidate_pdf:,
    output_directory:,
    source_version:,
    candidate_version:
  )
    output = Pathname(output_directory).expand_path
    raise "output already exists: #{output}" if output.exist?

    FileUtils.mkdir_p(output)
    source_page = output.join("source-outline-page-300dpi.png")
    candidate_page = output.join("candidate-live-text-page-300dpi.png")
    source_crop = output.join("source-outline-property-type-300dpi.png")
    candidate_crop = output.join("candidate-live-text-property-type-300dpi.png")
    source_mask = output.join("source-outline-white-mask-300dpi.png")
    candidate_mask = output.join("candidate-live-text-white-mask-300dpi.png")
    overlap_mask = output.join("exact-overlap-white-300dpi.png")
    union_mask = output.join("union-white-300dpi.png")
    difference_mask = output.join("absolute-white-difference-300dpi.png")

    render_pdf_compatible_page(source_ai, source_page)
    render_pdf_compatible_page(candidate_pdf, candidate_page)
    crop_page(source_page, source_crop)
    crop_page(candidate_page, candidate_crop)
    create_white_mask(source_crop, source_mask)
    create_white_mask(candidate_crop, candidate_mask)
    compose_masks(source_mask, candidate_mask, "multiply", overlap_mask)
    compose_masks(source_mask, candidate_mask, "lighten", union_mask)
    compose_masks(source_mask, candidate_mask, "difference", difference_mask)

    source_bounds = trimmed_bounds(source_mask)
    candidate_bounds = trimmed_bounds(candidate_mask)
    metrics = evaluate(
      source_white_pixels: white_pixel_count(source_mask),
      candidate_white_pixels: white_pixel_count(candidate_mask),
      overlap_white_pixels: white_pixel_count(overlap_mask),
      union_white_pixels: white_pixel_count(union_mask),
      source_bounds:,
      candidate_bounds:,
    )
    contact_sheet = create_contact_sheet(
      output:,
      source_mask:,
      candidate_mask:,
      difference_mask:,
      overlap_mask:,
    )
    report = {
      "schemaVersion" => 1,
      "generatedAt" => Time.now.iso8601,
      "status" => metrics.fetch("status"),
      "gate" => "source_outline_white_difference",
      "templateId" => "normal-01",
      "source" => {
        "version" => source_version,
        "aiPath" => File.expand_path(source_ai),
        "aiSha256" => Digest::SHA256.file(source_ai).hexdigest,
        "trimmedBoundsPx" => source_bounds,
      },
      "candidate" => {
        "version" => candidate_version,
        "pdfPath" => File.expand_path(candidate_pdf),
        "pdfSha256" => Digest::SHA256.file(candidate_pdf).hexdigest,
        "trimmedBoundsPx" => candidate_bounds,
      },
      "render" => {
        "dpi" => 300,
        "pageCrop" => PAGE_CROP,
        "maskCrop" => MASK_CROP,
        "grayscaleThresholdPercent" => GRAYSCALE_THRESHOLD_PERCENT,
      },
      "metrics" => metrics,
      "evidence" => {
        "contactSheet" => contact_sheet.to_s,
        "contactSheetSha256" => Digest::SHA256.file(contact_sheet).hexdigest,
        "absoluteDifference" => difference_mask.to_s,
        "absoluteDifferenceSha256" =>
          Digest::SHA256.file(difference_mask).hexdigest,
      },
      "releaseEligibility" => false,
      "activationPerformed" => false,
    }
    output.join("source-outline-white-difference-report.json").write(
      "#{JSON.pretty_generate(report)}\n",
    )
    report
  end

  def render_pdf_compatible_page(input, output)
    output_prefix = output.to_s.delete_suffix(".png")
    capture!(
      "pdftoppm", "-png", "-r", "300", "-singlefile",
      input.to_s, output_prefix,
    )
  end

  def crop_page(input, output)
    capture!(
      "magick", input.to_s,
      "-crop", PAGE_CROP, "+repage",
      output.to_s,
    )
  end

  def create_white_mask(input, output)
    capture!(
      "magick", input.to_s,
      "-crop", MASK_CROP, "+repage",
      "-colorspace", "gray",
      "-threshold", "#{GRAYSCALE_THRESHOLD_PERCENT}%",
      "-negate",
      output.to_s,
    )
  end

  def compose_masks(source, candidate, compose, output)
    capture!(
      "magick", source.to_s, candidate.to_s,
      "-compose", compose, "-composite",
      output.to_s,
    )
  end

  def white_pixel_count(path)
    capture!(
      "magick", path.to_s,
      "-format", "%[fx:mean*w*h]",
      "info:",
    ).to_f.round
  end

  def trimmed_bounds(path)
    output = capture!(
      "magick", path.to_s,
      "-trim",
      "-format", "%w|%h|%X|%Y",
      "info:",
    ).strip
    width, height, left, top = output.split("|")
    {
      "left" => Integer(left),
      "top" => Integer(top),
      "width" => Integer(width),
      "height" => Integer(height),
    }
  end

  def create_contact_sheet(
    output:,
    source_mask:,
    candidate_mask:,
    difference_mask:,
    overlap_mask:
  )
    rows = [
      [source_mask, "SOURCE OUTLINE"],
      [candidate_mask, "CANDIDATE LIVE TEXT"],
      [difference_mask, "WHITE = ABSOLUTE DIFFERENCE"],
      [overlap_mask, "WHITE = EXACT PIXEL OVERLAP"],
    ].map.with_index do |(path, label), index|
      labeled = output.join(format("labeled-%02d.png", index + 1))
      capture!(
        "magick", path.to_s,
        "-background", "#222222",
        "-gravity", "north",
        "-splice", "0x36",
        "-fill", "white",
        "-font", "Helvetica",
        "-pointsize", "18",
        "-annotate", "+0+9", label,
        labeled.to_s,
      )
      labeled
    end
    contact_sheet = output.join("white-difference-contact-sheet-300dpi.png")
    capture!(
      "magick", *rows.map(&:to_s),
      "-append",
      contact_sheet.to_s,
    )
    contact_sheet
  end

  def capture!(*command)
    stdout, stderr, status = Open3.capture3(*command)
    return stdout if status.success?

    raise "command failed: #{command.join(" ")}: #{stderr}"
  end
end

if $PROGRAM_NAME == __FILE__
  options = {
    source_version: "2026.07.30.1",
    candidate_version: "2026.07.30.5",
  }
  OptionParser.new do |parser|
    parser.on("--source-ai PATH") { |value| options[:source_ai] = value }
    parser.on("--candidate-pdf PATH") { |value| options[:candidate_pdf] = value }
    parser.on("--output PATH") { |value| options[:output_directory] = value }
    parser.on("--source-version VERSION") { |value| options[:source_version] = value }
    parser.on("--candidate-version VERSION") { |value| options[:candidate_version] = value }
  end.parse!
  %i[source_ai candidate_pdf output_directory].each do |key|
    abort("missing required option: --#{key.to_s.tr("_", "-")}") unless options[key]
  end
  report = Normal01PropertyTypeWhiteDifference.run!(**options)
  puts JSON.pretty_generate(report.fetch("metrics"))
  exit(report.fetch("status") == "pass" ? 0 : 1)
end
