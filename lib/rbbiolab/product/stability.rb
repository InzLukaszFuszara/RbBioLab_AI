# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../errors"
require_relative "../evidence"
require_relative "../product"

module RbBioLab
  module Product
    # Where a protein is liable to change on the shelf, and what that is not.
    #
    # The sequence says where a modification *can* happen. It does not say
    # whether it will, how fast, or whether it matters: those come from a
    # stability study, which is time in a fridge and an assay, not a
    # calculation. This module finds the liabilities and says so on every
    # answer.
    module Stability
      # The sequence liabilities this version looks for.
      LIABILITIES = {
        deamidation: { motif: /N[GSAHNDT]/, label: "asparagine deamidation",
                       note: "NG is the fastest by a wide margin; the others are slower and " \
                             "depend on the local structure, which a sequence does not give",
                       citation: "Robinson and Robinson 2001, PNAS 98:944" },
        isomerisation: { motif: /D[GSP]/, label: "aspartate isomerisation",
                         note: "DG and DS form isoaspartate, which changes the backbone " \
                               "without changing the mass by much",
                         citation: "Geiger and Clarke 1987, J Biol Chem 262:785" },
        oxidation: { motif: /[MW]/, label: "methionine or tryptophan oxidation",
                     note: "surface exposure decides the rate, and the sequence does not say " \
                           "which residues are exposed",
                     citation: "Ji et al. 2009, J Pharm Sci 98:4485" },
        fragmentation: { motif: /D[PG]/, label: "acid-catalysed fragmentation",
                         note: "the DP bond is the one that goes first at low pH" },
        free_cysteine: { motif: /C/, label: "free cysteine",
                         note: "a cysteine not in a disulphide can scramble or form a dimer; " \
                               "which cysteines are paired is not in the sequence" }
      }.freeze

      # Said on every answer.
      A_MOTIF_IS_NOT_A_RATE =
        "A motif is a place where a modification can happen, not a rate at which it does. " \
        "Whether it happens depends on the structure, the formulation and the temperature, and " \
        "the only way to know is a stability study: time, storage and an assay."

      # Said on every answer.
      NO_SHELF_LIFE =
        "No shelf life is calculated here and none is implied. A shelf life comes from real-time " \
        "data at the storage condition claimed, and an accelerated study supports it rather " \
        "than replacing it."

      # One liable site.
      Site = Struct.new(:kind, :label, :residues, :position, :note, :citation,
                        keyword_init: true) do
        # How the site is written in a report.
        def where = "#{residues} at #{position}"

        # Hash form for reports and the windows.
        def to_h
          { kind: kind, label: label, residues: residues, position: position, note: note,
            citation: citation }.compact
        end
      end

      module_function

      # The liabilities this version looks for.
      def kinds = LIABILITIES.keys

      # :call-seq:
      #   Stability.scan(sequence, kinds: nil) -> Hash
      #
      # Every liable site in a protein sequence, grouped by kind.
      def scan(sequence, kinds: nil)
        residues = sequence.to_s.upcase.gsub(/[^A-Z]/, "")
        raise ValidationError, "a scan needs a protein sequence" if residues.empty?

        wanted = Array(kinds).empty? ? LIABILITIES.keys : Array(kinds).map { |k| k.to_s.to_sym }
        check(wanted)
        sites = wanted.flat_map { |kind| sites_of(residues, kind) }
        { residues: residues.length, sites: sites.map(&:to_h),
          by_kind: sites.group_by(&:kind).transform_values(&:length),
          claims: [Evidence.claim("#{sites.length} sequence liability site(s) in " \
                                  "#{residues.length} residues", :measured_here,
                                  source: "a motif scan of the sequence given").to_h],
          notes: notes_for(sites) }
      end

      # :call-seq:
      #   Stability.study(conditions:) -> Hash
      #
      # What a stability study has to record for its result to mean anything.
      def study(conditions:)
        given = Array(conditions)
        raise ValidationError, "a stability study needs at least one storage condition" if
          given.empty?

        { conditions: given,
          records: ["the storage temperature, as measured and not as intended",
                    "the container and closure, because the result belongs to them too",
                    "the assay at each time point, with its own controls",
                    "the time points themselves, including the ones that were missed"],
          notes: [A_MOTIF_IS_NOT_A_RATE, NO_SHELF_LIFE,
                  "An accelerated condition shows which degradation paths exist. It does not " \
                  "give the rate at the storage condition, because the paths do not all " \
                  "speed up together.",
                  "A result from one batch is a result from one batch."] }
      end

      # The sites of one kind of liability.
      def sites_of(residues, kind)
        spec = LIABILITIES.fetch(kind)
        residues.enum_for(:scan, spec[:motif]).map do
          match = Regexp.last_match
          Site.new(kind: kind, label: spec[:label], residues: match[0],
                   position: match.begin(0) + 1, note: spec[:note], citation: spec[:citation])
        end
      end

      # A kind this version does not look for.
      def check(wanted)
        unknown = wanted - LIABILITIES.keys
        return if unknown.empty?

        raise UnknownComponentError,
              "#{unknown.join(", ")} is not a liability this version looks for; " \
              "known: #{kinds.join(", ")}"
      end

      # What the reader has to be told.
      def notes_for(sites)
        notes = [A_MOTIF_IS_NOT_A_RATE, NO_SHELF_LIFE]
        fast = sites.select { |site| site.kind == :deamidation && site.residues == "NG" }
        unless fast.empty?
          notes << "#{fast.length} NG site(s): #{fast.map(&:where).join(", ")}. NG deamidates " \
                   "far faster than the other asparagine contexts, which is why it is worth " \
                   "naming separately — not because the rate is known here."
        end
        if sites.any? { |site| site.kind == :free_cysteine }
          notes << "Which cysteines are paired in a disulphide is not in the sequence. The " \
                   "ones that are paired are not free, and a sequence scan cannot tell them " \
                   "apart."
        end
        notes << "A liability found here is a place to watch in a stability study, not a " \
                 "defect in the product."
        notes
      end

      private_class_method :sites_of, :check, :notes_for
    end
  end
end
