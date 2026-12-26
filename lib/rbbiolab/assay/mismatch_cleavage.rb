# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../errors"
require_relative "../assay"

module RbBioLab
  module Assay
    # T7 endonuclease I and Surveyor assays, read off a gel.
    #
    #   result = RbBioLab::Assay::MismatchCleavage.quantify(
    #     parent: 1200.0, cleaved: [400.0, 350.0], enzyme: :t7e1
    #   )
    #   result.indel_fraction   # => 0.22
    #
    # The arithmetic is the standard one: the fraction cleaved is the cleaved
    # band intensity over the total, and the indel fraction follows from the
    # binomial reannealing model, 1 - sqrt(1 - cleaved).
    #
    # The assay's limits are reported with the number, because they are what
    # people forget. It cannot see a homozygous indel shared by every allele, it
    # saturates above roughly 40 %, it does not distinguish an insertion from a
    # deletion, and T7E1 over-reports where the amplicon carries a natural
    # heterozygous variant. Anything that has to be quantitative goes to
    # Assay::Amplicon or Assay::Tide instead; this is a yes-or-no bench check.
    module MismatchCleavage
      # The enzymes RbBioLab AI knows, and what each is good for.
      ENZYMES = {
        t7e1: { label: "T7 endonuclease I", floor: 0.03, ceiling: 0.40,
                note: "Cuts any mismatch of one base or more, and over-reports " \
                      "single-base mismatches; good at seeing an indel, poor at sizing it.",
                reference: "Vouillot et al. 2015, G3 5:407" },
        surveyor: { label: "Surveyor nuclease", floor: 0.05, ceiling: 0.35,
                    note: "Less sensitive to a single-base mismatch than T7E1, so it " \
                          "under-reports base editing and reads substitutions poorly.",
                    reference: "Qiu et al. 2004, Biotechniques 36:702" }
      }.freeze

      # What the gel showed.
      Result = Struct.new(:enzyme, :parent, :cleaved, :cleaved_fraction, :indel_fraction,
                          :notes, :warnings, keyword_init: true) do
        # The indel fraction as a percentage, the way a figure legend writes it.
        def percent = (indel_fraction * 100).round(1)

        # Whether the number is inside the assay's usable range.
        def quantitative? = warnings.none? { |warning| warning.include?("outside") }
      end

      module_function

      # :call-seq:
      #   quantify(parent:, cleaved:, enzyme: :t7e1) -> result
      #
      # +parent+ is the intensity of the uncut band and +cleaved+ the
      # intensities of the cleavage products. Raises when the intensities are
      # negative or add up to nothing.
      def quantify(parent:, cleaved:, enzyme: :t7e1)
        entry = self[enzyme]
        products = Array(cleaved).map(&:to_f)
        raise SequenceError, "band intensities cannot be negative" if
          products.any?(&:negative?) || parent.to_f.negative?

        total = parent.to_f + products.sum
        raise SequenceError, "the lane is empty: every band is zero" if total.zero?

        fraction = products.sum / total
        Result.new(enzyme: enzyme.to_sym, parent: parent.to_f, cleaved: products,
                   cleaved_fraction: fraction.round(4), indel_fraction: indel_for(fraction),
                   notes: notes_for(entry, products), warnings: warnings_for(entry, fraction, products))
      end

      # The indel fraction implied by a cleaved fraction, under the binomial
      # reannealing model: a heteroduplex forms only between a wild-type and an
      # edited strand, so the cleaved fraction is 2f(1-f).
      def indel_for(fraction) = (1.0 - Math.sqrt([1.0 - fraction, 0.0].max)).round(4)

      # An enzyme entry by name.
      def [](name)
        ENZYMES.fetch(name.to_sym) do
          raise UnknownComponentError,
                "unknown mismatch-cleavage enzyme #{name.inspect}; " \
                "known: #{ENZYMES.keys.join(", ")}"
        end
      end

      # What the assay measured.
      def notes_for(entry, products)
        ["#{entry[:label]}: #{entry[:note]}",
         "#{products.length} cleavage product(s) quantified.",
         "Indel fraction from 1 − √(1 − cleaved), the binomial reannealing model.",
         "Reference: #{entry[:reference]}."]
      end

      # What the number does not support.
      def warnings_for(entry, fraction, products)
        indel = indel_for(fraction)
        list = []
        unless indel.between?(entry[:floor], entry[:ceiling])
          list << "#{(indel * 100).round(1)} % is outside the assay's usable range " \
                  "(#{(entry[:floor] * 100).round} – #{(entry[:ceiling] * 100).round} %); " \
                  "quantify it by amplicon sequencing or TIDE instead"
        end
        if products.length == 1
          list << "a single cleavage product was quantified; both products of the cut " \
                  "should be measured, or the fraction is halved"
        end
        list << "this assay cannot see an indel shared by every allele, and does not " \
                "tell an insertion from a deletion"
        list
      end
    end
  end
end
