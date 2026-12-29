# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../errors"
require_relative "../analysis"
require_relative "tools"

module RbBioLab
  module Analysis
    # The proteomics route, with the licensed programs kept off the default
    # path and the search database treated as part of the method.
    #
    # Two things decide whether an edited protein is seen at all, and neither
    # is the instrument: the protease, which v2.9.0 handles, and the search
    # database, which is this version's. Comet and Sage are the open route;
    # MSFragger is academic-use-only and DIA-NN has needed a paid licence since
    # 1.9.2, so both are named only where the user says they have them.
    module Proteomics
      # Where a false discovery rate is controlled, and what each level means.
      FDR_LEVELS = {
        psm: "spectrum matches. Controlling here alone leaves the peptide and protein lists " \
             "with a higher error rate than the number suggests.",
        peptide: "distinct peptides. This is the level a targeted question about one peptide " \
                 "is answered at.",
        protein: "protein groups. A protein inferred from one peptide is a different claim " \
                 "from one inferred from ten, and the group is where that shows."
      }.freeze

      # The acquisition modes, with what each settles.
      MODES = {
        dda: { label: "data-dependent acquisition",
               settles: "which proteins are present, with identification per spectrum",
               cannot: "quantify what it did not select: a peptide missed in one run and " \
                       "picked in another looks like a change in abundance" },
        dia: { label: "data-independent acquisition",
               settles: "quantification across runs, because every precursor window is " \
                        "measured every time",
               cannot: "be analysed without a library or a licensed analyser: the open route " \
                       "here is thinner than for DDA, and saying so is better than pretending " \
                       "otherwise" },
        prm: { label: "parallel reaction monitoring",
               settles: "how much of a named peptide there is, with a heavy standard",
               cannot: "find anything that was not named in advance" },
        tmt: { label: "isobaric labelling",
               settles: "relative abundance of many samples in one run",
               cannot: "avoid ratio compression, which pulls every difference towards one " \
                       "unless the method corrects for it" }
      }.freeze

      # Said wherever a search is planned.
      THE_DATABASE_IS_THE_METHOD =
        "The search database is part of the method, not a setting. A peptide absent from it " \
        "is not identified, so the edited region needs the variant database of this version " \
        "or the question is not being asked."

      module_function

      # The acquisition modes this version plans for.
      def modes = MODES.keys

      # One mode, with what it settles and what it does not.
      def mode(name)
        MODES.fetch(name.to_s.to_sym) do
          raise UnknownComponentError, "unknown mode #{name.inspect}; known: #{modes.join(", ")}"
        end
      end

      # :call-seq:
      #   Proteomics.plan(mode:, licensed: [], database: nil) -> Hash
      #
      # The search and quantification route for an acquisition mode.
      # +licensed+ names the programs the user says they have licensed, which
      # is the only way one of them enters a workflow.
      def plan(mode:, licensed: [], database: nil)
        chosen = self.mode(mode)
        allowed = Array(licensed).map { |name| Tools[name] }
        search = Tools.stage(:spectrum_search)
        { mode: mode.to_s.to_sym, label: chosen[:label], settles: chosen[:settles],
          cannot: chosen[:cannot], database: database,
          search: (search.select(&:open?) + allowed.select { |tool| search.include?(tool) })
                  .uniq.map(&:to_h),
          quantification: quantification_for(mode, allowed).map(&:to_h),
          fdr: FDR_LEVELS, notes: notes_for(mode, allowed, database) }
      end

      # The programs that quantify for this mode.
      def quantification_for(mode, allowed)
        stage = mode.to_s == "dia" ? :dia_quantification : :differential_abundance
        open = Tools.stage(stage).select(&:open?)
        open + allowed.select { |tool| Tools.stage(stage).include?(tool) }
      end

      # What the user has to be told about this route.
      def notes_for(mode, allowed, database)
        notes = [THE_DATABASE_IS_THE_METHOD, Tools::NOTHING_IS_BUNDLED]
        if database.to_s.empty?
          notes << "No variant database was named, so the peptides spanning the edit have " \
                   "nothing to match against and will come back as nothing found."
        end
        if mode.to_s == "dia" && allowed.empty?
          notes << "DIA has no open analyser in this application's list: DIA-NN has required " \
                   "a paid licence since 1.9.2. A DIA plan without it is a plan the user has " \
                   "to complete with software of their own."
        end
        allowed.reject(&:open?).each do |tool|
          notes << "#{tool.label} is named here because you said you have licensed it " \
                   "(#{tool.licence}). It is not installed or distributed by this application."
        end
        notes << "Control the false discovery rate at every level the claim rests on, and " \
                 "report which level each number came from."
        notes
      end

      private_class_method :quantification_for, :notes_for
    end
  end
end
