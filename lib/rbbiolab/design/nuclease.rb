# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../errors"
require_relative "../design"

module RbBioLab
  module Design
    # A CRISPR nuclease or nuclease variant, and the registry of the systems
    # RbBioLab AI can design guides for.
    #
    #   spcas9 = RbBioLab::Design::Nuclease[:SpCas9]
    #   spcas9.pam              # => "NGG"
    #   spcas9.spacer_length    # => 20
    #   spcas9.pam_side         # => :three_prime
    #
    # Each entry records the PAM grammar in IUPAC codes, which side of the
    # protospacer the PAM sits on, the spacer length, the cut offset measured
    # from the PAM-proximal end of the protospacer, the end chemistry, and a
    # literature reference. The scoring models that go with each system arrive
    # with the plug-in API in v0.4.
    class Nuclease
      # IUPAC ambiguity codes expanded to the bases they match.
      IUPAC = {
        "A" => %w[A], "C" => %w[C], "G" => %w[G], "T" => %w[T],
        "R" => %w[A G], "Y" => %w[C T], "S" => %w[C G], "W" => %w[A T],
        "K" => %w[G T], "M" => %w[A C],
        "B" => %w[C G T], "D" => %w[A G T], "H" => %w[A C T], "V" => %w[A C G],
        "N" => %w[A C G T]
      }.freeze

      # [Symbol] registry key, e.g. +:SpCas9+.
      attr_reader :name
      # [String] PAM in IUPAC codes, e.g. "NGG".
      attr_reader :pam
      # [Symbol] +:three_prime+ (Cas9) or +:five_prime+ (Cas12a).
      attr_reader :pam_side
      # [Integer] protospacer length in bases.
      attr_reader :spacer_length
      # [Integer] cut position relative to the PAM-proximal protospacer end.
      attr_reader :cut_offset
      # [Symbol] +:blunt+ or +:staggered+ double-strand break ends.
      attr_reader :ends
      # [Boolean] whether the coding sequence fits in a single AAV with a promoter.
      attr_reader :aav_compatible
      # [Symbol] +:dsb+, +:nick+ or +:rna+ — what the enzyme does to its target.
      attr_reader :activity
      # [String] literature reference for the PAM and the cut geometry.
      attr_reader :reference
      # [String] one-line note on when to pick this system.
      attr_reader :note

      # :call-seq:
      #   Nuclease.new(name:, pam:, ...) -> nuclease
      #
      # Builds an immutable nuclease description. Prefer Nuclease.[] to look up
      # a registered system.
      def initialize(name:, pam:, spacer_length:, cut_offset:, reference:, note:,
                     pam_side: :three_prime, ends: :blunt, aav_compatible: false,
                     activity: :dsb)
        @name = name.to_sym
        @pam = pam.upcase.freeze
        @pam_side = pam_side
        @spacer_length = Integer(spacer_length)
        @cut_offset = Integer(cut_offset)
        @ends = ends
        @aav_compatible = aav_compatible
        @activity = activity
        @reference = reference.freeze
        @note = note.freeze
        freeze
      end

      # Length of the PAM in bases.
      def pam_length = @pam.length

      # :call-seq:
      #   pam_matches?(bases) -> true or false
      #
      # True when +bases+ satisfies the PAM grammar. +bases+ must be exactly
      # #pam_length long; a shorter window (the end of a sequence) does not match.
      def pam_matches?(bases)
        text = bases.to_s.upcase
        return false unless text.length == pam_length

        @pam.each_char.with_index.all? do |code, i|
          IUPAC.fetch(code, []).include?(text[i])
        end
      end

      # A regular expression equivalent to the PAM grammar, used by the native
      # scanner's pure-Ruby fallback.
      def pam_regexp
        Regexp.new(@pam.each_char.map { |code| "[#{IUPAC.fetch(code).join}]" }.join)
      end

      # True when the enzyme targets RNA rather than DNA, e.g. Cas13.
      def rna_targeting? = @activity == :rna

      # The registered systems, keyed by Symbol.
      REGISTRY = {
        SpCas9: new(
          name: :SpCas9, pam: "NGG", spacer_length: 20, cut_offset: -3,
          reference: "Jinek et al. 2012; Cong et al. 2013",
          note: "Default system: best characterised, richest scoring models."
        ),
        "SpCas9-VQR": new(
          name: :"SpCas9-VQR", pam: "NGA", spacer_length: 20, cut_offset: -3,
          reference: "Kleinstiver et al. 2015",
          note: "Reaches NGA sites where no NGG PAM is in range."
        ),
        "SpCas9-VRER": new(
          name: :"SpCas9-VRER", pam: "NGCG", spacer_length: 20, cut_offset: -3,
          reference: "Kleinstiver et al. 2015",
          note: "Narrow NGCG PAM; useful for precise placement of an edit window."
        ),
        "SpCas9-NRCH": new(
          name: :"SpCas9-NRCH", pam: "NRCH", spacer_length: 20, cut_offset: -3,
          reference: "Miller et al. 2020",
          note: "Reaches NRCH sites, which is how a base editor is brought to the sickle " \
                "codon of HBB; the relaxed PAM costs specificity, so score accordingly."
        ),
        SpRY: new(
          name: :SpRY, pam: "NRN", spacer_length: 20, cut_offset: -3,
          reference: "Walton et al. 2020",
          note: "Near-PAMless: use when the edit position fixes the cut site. " \
                "Expect more off-targets and score accordingly."
        ),
        SaCas9: new(
          name: :SaCas9, pam: "NNGRRT", spacer_length: 21, cut_offset: -3,
          aav_compatible: true,
          reference: "Ran et al. 2015",
          note: "Small enough to fit an AAV with a promoter; first choice for in vivo AAV."
        ),
        Cas12a: new(
          name: :Cas12a, pam: "TTTV", spacer_length: 23, cut_offset: 18,
          pam_side: :five_prime, ends: :staggered,
          reference: "Zetsche et al. 2015",
          note: "5' T-rich PAM, staggered ends favour HDR, and one transcript can " \
                "carry several guides for multiplexing."
        ),
        "eSpCas9-1.1": new(
          name: :"eSpCas9-1.1", pam: "NGG", spacer_length: 20, cut_offset: -3,
          reference: "Slaymaker et al. 2016",
          note: "High-fidelity variant: fewer off-targets, some loss of on-target activity."
        ),
        "HiFi-Cas9": new(
          name: :"HiFi-Cas9", pam: "NGG", spacer_length: 20, cut_offset: -3,
          reference: "Vakulskas et al. 2018",
          note: "High-fidelity variant that keeps on-target activity as RNP."
        ),
        "SpCas9-D10A": new(
          name: :"SpCas9-D10A", pam: "NGG", spacer_length: 20, cut_offset: -3,
          activity: :nick,
          reference: "Ran et al. 2013",
          note: "Nickase: paired guides give a staggered break with a much lower " \
                "off-target rate; also the nicking enzyme of PE3/PE5."
        ),
        Cas13d: new(
          name: :Cas13d, pam: "NNN", spacer_length: 22, cut_offset: 0,
          activity: :rna,
          reference: "Konermann et al. 2018",
          note: "RNA targeting: knockdown without touching the genome."
        )
      }.freeze

      class << self
        # :call-seq:
        #   Nuclease[name] -> nuclease
        #
        # Looks up a registered nuclease. Raises UnknownComponentError when
        # +name+ is not registered.
        def [](name)
          REGISTRY.fetch(name.to_sym) do
            raise UnknownComponentError,
                  "unknown nuclease #{name.inspect}; known: #{names.join(", ")}"
          end
        end

        # Every registered nuclease.
        def all = REGISTRY.values

        # Names of every registered nuclease.
        def names = REGISTRY.keys

        # Nucleases whose coding sequence fits a single AAV.
        def aav_compatible = all.select(&:aav_compatible)
      end
    end
  end
end
