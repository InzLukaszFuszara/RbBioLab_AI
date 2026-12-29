# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "fileutils"
require "json"
require "time"
require_relative "../errors"
require_relative "../lab"
require_relative "../version"

module RbBioLab
  module Lab
    # Reproducible analysis pipelines, written out for Nextflow or Snakemake.
    #
    #   plan = RbBioLab::Lab::Pipeline.plan(
    #     :amplicon, engine: :nextflow,
    #     containers: { cutadapt: "quay.io/biocontainers/cutadapt@sha256:abc..." }
    #   )
    #   plan.executed?        # => false
    #   RbBioLab::Lab::Pipeline.write(plan, "run/")
    #
    # The files are the deliverable, not a run: RbBioLab AI writes the
    # workflow, the container pins and a README of what is still missing, and
    # says so. Images must be pinned by digest. A tag is a moving target, so a
    # pipeline that names +:latest+ is refused — it would make the record
    # unreproducible in exactly the way the record exists to prevent.
    module Pipeline
      # The workflow engines RbBioLab AI writes for.
      ENGINES = {
        nextflow: { label: "Nextflow", workflow: "main.nf", config: "nextflow.config",
                    reference: "Di Tommaso et al. 2017, Nat Biotechnol 35:316" },
        snakemake: { label: "Snakemake", workflow: "Snakefile", config: "config.yaml",
                     reference: "Mölder et al. 2021, F1000Research 10:33" }
      }.freeze

      # One step of a pipeline: a process with the tool it needs.
      Step = Struct.new(:name, :tool, :inputs, :outputs, :command, :note, keyword_init: true)

      # The pipelines the validation work needs.
      TEMPLATES = {
        amplicon: {
          label: "Amplicon NGS editing rates",
          steps: [
            { name: "trim", tool: "cutadapt", inputs: %w[reads], outputs: %w[trimmed],
              command: "cutadapt -q 25 -o ${trimmed} ${reads}" },
            { name: "align", tool: "minimap2", inputs: %w[trimmed amplicon],
              outputs: %w[bam], command: "minimap2 -ax sr ${amplicon} ${trimmed} > ${bam}" },
            { name: "quantify", tool: "rbbiolab", inputs: %w[bam amplicon],
              outputs: %w[report], command: "rbbiolab amplicon --reads ${bam} --amplicon ${amplicon}" }
          ]
        },
        off_target: {
          label: "Measured off-target sites",
          steps: [
            { name: "trim", tool: "cutadapt", inputs: %w[reads], outputs: %w[trimmed],
              command: "cutadapt -q 25 -o ${trimmed} ${reads}" },
            { name: "align", tool: "bwa", inputs: %w[trimmed genome], outputs: %w[bam],
              command: "bwa mem ${genome} ${trimmed} | samtools sort -o ${bam}" },
            { name: "call", tool: "rbbiolab", inputs: %w[bam guide], outputs: %w[sites],
              command: "rbbiolab measured --alignments ${bam} --guide ${guide}" }
          ]
        },
        sanger: {
          label: "Sanger decomposition",
          steps: [
            { name: "decompose", tool: "rbbiolab", inputs: %w[control sample guide],
              outputs: %w[report],
              command: "rbbiolab tide --control ${control} --sample ${sample} --guide ${guide}" }
          ]
        }
      }.freeze

      # What a written pipeline still needs before it will run.
      MISSING = [
        "the reference genome or amplicon, which is not copied into the pipeline",
        "a container runtime (Docker, Singularity or Apptainer) on the machine that runs it",
        "the raw reads, which stay in the local project store"
      ].freeze

      # A written-out pipeline.
      Plan = Struct.new(:name, :label, :engine, :steps, :containers, :tool_versions,
                        :missing, :created_at, keyword_init: true) do
        # Nothing here has been run. Said plainly, because the files look like a run.
        def executed? = false

        # The tools the steps call, in order of first use.
        def tools = steps.map(&:tool).uniq

        # The engine's own definition.
        def engine_spec = ENGINES.fetch(engine)
      end

      module_function

      # :call-seq:
      #   Pipeline.plan(name, engine:, containers: {}) -> plan
      #
      # Builds a pipeline from a template. +containers+ maps a tool to its
      # image, pinned by digest. Raises Error for an unknown template or
      # engine, and for an image that is not pinned.
      def plan(name, engine:, containers: {})
        template = TEMPLATES[name.to_sym] or raise Error, "unknown pipeline #{name.inspect}"
        engine = engine.to_sym
        raise Error, "unknown workflow engine #{engine.inspect}" unless ENGINES.key?(engine)

        steps = template[:steps].map { |step| Step.new(**step).freeze }
        pins = check_containers(containers, steps)
        Plan.new(
          name: name.to_sym, label: template[:label], engine: engine, steps: steps,
          containers: pins, tool_versions: { rbbiolab: RbBioLab::VERSION },
          missing: MISSING, created_at: Time.now.utc.iso8601
        ).freeze
      end

      # :call-seq:
      #   Pipeline.write(plan, directory) -> array
      #
      # Writes the workflow, its configuration and a README into +directory+,
      # and returns the paths written.
      def write(plan, directory)
        FileUtils.mkdir_p(directory)
        files = {
          plan.engine_spec[:workflow] => workflow_text(plan),
          plan.engine_spec[:config] => config_text(plan),
          "README.md" => readme_text(plan)
        }
        files.map do |name, text|
          path = File.join(directory, name)
          File.write(path, text)
          path
        end
      end

      # The containers, checked for a digest pin.
      def check_containers(containers, steps)
        pins = containers.transform_keys(&:to_s)
        pins.each do |tool, image|
          next if image.to_s.include?("@sha256:")

          raise Error, "the image for #{tool} is #{image.inspect}: pin it by digest " \
                       "(image@sha256:...), because a tag can move under the record"
        end
        steps.each_with_object(pins) { |step, acc| acc[step.tool] ||= nil }
      end

      # The workflow file's text, for the plan's engine.
      def workflow_text(plan)
        plan.engine == :nextflow ? nextflow_text(plan) : snakemake_text(plan)
      end

      # A Nextflow DSL2 workflow.
      def nextflow_text(plan)
        processes = plan.steps.map do |step|
          image = plan.containers[step.tool]
          <<~GROOVY
            process #{step.name.upcase} {
                #{image ? "container '#{image}'" : "// no container pinned for #{step.tool}"}
                input:
                #{step.inputs.map { |i| "path #{i}" }.join("\n    ")}
                output:
                #{step.outputs.map { |o| "path '#{o}'" }.join("\n    ")}
                script:
                """
                #{step.command}
                """
            }
          GROOVY
        end
        header("//", plan) + "\nnextflow.enable.dsl = 2\n\n#{processes.join("\n")}"
      end

      # A Snakemake workflow.
      def snakemake_text(plan)
        rules = plan.steps.map do |step|
          <<~PYTHON
            rule #{step.name}:
                input: #{step.inputs.map { |i| "config[\"#{i}\"]" }.join(", ")}
                output: #{step.outputs.map { |o| "\"#{o}\"" }.join(", ")}
                container: #{plan.containers[step.tool]&.then { |i| "\"#{i}\"" } || "None"}
                shell: "#{step.command.gsub("${", "{")}"
          PYTHON
        end
        header("#", plan) + "\n#{rules.join("\n")}"
      end

      # The configuration file's text.
      def config_text(plan)
        if plan.engine == :nextflow
          "#{header("//", plan)}\nprocess.container = null\ndocker.enabled = true\n" \
            "params {\n#{plan.steps.flat_map(&:inputs).uniq.map { |i| "    #{i} = null" }.join("\n")}\n}\n"
        else
          "#{header("#", plan)}\n#{plan.steps.flat_map(&:inputs).uniq.map { |i| "#{i}: null" }.join("\n")}\n"
        end
      end

      # The README that says what the files are and are not.
      def readme_text(plan)
        <<~MARKDOWN
          # #{plan.label} — #{plan.engine_spec[:label]} pipeline

          Written by RbBioLab AI #{RbBioLab::VERSION} on #{plan.created_at}.

          **Nothing has been executed.** These files describe the analysis; running
          it is a separate step on a machine with the engine and a container runtime.

          ## Steps

          #{plan.steps.map { |s| "#{s.name}. #{s.tool} — #{s.command}" }.join("\n")}

          ## Containers

          #{container_lines(plan).join("\n")}

          ## Still needed

          #{plan.missing.map { |item| "* #{item}" }.join("\n")}

          ## Engine

          #{plan.engine_spec[:reference]}
        MARKDOWN
      end

      # One line per tool: its pinned image, or that it has none.
      def container_lines(plan)
        plan.containers.map do |tool, image|
          next "* `#{tool}` → `#{image}`" if image

          "* `#{tool}` → not pinned; the run would use whatever is installed"
        end
      end

      # The comment header both files carry.
      def header(comment, plan)
        ["#{comment} #{plan.label}", "#{comment} Written by RbBioLab AI #{RbBioLab::VERSION}; " \
                                     "nothing has been executed.",
         "#{comment} SPDX-License-Identifier: GPL-3.0-or-later"].join("\n")
      end
    end
  end
end
