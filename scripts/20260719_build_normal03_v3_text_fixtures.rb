#!/usr/bin/env ruby
# frozen_string_literal: true

require "json"
require "pathname"

bundle_dir = Pathname.new(ARGV.fetch(0)).expand_path
source_fixture_path = Pathname.new(ARGV.fetch(1)).expand_path
output_dir = bundle_dir.join("evidence", "fixtures")
output_dir.mkpath

raise "missing source fixture reference: #{source_fixture_path}" unless source_fixture_path.file?

dev_adjusted_path = bundle_dir.join(
  "evidence",
  "baseline-2026.07.19.2",
  "dev-adjusted_text_bounds.json",
)
dev_adjusted = JSON.parse(dev_adjusted_path.read)
dev_display = dev_adjusted.fetch("items").to_h do |name, item|
  [name, item.fetch("finalText")]
end

# Reconstruct canonical values from the immutable DEV result while removing
# punctuation that the template contract owns.
dev_display["station_name"] = dev_display.fetch("station_name").sub(/\A「/, "").sub(/」\z/, "") + "駅"
dev_display["walking_time"] = dev_display.fetch("walking_time")[/\d+/].to_s + " 分"
dev_display["life_information_distance"] = dev_display.fetch("life_information_distance").lines.map do |line|
  line.sub(/\A・+/, "")
end.join
%w[point2 point3].each do |name|
  dev_display[name] = dev_display.fetch(name).sub(/\A●\s*/, "")
end

dev_expected = {
  "point2" => dev_adjusted.dig("items", "point2", "finalText"),
  "point3" => dev_adjusted.dig("items", "point3", "finalText"),
  "station_name" => dev_adjusted.dig("items", "station_name", "finalText"),
  "walking_time" => dev_adjusted.dig("items", "walking_time", "finalText"),
}

dev_canonical = {
  "displayTextMap" => dev_display,
  "displayRunsMap" => {},
  "layoutDirectives" => {},
  "provenance" => {
    "source" => "normal-03-v1 2026.07.19.2 DEV adjusted result",
    "jobId" => "019f7931-3fe6-7645-8271-4c382c4a5a2d",
    "reconstruction" => "final display text with template-owned punctuation removed",
  },
}

source_canonical = Marshal.load(Marshal.dump(dev_canonical))
source_canonical.fetch("displayTextMap")["detail"] = dev_adjusted.dig("items", "detail", "beforeText")
source_canonical.fetch("provenance")["source"] = "2026.07.19.2 source detail plus DEV representative fields"
source_canonical.fetch("provenance")["sourceFixtureReference"] = source_fixture_path.to_s
source_expectation = { "expectedFinalTextMap" => dev_expected }

short_canonical = Marshal.load(Marshal.dump(dev_canonical))
short_sections = source_canonical.dig("displayTextMap", "detail").split("●").reject(&:empty?).first(8)
short_canonical.fetch("displayTextMap")["detail"] = short_sections.map { |section| "●#{section}" }.join
short_canonical.fetch("provenance")["source"] = "short subset of the 2026.07.19.2 source detail"

long_canonical = Marshal.load(Marshal.dump(dev_canonical))
long_suffix = " ●長期修繕計画に基づく管理状況と共用部の維持保全状況は管理会社へ確認してください"
long_canonical.fetch("displayTextMap")["detail"] += long_suffix
long_canonical.fetch("provenance")["source"] = "DEV fixture plus generic long-detail suffix"

fixtures = {
  "short-detail-canonical.json" => short_canonical,
  "short-detail-expectation.json" => { "expectedFinalTextMap" => dev_expected },
  "source-265-canonical.json" => source_canonical,
  "source-265-expectation.json" => source_expectation,
  "dev-294-canonical.json" => dev_canonical,
  "dev-294-expectation.json" => { "expectedFinalTextMap" => dev_expected },
  "long-detail-canonical.json" => long_canonical,
  "long-detail-expectation.json" => { "expectedFinalTextMap" => dev_expected },
}

fixtures.each do |filename, payload|
  output_dir.join(filename).write(JSON.pretty_generate(payload) + "\n")
end

lengths = {
  "short" => short_canonical.dig("displayTextMap", "detail").length,
  "source" => source_canonical.dig("displayTextMap", "detail").length,
  "dev" => dev_canonical.dig("displayTextMap", "detail").length,
  "long" => long_canonical.dig("displayTextMap", "detail").length,
}
raise "unexpected fixture ordering: #{lengths}" unless lengths.values.each_cons(2).all? { |left, right| left < right }

puts JSON.generate("status" => "pass", "outputDir" => output_dir.to_s, "detailLengths" => lengths)
