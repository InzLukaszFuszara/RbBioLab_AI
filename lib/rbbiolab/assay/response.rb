# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../errors"
require_relative "../assay"

module RbBioLab
  module Assay
    # How the cell and the immune system answer back: the p53 response to a
    # double-strand break, pre-existing immunity to the nuclease, and the
    # mosaicism an edit leaves behind.
    #
    #   p53 = RbBioLab::Assay::Response.p53(expression)
    #   p53.selected?   # whether the surviving pool is selected for p53 loss
    #
    # A cut is a double-strand break, and a cell with working p53 arrests or
    # dies. The cells that edit best can therefore be the cells whose p53 is
    # already broken, which is the finding that stopped a field in 2018 and is
    # still the thing to check before a pool is expanded.
    module Response
      # Genes whose message rises when p53 is activated.
      P53_TARGETS = %w[CDKN1A MDM2 GADD45A BBC3 SESN1 RPS27L].freeze

      # A fold change above this counts as the pathway being on.
      P53_THRESHOLD = 1.5

      # Fraction of targets that must rise before the pathway is called active.
      P53_QUORUM = 0.5

      # What the expression data showed about p53.
      P53Report = Struct.new(:fold_changes, :active, :raised, :viability, :notes, :warnings,
                             keyword_init: true) do
        # Whether the pathway is on.
        def active? = active

        # Whether the surviving pool looks selected for a broken pathway.
        def selected? = !active && !viability.nil? && viability < 0.5

        # The targets that rose, largest first.
        def ranked = fold_changes.sort_by { |_, value| -value }
      end

      # The nuclease proteins people already have antibodies or T cells to.
      NUCLEASE_IMMUNITY = {
        SpCas9: { species: "Streptococcus pyogenes", antibodies: 0.58, t_cells: 0.67,
                  reference: "Charlesworth et al. 2019, Nat Med 25:249" },
        SaCas9: { species: "Staphylococcus aureus", antibodies: 0.78, t_cells: 0.78,
                  reference: "Charlesworth et al. 2019, Nat Med 25:249" },
        Cas12a: { species: "Acidaminococcus / Lachnospiraceae", antibodies: 0.05, t_cells: 0.10,
                  reference: "Wagner et al. 2019, Nat Med 25:242 (lower than Cas9, less studied)" }
      }.freeze

      # What a nuclease faces in a human population.
      ImmunityReport = Struct.new(:nuclease, :antibodies, :t_cells, :route_matters, :notes,
                                  :warnings, keyword_init: true) do
        # The larger of the two pre-existing fractions.
        def worst = [antibodies, t_cells].max
      end

      # What an edited pool or animal looks like allele by allele.
      MosaicismReport = Struct.new(:alleles, :genotypes, :dominant, :clonal, :notes, :warnings,
                                   keyword_init: true) do
        # How many distinct genotypes were seen.
        def genotype_count = genotypes.length

        # Whether one genotype makes up most of the pool.
        def clonal? = clonal
      end

      module_function

      # :call-seq:
      #   p53(expression, viability: nil) -> report
      #
      # +expression+ maps gene name to fold change against an unedited control.
      # Raises when none of the p53 target genes are in the data, because a
      # pathway cannot be called from genes that were not measured.
      def p53(expression, viability: nil)
        measured = expression.transform_keys { |gene| gene.to_s.upcase }.slice(*P53_TARGETS)
        if measured.empty?
          raise UnknownComponentError,
                "none of the p53 targets were measured; expected any of #{P53_TARGETS.join(", ")}"
        end

        raised = measured.count { |_, value| value >= P53_THRESHOLD }
        active = raised >= (measured.length * P53_QUORUM)
        P53Report.new(fold_changes: measured, active: active, raised: raised, viability: viability,
                      notes: p53_notes(measured, raised), warnings: p53_warnings(active, viability, measured))
      end

      # The sentences behind a p53 call.
      def p53_notes(measured, raised)
        ["#{raised} of #{measured.length} p53 target(s) rose at least " \
         "#{P53_THRESHOLD}-fold against the control.",
         "A cut is a double-strand break: an intact p53 pathway answers it with arrest " \
         "or death, so this is expected after editing and its absence is the finding.",
         "Reference: Haapaniemi et al. 2018, Nat Med 24:927; Ihry et al. 2018, Nat Med 24:939."]
      end

      # What a p53 result does and does not support.
      def p53_warnings(active, viability, measured)
        list = []
        unless active
          list << "the p53 pathway did not respond to the cut. In a pool that edited well " \
                  "this is the selection to worry about: cells with a broken pathway " \
                  "out-grow the rest. Sequence TP53 before expanding this pool."
        end
        if !viability.nil? && viability < 0.5
          list << "viability is #{(viability * 100).round} %, so whatever survived is a " \
                  "selected population and not the pool you edited"
        end
        if measured.length < 3
          list << "only #{measured.length} target(s) were measured; the pathway call is weak " \
                  "below three"
        end
        list
      end

      # :call-seq:
      #   immunity(nuclease, route: :ex_vivo) -> report
      #
      # What pre-existing immunity a nuclease faces, and whether the route makes
      # it matter.
      def immunity(nuclease, route: :ex_vivo)
        entry = NUCLEASE_IMMUNITY.fetch(nuclease.to_sym) do
          raise UnknownComponentError,
                "no immunity data for #{nuclease}; known: #{NUCLEASE_IMMUNITY.keys.join(", ")}"
        end
        matters = route.to_sym != :ex_vivo
        ImmunityReport.new(nuclease: nuclease.to_sym, antibodies: entry[:antibodies],
                           t_cells: entry[:t_cells], route_matters: matters,
                           notes: immunity_notes(nuclease, entry),
                           warnings: immunity_warnings(entry, matters))
      end

      # Where the immunity figures come from.
      def immunity_notes(nuclease, entry)
        ["#{nuclease} comes from #{entry[:species]}, which most people have met.",
         "Antibodies in about #{(entry[:antibodies] * 100).round} % of adults; " \
         "reactive T cells in about #{(entry[:t_cells] * 100).round} %.",
         "Reference: #{entry[:reference]}."]
      end

      # What immunity means for the route chosen.
      def immunity_warnings(entry, matters)
        list = []
        list << if matters
                  "given in the body, a nuclease #{(entry[:t_cells] * 100).round} % of people " \
                    "have T cells against will be cleared, and the cells expressing it may be " \
                    "killed; keep expression transient"
                else
                  "edited ex vivo and washed, pre-existing immunity mostly does not apply to " \
                    "the nuclease, though it still applies to anything expressed in the product"
                end
        list
      end

      # :call-seq:
      #   mosaicism(alleles) -> report
      #
      # +alleles+ maps a genotype, as a string, to how many cells or reads
      # carried it. Says how mixed the pool is, which is what decides whether a
      # phenotype can be attributed to the edit.
      def mosaicism(alleles)
        counts = alleles.transform_values(&:to_i).reject { |_, count| count.zero? }
        raise SequenceError, "no alleles to assess" if counts.empty?

        total = counts.values.sum
        genotypes = counts.to_h { |genotype, count| [genotype, (count / total.to_f).round(4)] }
        dominant = genotypes.max_by { |_, share| share }
        MosaicismReport.new(alleles: total, genotypes: genotypes, dominant: dominant.first,
                            clonal: dominant.last >= 0.9,
                            notes: mosaicism_notes(genotypes, dominant, total),
                            warnings: mosaicism_warnings(genotypes, dominant))
      end

      # What the pool is made of.
      def mosaicism_notes(genotypes, dominant, total)
        ["#{genotypes.length} genotype(s) across #{total} allele(s) or cell(s).",
         "The most common is #{dominant.first.inspect} at #{(dominant.last * 100).round(1)} %."]
      end

      # What a mixed pool does not let you say.
      def mosaicism_warnings(genotypes, dominant)
        list = []
        if dominant.last < 0.9
          list << "the pool is mosaic: no genotype is above 90 %, so a phenotype measured " \
                  "on it belongs to the mixture and not to the edit. Clone it, or report " \
                  "the genotype distribution alongside the phenotype."
        end
        if genotypes.length > 5
          list << "#{genotypes.length} genotypes is more than a founder animal or a clone " \
                  "should carry; this looks like a pool rather than a line"
        end
        list
      end
    end
  end
end
