# frozen_string_literal: true

require "digest"
require "fileutils"
require "json"
require "open3"
require "optparse"
require "pathname"
require "time"

ROOT = Pathname(__dir__).join("..").expand_path
VERSION = "2026.08.16.2"
NUMBERS = [2, 4, 5, 6, 7, 8].freeze
EVIDENCE_ROOT = ROOT.join("work/gracevista-vm-pending-final-evidence-20260816")
PREFLIGHT = Pathname(
  "/Users/takekimukaida/.codex/skills/maintain-residential-ai-templates/scripts/preflight_ai.rb",
)
STATIC_AUDIT = ROOT.join("scripts/20260718_audit_normal_03_gate1.jsx")
EQUIPMENT_AUDIT = ROOT.join(
  "work/normal-01-v313-20260808/attempt-05/static-audits/audits/" \
  "20260718_audit_normal_03_equipment_contract.jsx",
)
RUNTIME_ROOT = Pathname(
  "/Users/takekimukaida/.codex/worktrees/gracevista-source-parity-runtime-20260816",
)
RUNTIME_COMMIT = "0deefed0cfe6cb0dd2308998012f1e18d146cfde"

def read_json(path)
  JSON.parse(path.read)
end

def write_json(path, value)
  path.dirname.mkpath
  path.write(JSON.pretty_generate(value) + "\n")
end

def sha256(path)
  Digest::SHA256.file(path).hexdigest
end

def run!(*command)
  stdout, stderr, status = Open3.capture3(*command)
  raise "command failed: #{command.join(" ")}\n#{stderr}" unless status.success?

  stdout
end

def source_directory(number)
  ROOT.join("templates", "gracevista-#{number}", VERSION)
end

def identity_directory(number)
  root = if number == 8
    ROOT.join("work/gracevista-8-vm-pending-manifest-final-20260816")
  else
    ROOT.join("work/gracevista-02-04-08-vm-intake-20260816")
  end
  root.join("gracevista-#{number}")
end

def pdf_inspection(path)
  pdfinfo = run!("pdfinfo", path.to_s)
  pdffonts = run!("pdffonts", path.to_s)
  values = pdfinfo.lines.filter_map do |line|
    next unless line.include?(":")

    key, value = line.split(":", 2)
    [key.strip, value.strip]
  end.to_h
  {
    "status" => "pass",
    "path" => path.to_s,
    "sha256" => sha256(path),
    "pages" => values["Pages"],
    "pageSize" => values["Page size"],
    "pdfVersion" => values["PDF version"],
    "pdfinfo" => pdfinfo,
    "pdffonts" => pdffonts,
  }
end

def prepare_number(number)
  source = source_directory(number)
  evidence = EVIDENCE_ROOT.join("gracevista-#{number}")
  evidence.mkpath
  ai = source.join("base_templete.ai")
  audit_ai = evidence.join("base_templete.audit-copy.ai")
  FileUtils.cp(ai, audit_ai)

  canonical = read_json(source.join("canonical_render_contract.json"))
  equipment = read_json(source.join("equipment_slot_contract.json"))
  manifest = read_json(source.join("manifest.json"))
  text_names = canonical.dig("physicalRenderTargets", "textFrames")
  photo_names = canonical.dig("photoSlots", "targets")

  write_json(
    evidence.join("gate1.config.json"),
    {
      "inputAi" => audit_ai.to_s,
      "outputJson" => evidence.join("static-audit.json").to_s,
      "textBoundsLayer" => "__text_bounds_debug__",
      "planBoundsLayer" => "__plan_bounds_debug__",
      "planSlotName" => "plan",
      "expectedTextKeys" => text_names,
      "forbiddenTextKeys" => number == 8 ? ["secondary_station_suffix"] : [],
      "vectorContracts" => [],
      "expectedPhotoTargets" => photo_names,
      "equipmentLayers" => equipment.fetch("layers"),
    },
  )

  groups = equipment.fetch("groups")
  write_json(
    evidence.join("equipment-audit.config.json"),
    {
      "inputAi" => audit_ai.to_s,
      "outputJson" => evidence.join("equipment-audit.json").to_s,
      "layers" => equipment.fetch("layers"),
      "groupNames" => groups.keys,
      "componentsByGroup" => groups.transform_values do |group|
        [group.fetch("labelComponentId"), *group.fetch("orderedItemComponentIds")]
      end,
      "slotsByGroup" => groups.transform_values do |group|
        [group.fetch("labelSlot"), *group.fetch("itemSlots")]
      end,
      "expectedOutputItemCount" => 0,
    },
  )

  fixed = canonical["fixedLiveTextProtection"]
  if fixed
    write_json(
      evidence.join("fixed-live-text-audit.config.json"),
      {
        "inputAi" => audit_ai.to_s,
        "outputJson" => evidence.join("fixed-live-text-audit.json").to_s,
        "contract" => fixed,
      },
    )
  end

  required = %w[
    canonical_render_contract.json
    text_layout_policy.config.json
    image_replace.config.json
    image_layer_contract.json
    equipment_slot_contract.json
    fixed_equipment_layer_contract.json
  ]
  command = ["ruby", PREFLIGHT.to_s, "--ai", ai.to_s]
  required.each { |filename| command.concat(["--require-file", source.join(filename).to_s]) }
  preflight = JSON.parse(run!(*command))
  write_json(evidence.join("preflight.json"), preflight)
  fonts = preflight.fetch("checks").find { |check| check.fetch("label") == "pdfFonts" }
  write_json(
    evidence.join("font-inventory.json"),
    {
      "status" => fonts.fetch("status"),
      "inputAi" => ai.to_s,
      "inputSha256" => sha256(ai),
      "fontCount" => fonts.fetch("fontCount"),
      "fontNames" => fonts.fetch("fontNames"),
      "issues" => fonts.fetch("issues"),
    },
  )
  write_json(evidence.join("embedded-pdf-inspection.json"), pdf_inspection(ai))

  clean_pdf = identity_directory(number).join("output/final_output.pdf")
  raise "runtime-like clean PDF missing: #{clean_pdf}" unless clean_pdf.file?

  copied_clean_pdf = evidence.join("runtime-like-clean.pdf")
  FileUtils.cp(clean_pdf, copied_clean_pdf)
  clean_report = pdf_inspection(copied_clean_pdf).merge(
    "identityReport" => identity_directory(number).join("report.json").to_s,
  )
  write_json(evidence.join("runtime-like-clean-pdf-inspection.json"), clean_report)

  files = source.children.select(&:file?).sort.to_h do |path|
    [path.basename.to_s, sha256(path)]
  end
  write_json(
    evidence.join("gate0-bundle-inventory.json"),
    {
      "schemaVersion" => 1,
      "status" => "pass",
      "classification" => "VM_PENDING",
      "templateId" => "gracevista-#{number}",
      "version" => VERSION,
      "generatedAt" => Time.now.iso8601,
      "sourceDirectory" => source.to_s,
      "sourceAiSha256" => sha256(ai),
      "auditCopyAiSha256" => sha256(audit_ai),
      "sourceCopyIdentity" => sha256(ai) == sha256(audit_ai),
      "runtimeRoot" => RUNTIME_ROOT.to_s,
      "runtimeCommit" => RUNTIME_COMMIT,
      "manifestSourceCommit" => manifest["sourceCommit"],
      "manifestSourceCommitPending" => manifest["sourceCommitPending"],
      "releaseReady" => manifest["releaseReady"],
      "files" => files,
    },
  )
end

def finalize_number(number)
  source = source_directory(number)
  evidence = EVIDENCE_ROOT.join("gracevista-#{number}")
  ai = source.join("base_templete.ai")
  {
    "static-audit.json" => STATIC_AUDIT,
    "equipment-audit.json" => EQUIPMENT_AUDIT,
  }.each do |filename, audit_script|
    path = evidence.join(filename)
    report = read_json(path)
    report["inputSha256"] = sha256(ai)
    report["auditCopySha256"] = sha256(evidence.join("base_templete.audit-copy.ai"))
    report["auditScript"] = audit_script.to_s
    report["auditScriptSha256"] = sha256(audit_script)
    report["generatedAt"] = Time.now.iso8601
    write_json(path, report)
  end
  fixed_path = evidence.join("fixed-live-text-audit.json")
  if fixed_path.file?
    report = read_json(fixed_path)
    report["inputSha256"] = sha256(ai)
    report["generatedAt"] = Time.now.iso8601
    write_json(fixed_path, report)
  end

  reports = %w[
    gate0-bundle-inventory.json
    preflight.json
    font-inventory.json
    embedded-pdf-inspection.json
    runtime-like-clean-pdf-inspection.json
    static-audit.json
    equipment-audit.json
  ]
  reports << "fixed-live-text-audit.json" if fixed_path.file?
  statuses = reports.to_h do |filename|
    report = read_json(evidence.join(filename))
    [filename, report["overallStatus"] || report["status"]]
  end
  write_json(
    evidence.join("gate0-gate1-summary.json"),
    {
      "schemaVersion" => 1,
      "status" => statuses.values.all? { |status| status == "pass" } ? "pass" : "fail",
      "classification" => "VM_PENDING",
      "templateId" => "gracevista-#{number}",
      "version" => VERSION,
      "sourceAiSha256" => sha256(ai),
      "reports" => statuses,
    },
  )
end

options = {phase: "prepare", numbers: NUMBERS}
OptionParser.new do |parser|
  parser.on("--phase PHASE") { |value| options[:phase] = value }
  parser.on("--templates LIST") do |value|
    options[:numbers] = value.split(",").map { |item| Integer(item, 10) }
  end
end.parse!

options.fetch(:numbers).each do |number|
  raise "unsupported template number: #{number}" unless NUMBERS.include?(number)
  options.fetch(:phase) == "prepare" ? prepare_number(number) : finalize_number(number)
end

puts JSON.pretty_generate(
  "status" => options.fetch(:phase),
  "evidenceRoot" => EVIDENCE_ROOT.to_s,
  "templates" => options.fetch(:numbers).map { |number| "gracevista-#{number}" },
)
