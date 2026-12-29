# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../errors"
require_relative "gate"

module RbBioLab
  module Safety
    # What the law of a jurisdiction requires before a somatic editing design
    # can be given to a person, and what it forbids outright.
    #
    #   path = RbBioLab::Safety::Jurisdiction.path(:pl, design: { context: :muscle })
    #   path.permitted?   # => true, for a somatic design
    #   path.steps        # the authorisations, in the order they are obtained
    #   path.blocks       # what no authorisation can lift
    #
    # Two warnings belong on every answer here, and the module prints both.
    # RbBioLab AI is not a legal adviser: this is a map of the statutes, not an
    # opinion that a particular programme complies with them. And a permitted
    # path is a path to a clinical trial, not a permission to treat anyone —
    # the research-use-only statement still holds.
    #
    # The germline block is not part of this map. It is refused by the gate
    # before a jurisdiction is consulted, and no jurisdiction entry can lift it.
    module Jurisdiction
      # One authorisation or obligation on the path.
      Step = Struct.new(:order, :body, :instrument, :what, :note, keyword_init: true)

      # The path for one design in one jurisdiction. A blocked design has no
      # steps: there is no path to lay out, which is the point of a block.
      Path = Struct.new(:jurisdiction, :label, :scope, :steps, :blocks, :notes, :statement,
                        keyword_init: true) do
        # True when the design is of a kind this jurisdiction allows at all.
        def permitted? = blocks.empty?

        # The bodies a sponsor deals with, in order.
        def bodies = steps.map(&:body).uniq
      end

      # Jurisdictions RbBioLab AI maps. Each names the instruments by their own
      # titles, so a reader can find them.
      JURISDICTIONS = {
        pl: { label: "Poland", parent: :eu },
        eu: { label: "European Union", parent: nil }
      }.freeze

      # The European layer, which applies in Poland as well.
      EU_STEPS = [
        { body: "European Commission / EMA",
          instrument: "Regulation (EC) No 1394/2007 on advanced therapy medicinal products",
          what: "classification as a gene therapy medicinal product (an ATMP)",
          note: "A somatic editing product is an ATMP; the ATMP route, not the " \
                "ordinary medicinal-product route, is the one it travels." },
        { body: "EMA Committee for Advanced Therapies",
          instrument: "Directive 2001/83/EC, Annex I Part IV",
          what: "the quality, non-clinical and clinical requirements the file must meet",
          note: "The requirements that define what the dossier has to contain." },
        { body: "national competent authority through CTIS",
          instrument: "Regulation (EU) No 536/2014 on clinical trials",
          what: "authorisation of the clinical trial",
          note: "One application through the EU portal, assessed by the member " \
                "states concerned." }
      ].freeze

      # The Polish layer, on top of the European one.
      PL_STEPS = [
        { body: "Prezes Urzędu Rejestracji Produktów Leczniczych, Wyrobów Medycznych " \
                "i Produktów Biobójczych (URPL)",
          instrument: "ustawa z dnia 9 marca 2023 r. o badaniach klinicznych produktów " \
                      "leczniczych stosowanych u ludzi (Dz.U. 2023 poz. 605), art. 9",
          what: "the decision permitting the clinical trial in Poland",
          note: "The President of URPL is the competent authority for the proceedings." },
        { body: "Naczelna Komisja Bioetyczna",
          instrument: "ustawa o badaniach klinicznych, art. 15–16",
          what: "the ethics assessment of the trial",
          note: "The committee sits at the Medical Research Agency (ABM) and prepares " \
                "the ethical part of the assessment." },
        { body: "Główny Inspektor Farmaceutyczny",
          instrument: "ustawa z dnia 6 września 2001 r. — Prawo farmaceutyczne, art. 38a",
          what: "consent to manufacture, where the product is made under the hospital " \
                "exemption",
          note: "Granted after a GMP inspection; each batch is certified as made for " \
                "an individually prescribed product for a given patient." }
      ].freeze

      # What no authorisation lifts, with the instrument that forbids it.
      BLOCKS = {
        germline: { instrument: "Regulation (EU) No 536/2014, Article 90(2)",
                    text: "No gene therapy clinical trial may be carried out which " \
                          "results in modifications to the subject's germ line genetic " \
                          "identity. RbBioLab AI refuses such a design before any " \
                          "jurisdiction is consulted." },
        enhancement: { instrument: "Regulation (EC) No 1394/2007; national oversight",
                       text: "An editing design whose purpose is enhancement rather " \
                             "than treatment is not a medicinal use, and is flagged " \
                             "for oversight rather than planned for." }
      }.freeze

      # Said with every path, because a map of statutes is not legal advice.
      DISCLAIMER = "This is a map of the instruments that apply, not legal advice and " \
                   "not an opinion that a programme complies with them. A permitted " \
                   "path leads to an authorised clinical trial, never to treating " \
                   "someone outside one."

      module_function

      # :call-seq:
      #   Jurisdiction.path(code, design: {}) -> path
      #
      # The regulatory path for a design in a jurisdiction. A germline design
      # is refused by the gate first; a design that reaches here and is still
      # germline is returned with the block rather than with a path.
      def path(code, design: {})
        code = code.to_s.downcase.to_sym
        entry = JURISDICTIONS[code] or raise Error, "no regulatory map for #{code.inspect}"
        verdict = Gate.evaluate(design)
        blocks = blocks_for(verdict)
        Path.new(
          jurisdiction: code, label: entry[:label], scope: scope_for(verdict),
          steps: blocks.empty? ? steps_for(code) : [], blocks: blocks,
          notes: notes_for(code, verdict), statement: RESEARCH_USE_ONLY
        ).freeze
      end

      # :call-seq:
      #   Jurisdiction.non_viral_note(formulation) -> string
      #
      # What a non-viral formulation changes about the path, and what it does
      # not. Takes anything that answers +gmo?+, such as a CRISPR-Gold particle.
      def non_viral_note(formulation)
        return viral_note unless formulation.respond_to?(:gmo?) && !formulation.gmo?

        "The formulation contains no genetically modified organism, so the GMO " \
          "consent a viral vector needs under Directive 2001/18/EC and the Polish " \
          "ustawa z dnia 22 czerwca 2001 r. o organizmach genetycznie zmodyfikowanych " \
          "does not arise for the product itself. Every other step stands: it is " \
          "still a gene therapy medicinal product, and it still needs the trial " \
          "authorisation and the ethics opinion."
      end

      # The note for a formulation that does carry a modified organism.
      def viral_note
        "The formulation carries a viral vector, so the GMO assessment under " \
          "Directive 2001/18/EC and the Polish GMO act applies on top of the " \
          "medicinal-product path."
      end

      # The steps of this jurisdiction, European layer first.
      def steps_for(code)
        source = code == :pl ? EU_STEPS + PL_STEPS : EU_STEPS
        source.each_with_index.map { |step, index| Step.new(order: index + 1, **step).freeze }
      end

      # What the gate's verdict blocks, by name.
      def blocks_for(verdict)
        return [] if verdict.status != :refused

        [BLOCKS[:germline].merge(reasons: verdict.refusals)]
      end

      # Somatic or germline, as the gate read the design.
      def scope_for(verdict) = verdict.allowed? ? :somatic : :germline

      # The sentences printed with the path.
      def notes_for(code, verdict)
        notes = [DISCLAIMER]
        notes << "The design is flagged for oversight: #{verdict.flags.join("; ")}." if
          verdict.flagged?
        if code == :pl
          notes << "In Poland the European instruments apply directly; the national " \
                   "acts name the bodies that decide."
        end
        notes
      end
    end
  end
end
