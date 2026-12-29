# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

# The performance harness. `rake bench` runs it.
#
# It measures the operations whose cost decides whether a working day is
# pleasant — a genome-wide off-target scan above all — and compares each one
# with a target. A target here is a floor for this class of machine, not a
# promise about every machine: the report prints what it ran on, so a number
# that looks wrong can be read against the hardware that produced it.
#
# Nothing is simulated. The scan runs over a generated FASTA of the size the
# report states, through the same code path the application uses.

require "benchmark"
require "fileutils"
require "json"
require "securerandom"
require "time"

require_relative "../../lib/rbbiolab"

module Bench
  # Where the report and its data go.
  OUTPUT = File.expand_path("../../artifacts/bench", __dir__)

  # The floors, for this class of machine. A measurement below one of these is
  # a regression worth looking at, not a failure of the build. Each is set
  # well under what the code actually does on the reference container, because
  # a floor that a busy machine trips over teaches people to ignore it.
  TARGETS = {
    scan_native_mb_per_s: 5.0,
    scan_ruby_mb_per_s: 0.1,
    guides_per_s: 500.0,
    fold_100nt_per_s: 0.25,
    secondary_structure_per_s: 5.0
  }.freeze

  # How much sequence the scan benchmark reads.
  SCAN_MB = 2

  # One measurement.
  Measurement = Struct.new(:name, :value, :unit, :target, :seconds, :note, keyword_init: true) do
    # True when the measurement is at or above its floor.
    def met? = target.nil? || value >= target
  end

  module_function

  # Runs every benchmark and writes the report. Returns the measurements.
  def run
    FileUtils.mkdir_p(OUTPUT)
    measurements = [scan_native, scan_ruby, guide_finding, folding, secondary_structure].compact
    write_report(measurements)
    measurements
  end

  # A generated reference of SCAN_MB megabases, written once per run.
  def reference_path
    @reference_path ||= begin
      path = File.join(OUTPUT, "reference.fa")
      bases = SCAN_MB * 1_000_000
      File.open(path, "w") do |file|
        file.puts(">bench_chr1 generated for the benchmark, not a real sequence")
        (bases / 60).times { file.puts(Array.new(60) { "ACGT"[rand(4)] }.join) }
      end
      path
    end
  end

  # The spacer every scan benchmark looks for.
  def spacer = "GTTGGCCAATCTACTCCCAGGAGCAGGGAGGGCAGGAGCCAGGGCTGGGCATAAAAGTCA"[0, 20]

  # The guide the scan benchmarks use.
  def guide
    @guide ||= RbBioLab::Design::Guide.new(spacer: spacer, pam: "AGG", strand: :plus,
                                           start: 0, stop: 20, nuclease: "SpCas9")
  end

  # A genome-wide scan through the native kernel.
  def scan_native = scan_measurement(native: true, name: :scan_native_mb_per_s)

  # The same scan through the pure-Ruby fallback, which is what runs where the
  # native library did not build.
  def scan_ruby = scan_measurement(native: false, name: :scan_ruby_mb_per_s)

  # One scan, measured in megabases a second.
  def scan_measurement(native:, name:)
    path = reference_path
    seconds = Benchmark.realtime do
      RbBioLab::Design::OffTarget.scan_file(guide, path, max_mismatches: 3, native: native)
    end
    Measurement.new(name: name, value: (SCAN_MB / seconds).round(3), unit: "Mb/s",
                    target: TARGETS[name], seconds: seconds.round(2),
                    note: "#{SCAN_MB} Mb, up to 3 mismatches, " \
                          "#{native ? "native kernel" : "Ruby fallback"}").freeze
  end

  # Finding every candidate in a locus.
  def guide_finding
    sequence = RbBioLab::IO::Fasta.read(File.expand_path("../../examples/HBB_exon1.fa",
                                                         __dir__)).first
    count = 0
    seconds = Benchmark.realtime do
      20.times { count = RbBioLab.design_guides(sequence).length }
    end
    Measurement.new(name: :guides_per_s, value: ((count * 20) / seconds).round(1),
                    unit: "guides/s", target: TARGETS[:guides_per_s], seconds: seconds.round(2),
                    note: "#{count} candidates, scored and ranked, 20 passes").freeze
  end

  # Folding a 100-base RNA, the slowest routine in the project: the Zuker
  # recursion is cubic in the length before the internal-loop search, so the
  # floor here is low on purpose. The sequence is drawn from a fixed seed, so
  # that two runs fold the same thing and a difference means the code changed.
  def folding
    random = Random.new(20_261_229)
    rna = Array.new(100) { "ACGU"[random.rand(4)] }.join
    seconds = Benchmark.realtime { RbBioLab::Model::Folding.mfe(rna) }
    Measurement.new(name: :fold_100nt_per_s, value: (1 / seconds).round(3), unit: "folds/s",
                    target: TARGETS[:fold_100nt_per_s], seconds: seconds.round(2),
                    note: "one 100-base sequence from a fixed seed, Zuker recursion " \
                          "with traceback").freeze
  end

  # Assigning secondary structure to a deposited structure.
  def secondary_structure
    path = File.expand_path("../../examples/1A8O.pdb", __dir__)
    structure = RbBioLab::Model::Structure.read(path)
    seconds = Benchmark.realtime { 5.times { RbBioLab::Model::SecondaryStructure.assign(structure) } }
    Measurement.new(name: :secondary_structure_per_s, value: (5 / seconds).round(2),
                    unit: "structures/s", target: TARGETS[:secondary_structure_per_s],
                    seconds: seconds.round(2),
                    note: "1A8O, #{structure.residues.length} residues, 5 passes").freeze
  end

  # The report, as Markdown beside its JSON.
  def write_report(measurements)
    payload = machine.merge(measurements: measurements.map(&:to_h))
    File.write(File.join(OUTPUT, "report.md"), report_text(measurements))
    File.write(File.join(OUTPUT, "bench.json"), "#{JSON.pretty_generate(payload)}\n")
  end

  # What the benchmark ran on, which a number means nothing without.
  def machine
    { at: Time.now.utc.iso8601, release: RbBioLab::VERSION, ruby: RUBY_DESCRIPTION,
      native: RbBioLab::Native.capabilities, processors: processor_count }
  end

  # How many processors the machine reports, where it will say.
  def processor_count
    return Etc.nprocessors if defined?(Etc) && Etc.respond_to?(:nprocessors)

    require "etc"
    Etc.nprocessors
  rescue StandardError
    nil
  end

  # The report a person reads.
  def report_text(measurements)
    lines = ["# Performance — RbBioLab AI #{RbBioLab::VERSION}", "",
             "Measured #{Time.now.utc.iso8601} on #{RUBY_DESCRIPTION}, " \
             "#{processor_count || "an unknown number of"} processor(s).", "",
             "A target is a floor for this class of machine, not a promise about every " \
             "machine. Nothing here is simulated: each row ran the application's own " \
             "code path.", "",
             "| Measurement | Result | Target | Met | What ran |", "|---|---|---|---|---|"]
    measurements.each do |item|
      lines << format("| %s | %s %s | %s | %s | %s |", item.name, item.value, item.unit,
                      item.target || "—", item.met? ? "yes" : "**no**", item.note)
    end
    "#{lines.join("\n")}\n"
  end
end

if $PROGRAM_NAME == __FILE__
  results = Bench.run
  results.each do |item|
    puts format("%-28s %10s %-14s target %-8s %s", item.name, item.value, item.unit,
                item.target || "—", item.met? ? "met" : "BELOW TARGET")
  end
  puts "report: #{File.join(Bench::OUTPUT, "report.md")}"
  exit(results.all?(&:met?) ? 0 : 1)
end
