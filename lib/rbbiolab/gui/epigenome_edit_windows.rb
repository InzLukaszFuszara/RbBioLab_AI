# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "form"
require_relative "result"

module RbBioLab
  module Gui
    # The windows of epigenome editing as a modality of its own, added in
    # v2.3.0: the effector catalogue, a gene's start sites, and the two design
    # windows that place a repressor or an activator. The windows that write a
    # mark are MarkWindows, added in v2.4.0.
    #
    # These sit beside the nuclease windows rather than inside them, because
    # the design is a different shape. A nuclease window asks where to cut and
    # judges a candidate on its sequence; these ask **where to land**, and a
    # guide outside the effector's window does nothing however well it scores.
    #
    # What these windows hold to:
    #
    # * **The safety gate runs in front of the plan**, exactly as it does for a
    #   nuclease. A germline context is refused here too, and the refusal is
    #   shown in the window rather than in a dialog that can be dismissed. That
    #   no double-strand break is made is not a mitigating circumstance for
    #   heritable editing: imprinting and epigenetic inheritance are among the
    #   reasons the refusal exists.
    # * **No fold-change is promised.** Nothing in these windows predicts how
    #   far expression moves, because that belongs to a locus in a cell type at
    #   a delivery dose.
    # * **No double-strand break is not no risk.** Every answer says so, and
    #   says what the risks here actually are.
    # * **A gene with several start sites is not resolved silently.** The
    #   window says how many it found and asks which to use, because the window
    #   is measured from whichever site the user's own cells use.
    # * **An activator is only offered for an enhancer if it was shown to work
    #   from one.** p300 was; VP64, VPR, SAM and SunTag were characterised at
    #   promoters, and offering them at a distance would be this application
    #   inventing a result.
    module EpigenomeEditWindows
      # What each command asks for, and whether it can run without it.
      ASKS = {
        # No fields at all: the catalogue is nine rows, and a mode filter
        # would have to be an optional dropdown, which has its first entry
        # selected and so would quietly show repressors alone to anyone who
        # left it untouched. The command line keeps its --mode filter.
        effectors: { keys: [], required: [] },
        start_sites: { keys: %i[gene annotation cage track_cell_type cell_type],
                       required: %i[gene] },
        repress: { keys: %i[fasta genbank gene effector annotation cage start_site orientation
                            chromosome sequence_start cell_type panel enhancer
                            outside_window top],
                   required: %i[gene cell_type] },
        activate: { keys: %i[fasta genbank gene effector annotation cage start_site orientation
                             chromosome sequence_start cell_type panel enhancer
                             outside_window top],
                    required: %i[gene cell_type] }
      }.freeze

      # The effector each design window uses when the field is left empty.
      DEFAULTS = { repress: :"ZIM3-KRAB", activate: :VPR }.freeze

      module_function

      # Whether this module runs a command.
      def runs?(id) = ASKS.key?(id.to_sym)

      # What the window says is running while a command runs.
      def label(id)
        { effectors: "Effectors", start_sites: "Start sites",
          repress: "Repress a gene", activate: "Activate a gene" }
          .fetch(id.to_sym, id.to_s.capitalize)
      end

      # Placing guides scans the open sequence on both strands, which is work
      # the window shows progress for. Nothing here goes to the network.
      def long?(id, _document) = %i[repress activate].include?(id.to_sym)

      # The form a command's window shows, prefilled from what is open.
      def form(id, document)
        asks = ASKS.fetch(id.to_sym)
        form = Form.new(id.to_sym, asks[:keys], required: asks[:required])
        asks[:keys].each do |key|
          value = document[key]
          form.set(key, value) unless value.nil?
        end
        form
      end

      # Carries out a command with what the form holds. A refusal is an answer
      # the window shows, not an error it hides.
      def run(id, document, values, _token = nil)
        send("run_#{id}", document, values)
      rescue SafetyRefusal => e
        Result.refusal("Refused: #{label(id)}", e.reasons)
      end

      # +effectors+: the catalogue, with what each domain was shown to do and
      # in what system.
      def run_effectors(_document, values)
        found = if values[:mode].to_s.empty?
                  Epigenome::Effectors::REGISTRY.each_value.to_a
                else
                  Epigenome::Effectors.for_mode(values[:mode])
                end
        rows = found.map do |effector|
          [effector.name.to_s, effector.mode.to_s,
           "#{effector.window.first} to #{effector.window.last}",
           "#{effector.optimum.first} to #{effector.optimum.last}",
           effector.cargo.to_s, effector.distal? ? "yes" : "no"]
        end
        Result.table("#{rows.length} effector(s)",
                     %w[NAME MODE WINDOW BEST CARGO DISTAL], rows,
                     notes: found.map { |effector| effector.claim.to_s } +
                            [Epigenome::Effectors::NO_FOLD_CHANGE,
                             Epigenome::Effectors::NO_BREAK_IS_NOT_NO_RISK])
      end

      # +tss+: a gene's start sites, and whether choosing between them is a
      # guess the user has to make rather than one the window can make.
      def run_start_sites(_document, values)
        gene = Epigenome::Promoter.gene(start_sites(values), gene_name(values))
        rows = gene.sites.map do |site|
          [site.locus, site.strand.to_s, site.name.to_s,
           site.support ? site.support.to_s : "—", site.evidence.to_s]
        end
        Result.table("#{gene.name} — #{rows.length} start site(s)",
                     %w[LOCUS STRAND NAME CAGE EVIDENCE], rows,
                     notes: gene.claims.map(&:to_s) + gene.warnings)
      end

      # +repress+: guides for a repressor, placed against the start site.
      def run_repress(document, values) = run_plan(document, values, :repress)

      # +activate+: guides for an activator, placed against the start site.
      def run_activate(document, values) = run_plan(document, values, :activate)

      # Both design windows are the same work with a different default
      # effector. The placement, the gate in front of it and the warnings do
      # not differ by mode, and writing them twice would let them drift apart.
      def run_plan(document, values, id)
        plan = plan_for(document, values, id)
        rows = plan.guides.map do |placement|
          [placement.guide.spacer.to_s, placement.guide.strand.to_s,
           placement.distance.to_s, format("%.3f", placement.on_target),
           format("%.3f", placement.score), window_word(placement)]
        end
        Result.table("#{plan.effector.name} at #{plan.target} — #{rows.length} guide(s), " \
                     "read for #{plan.cell_type}",
                     %w[SPACER STRAND DIST ON-TGT SCORE WINDOW], rows,
                     notes: plan.claims.map(&:to_s) + plan.advice + plan.warnings)
      end

      # The plan itself, from a promoter or from an element.
      def plan_for(document, values, id)
        sequence = sequence_of(document, values)
        common = { effector: effector_of(values, id), cell_type: values[:cell_type],
                   gene: gene_name(values), offset: (values[:sequence_start] || 1) - 1,
                   top: values[:top] }
        if values[:enhancer].to_s.empty?
          Design::EpigenomeEdit.plan(sequence, site: chosen_site(values),
                                               panel: values[:panel],
                                               window_only: !values[:outside_window], **common)
        else
          Design::EpigenomeEdit.element_plan(sequence, element: element_of(values[:enhancer]),
                                                       **common)
        end
      end

      # The effector the window designs for: what the field holds, or this
      # window's own default, which the help text names.
      def effector_of(values, id)
        values[:effector].to_s.empty? ? DEFAULTS.fetch(id) : values[:effector]
      end

      # The sequence to place guides in: the open document's, or the file the
      # form names.
      def sequence_of(document, values)
        sequence = document.sequence || (values[:fasta] && IO::Fasta.read(values[:fasta]).first)
        raise Error, "open a sequence, or give a FASTA file" if sequence.nil?

        sequence
      end

      # The start site to design against. A gene with several far apart is not
      # resolved here: the window says so and asks for one, because the window
      # is measured from whichever site the user's own cells use, and this
      # application cannot know which that is.
      def chosen_site(values)
        return named_site(values) if values[:start_site]

        gene = Epigenome::Promoter.gene(start_sites(values), gene_name(values))
        if gene.ambiguous?
          raise ValidationError,
                "#{gene.name} has #{gene.sites.length} start sites far enough apart to need " \
                "different guides (#{gene.sites.map(&:locus).join(", ")}). " \
                "#{Epigenome::Promoter::AMBIGUITY_WARNING} Give one in the start site field."
        end
        gene.dominant
      end

      # The start site the user typed as a position.
      def named_site(values)
        Epigenome::Promoter::Site.new(
          gene: gene_name(values), chromosome: values[:chromosome] || "seq",
          position: values[:start_site] - 1,
          strand: strand_of(values[:orientation]),
          source: "typed into the window", evidence: :inferred
        )
      end

      # The strand a user named. The declared choices are "forward" and
      # "reverse", and "plus" and "minus" are what the coordinates are written
      # in, so both spellings are read here rather than one of them being
      # silently taken for the other.
      def strand_of(value)
        %w[reverse minus -].include?(value.to_s.downcase) ? :minus : :plus
      end

      # The start sites the form's files hold, annotation and CAGE together.
      def start_sites(values)
        sites = []
        if values[:annotation]
          sites.concat(Epigenome::Promoter.read_annotation(values[:annotation],
                                                           cell_type: values[:track_cell_type]))
        end
        if values[:cage]
          sites.concat(Epigenome::Promoter.read_cage(
                         values[:cage], cell_type: values[:track_cell_type] || values[:cell_type]
                       ))
        end
        raise Error, "give a start-site file, a CAGE file, or a start site" if sites.empty?

        sites
      end

      # The gene the window is about.
      def gene_name(values)
        name = values[:gene]
        raise Error, "give the gene" if name.to_s.empty?

        name
      end

      # An element typed as chr:start-stop, 1-based inclusive as everywhere else.
      def element_of(text)
        match = /\A(?<chromosome>[^:]+):(?<start>\d+)-(?<stop>\d+)\z/.match(text.to_s)
        raise ValidationError, "the element field takes chr:start-stop" if match.nil?

        Epigenome::Interval.new(chromosome: match[:chromosome], start: Integer(match[:start]) - 1,
                                stop: Integer(match[:stop]), name: text.to_s)
      end

      # Where a placement sits relative to the effector's window.
      def window_word(placement)
        return "best" if placement.in_optimum?

        placement.in_window? ? "inside" : "outside"
      end
    end
  end
end
