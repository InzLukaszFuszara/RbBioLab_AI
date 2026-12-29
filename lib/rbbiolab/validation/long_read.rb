# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../errors"
require_relative "../evidence"
require_relative "../validation"

module RbBioLab
  module Validation
    # Long reads as a category of their own, because they answer a question no
    # short-read assay can.
    #
    # Sequence and methylation come off the same molecule on a nanopore or a
    # PacBio instrument. That is the only way to say that *this* allele, the
    # edited one, carries *this* methylation state — and at an imprinted locus
    # or after an epigenetic edit that is the whole question. Short reads give
    # both facts and cannot join them: the molecule is gone by the time the
    # bases are called.
    #
    #   RbBioLab::Validation::LongRead.plan(locus: "HBB", phase: true)
    module LongRead
      # The platforms this version plans for.
      PLATFORMS = {
        nanopore: { label: "Oxford Nanopore", modifications: "called from the raw signal, so " \
                                                             "5mC and 5hmC can be separated " \
                                                             "with the right model",
                    read_length: "limited by the DNA, not by the instrument: tens of " \
                                 "kilobases routinely, megabases with careful extraction",
                    note: "the basecaller's version changes the answer, so record it with " \
                          "the data; modkit reads the MM/ML tags and is under the ONT " \
                          "Public License v1.0",
                    citation: "Simpson et al. 2017, Nat Methods 14:407" },
        pacbio: { label: "PacBio HiFi", modifications: "5mC called from kinetics in the " \
                                                       "HiFi reads",
                  read_length: "15 to 25 kb, with consensus accuracy high enough for " \
                               "variant calling on single molecules",
                  note: "higher per-base accuracy than nanopore, shorter reads, and 5hmC is " \
                        "not separated",
                  citation: "Wenger et al. 2019, Nat Biotechnol 37:1155" }
      }.freeze

      # What short reads cannot do, said wherever phasing is the point.
      SHORT_READS_CANNOT_PHASE =
        "Short reads cannot phase an edited allele with its own epigenetic state. They give " \
        "the sequence and they give the methylation, and nothing joins the two: the molecule " \
        "is fragmented before either is read. Listing a short-read assay as an alternative " \
        "here would be listing a different experiment."

      # Said on every plan.
      COVERAGE_IS_PER_ALLELE =
        "Coverage for phasing is counted per allele, not per locus. A diploid site read at " \
        "30× is read at about 15× per allele before any loss to mapping, and a mosaic " \
        "population divides it further: a subclone at 10 % of the cells has a tenth of that " \
        "again."

      # One phasing plan.
      Plan = Struct.new(:locus, :platform, :span, :coverage, :phased, :steps, :claims,
                        :warnings, keyword_init: true) do
        # Hash form for reports, +--json+ and the windows.
        def to_h
          { locus: locus, platform: platform, span: span, coverage: coverage, phased: phased,
            steps: steps, claims: claims.map(&:to_h), warnings: warnings }
        end
      end

      module_function

      # The platforms this version plans for.
      def platforms = PLATFORMS.keys

      # One platform, with what it does and does not resolve.
      def platform(name)
        PLATFORMS.fetch(name.to_s.to_sym) do
          raise UnknownComponentError,
                "unknown platform #{name.inspect}; known: #{platforms.join(", ")}"
        end
      end

      # :call-seq:
      #   LongRead.plan(locus:, platform: :nanopore, span: 20_000, cells: nil,
      #                 subclone: nil, phase: true) -> Plan
      #
      # The run that would phase an edited allele with its methylation.
      # +subclone+ is the share of cells carrying the edit, where it is known,
      # because that is what decides the coverage.
      def plan(locus:, platform: :nanopore, span: 20_000, subclone: nil, phase: true)
        chosen = self.platform(platform)
        raise ValidationError, "a phasing plan needs a locus" if locus.to_s.empty?

        Plan.new(locus: locus.to_s, platform: platform.to_s.to_sym, span: span,
                 coverage: coverage_for(subclone), phased: phase,
                 steps: steps_for(chosen, phase, span),
                 claims: [Evidence.claim("#{chosen[:label]}: #{chosen[:modifications]}",
                                         :replicated, source: chosen[:citation])],
                 warnings: warnings_for(chosen, phase, subclone))
      end

      # The coverage a plan should aim for, with what the number is for.
      def coverage_for(subclone)
        base = 30
        if subclone.nil?
          return { per_locus: base, per_allele: base / 2,
                   note: "30× at the locus is the usual starting point for calling " \
                         "modifications confidently on both alleles" }
        end

        share = subclone.to_f
        raise ValidationError, "a subclone share is between 0 and 1" unless
          share.positive? && share <= 1

        needed = (base / share).ceil
        { per_locus: needed, per_allele: needed / 2, subclone: share,
          note: "a subclone at #{(share * 100).round} % of the cells needs about #{needed}× " \
                "at the locus to be read at #{base}× itself" }
      end

      # What the run involves.
      def steps_for(chosen, phase, span)
        steps = ["Extract high-molecular-weight DNA: the read length is set by the DNA, not " \
                 "by the instrument (#{chosen[:read_length]}).",
                 "Enrich the locus by adaptive sampling or by a Cas9-targeted protocol, " \
                 "unless the whole genome is being sequenced anyway.",
                 "Call modifications with the model and version recorded alongside the data."]
        if phase
          steps << "Phase the reads by the variants they carry, including the edit itself: " \
                   "the edit is often the only heterozygous site in the #{span} base window, " \
                   "which makes it both the thing being phased and the thing phasing it."
          steps << "Report the methylation of each haplotype separately. A mean over both " \
                   "alleles is the number this experiment was run to avoid."
        end
        steps
      end

      # Everything the designer has to be told.
      def warnings_for(chosen, phase, subclone)
        warnings = [COVERAGE_IS_PER_ALLELE, chosen[:note]]
        warnings << SHORT_READS_CANNOT_PHASE if phase
        if subclone && subclone.to_f < 0.1
          warnings << "A subclone below a tenth of the population needs coverage that is " \
                      "often cheaper to avoid: sorting or cloning the edited cells first " \
                      "turns a sequencing problem into a cell-culture one."
        end
        warnings << "An indel inside a homopolymer is where both platforms are weakest; " \
                    "where the edit is one, confirm it with an orthogonal assay rather than " \
                    "with deeper coverage of the same error."
        warnings
      end

      private_class_method :coverage_for, :steps_for, :warnings_for
    end
  end
end
