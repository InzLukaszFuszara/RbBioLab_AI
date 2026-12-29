# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../errors"
require_relative "../analysis"
require_relative "tools"

module RbBioLab
  module Analysis
    # The epigenetics workflows, written out and run by somebody else.
    #
    # Each workflow names the question it answers, the programs it calls and
    # what it needs that the workflow cannot supply. The choices that change
    # the answer — the normalisation, the window, the resolution — are listed
    # as decisions rather than buried in a default, because a default in a
    # workflow becomes a decision nobody remembers making.
    module Epigenetics
      # The workflows this version writes.
      WORKFLOWS = {
        methylation: {
          label: "Methylation from bisulfite or enzymatic conversion",
          answers: "the methylation of each cytosine, and which regions differ between " \
                   "conditions",
          tools: %i[bismark bwa_meth methylkit dss metilene],
          decisions: ["whether the test is per base or per region: a per-base test needs " \
                      "coverage per base, which is usually what the experiment is short of",
                      "the conversion control, without which an unconverted read is a " \
                      "methylated read",
                      "how a CpG with low coverage is handled, because dropping it and " \
                      "keeping it give different regions"],
          needs: ["the converted-genome index, built once and recorded with its genome build",
                  "the conversion rate from the spike-in, reported with the result"]
        },
        long_read_methylation: {
          label: "Modifications from a long-read run",
          answers: "methylation per molecule, which is what makes phasing possible",
          tools: %i[modkit],
          decisions: ["the basecalling model and its version, which change the calls",
                      "whether 5mC and 5hmC are separated, which depends on that model"],
          needs: ["a BAM carrying MM and ML tags: a BAM without them has thrown the " \
                  "modification calls away and cannot be rescued without rebasecalling",
                  "modkit, under Oxford Nanopore's own licence, installed by the user"]
        },
        peaks: {
          label: "Peaks from ATAC-seq, CUT&RUN or CUT&Tag",
          answers: "where the signal is, and where it differs between conditions",
          tools: %i[macs3 diffbind csaw],
          decisions: ["the fragment model: ATAC and CUT&RUN are not ChIP and the defaults " \
                      "written for ChIP misfit both",
                      "the normalisation, which is what DiffBind's answer turns on",
                      "whether to count in called peaks or in windows: csaw avoids the peak " \
                      "caller's decisions and gives a harder result to read"],
          needs: ["a matched control or an IgG track, without which background is a guess",
                  "the fragment-size distribution, which says whether the library worked " \
                  "before any peak is called"]
        },
        states: {
          label: "Chromatin states from several marks",
          answers: "a segmentation of the genome into states learned from the tracks given",
          tools: %i[chromhmm],
          decisions: ["the number of states, which is chosen and not learned",
                      "what each state is called: the names are the user's reading of the " \
                      "emission matrix, and a state called 'enhancer' is an interpretation"],
          needs: ["several marks in the same cells: a segmentation from one mark is that " \
                  "mark under another name"]
        },
        single_cell_accessibility: {
          label: "Accessibility per cell",
          answers: "whether the population is one state or several, and which motifs move",
          tools: %i[chromvar tobias macs3],
          decisions: ["the clustering, which decides what a cell type is in this analysis",
                      "whether footprints are scored at all: a footprint is an inference " \
                      "about occupancy and needs the Tn5 bias correction to be one"],
          needs: ["enough cells per group, because a cluster of thirty cells is a hypothesis"]
        },
        contacts: {
          label: "Contacts, compartments and domains",
          answers: "whether the architecture around the edit changed",
          tools: %i[cooltools hicexplorer],
          decisions: ["the resolution, which decides what a domain is here",
                      "the balancing, since a raw matrix shows coverage as structure"],
          needs: ["depth: kilobase resolution is a sequencing budget before it is an analysis",
                  "the same resolution and window on both conditions, or the comparison is " \
                  "between two analyses rather than two samples"]
        }
      }.freeze

      # Said on every workflow.
      NOTHING_IS_RUN =
        "These files are a workflow, not a run. This application writes the steps, the " \
        "container pins and what is still missing, and runs none of it."

      # Said on every workflow, because it is the commonest quiet error.
      A_DEFAULT_IS_A_DECISION =
        "A default left in a workflow becomes a decision nobody remembers making. The choices " \
        "listed here change the answer, so they belong in the record with the result."

      module_function

      # The workflows this version writes.
      def all = WORKFLOWS.keys

      # :call-seq:
      #   Epigenetics.workflow(name) -> Hash
      #
      # One workflow, with its programs, its decisions and what it still needs.
      def workflow(name)
        found = WORKFLOWS.fetch(name.to_s.to_sym) do
          raise UnknownComponentError,
                "unknown workflow #{name.inspect}; known: #{all.join(", ")}"
        end
        tools = found[:tools].map { |tool| Tools[tool] }
        { name: name.to_s.to_sym, label: found[:label], answers: found[:answers],
          tools: tools.map(&:to_h), decisions: found[:decisions], needs: found[:needs],
          licensed: tools.reject(&:open?).map(&:name),
          notes: notes_for(tools) }
      end

      # What the user has to be told about this workflow.
      def notes_for(tools)
        notes = [NOTHING_IS_RUN, A_DEFAULT_IS_A_DECISION, Tools::NOTHING_IS_BUNDLED]
        licensed = tools.reject(&:open?)
        unless licensed.empty?
          notes << Tools::THE_PROBLEM_IS_HANDED_ON
          licensed.each { |tool| notes << "#{tool.label}: #{tool.licence}. #{tool.note}" }
        end
        notes
      end

      private_class_method :notes_for
    end
  end
end
