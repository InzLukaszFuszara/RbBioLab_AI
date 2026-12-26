# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../errors"
require_relative "../sequence"
require_relative "../design/nuclease"
require_relative "../cloning"

module RbBioLab
  module Cloning
    # A restriction enzyme and the registry of the enzymes RbBioLab AI knows.
    #
    #   RbBioLab::Cloning::Enzyme[:EcoRI].site      # => "GAATTC"
    #   RbBioLab::Cloning::Enzyme[:BsaI].type_iis?  # => true
    #
    # +cut_top+ and +cut_bottom+ are offsets from the first base of the
    # recognition site, counted along the plus strand: +GAATTC+ cut by EcoRI
    # gives <tt>cut_top 1</tt> and <tt>cut_bottom 5</tt>, a four-base 5'
    # overhang. A Type IIS enzyme cuts outside its site, so its offsets are
    # larger than the site is long.
    #
    # Sites are matched with IUPAC codes, so a degenerate recogniser such as
    # +BstXI+ works without being expanded by hand.
    class Enzyme
      # [Symbol] registry key, the enzyme's name.
      attr_reader :name
      # [String] recognition site in IUPAC codes, written 5' to 3'.
      attr_reader :site
      # [Integer] cut offset on the plus strand, from the start of the site.
      attr_reader :cut_top
      # [Integer] cut offset on the minus strand, from the start of the site.
      attr_reader :cut_bottom
      # [Boolean] whether the enzyme cuts outside its recognition site.
      attr_reader :type_iis
      # [String, nil] note on methylation sensitivity or buffer, where it matters.
      attr_reader :note

      # Builds an enzyme. Prefer Enzyme.[] to look one up.
      def initialize(name:, site:, cut_top:, cut_bottom:, type_iis: false, note: nil)
        @name = name
        @site = site.upcase.freeze
        @cut_top = cut_top
        @cut_bottom = cut_bottom
        @type_iis = type_iis
        @note = note&.freeze
        freeze
      end

      # Length of the recognition site in bases.
      def length = @site.length

      # True when the enzyme cuts outside its recognition site.
      def type_iis? = @type_iis

      # Length of the overhang the enzyme leaves, negative for a 3' overhang
      # and 0 for a blunt cut.
      def overhang = @cut_bottom - @cut_top

      # +:blunt+, +:five_prime+ or +:three_prime+ — the end chemistry.
      def ends
        return :blunt if overhang.zero?

        overhang.positive? ? :five_prime : :three_prime
      end

      # True when the recognition site reads the same on both strands, so the
      # enzyme cuts a site once whichever strand it approaches from.
      def palindromic? = @site == Sequence.new(@site).reverse_complement.to_s

      # True when the site holds an IUPAC ambiguity code.
      def degenerate? = !Sequence.new(@site).unambiguous?

      # A one-line description for reports and the GUI.
      def to_s = "#{@name} #{@site} (#{ends})"

      # The enzymes RbBioLab AI can digest and assemble with: the common
      # six-cutters, the blunt cutters used for screening, and the Type IIS
      # enzymes Golden Gate needs.
      REGISTRY = {
        EcoRI: new(name: :EcoRI, site: "GAATTC", cut_top: 1, cut_bottom: 5),
        BamHI: new(name: :BamHI, site: "GGATCC", cut_top: 1, cut_bottom: 5),
        HindIII: new(name: :HindIII, site: "AAGCTT", cut_top: 1, cut_bottom: 5),
        XhoI: new(name: :XhoI, site: "CTCGAG", cut_top: 1, cut_bottom: 5),
        SalI: new(name: :SalI, site: "GTCGAC", cut_top: 1, cut_bottom: 5),
        NotI: new(name: :NotI, site: "GCGGCCGC", cut_top: 2, cut_bottom: 6),
        XbaI: new(name: :XbaI, site: "TCTAGA", cut_top: 1, cut_bottom: 5,
                  note: "Blocked by Dam methylation when followed by TC."),
        NheI: new(name: :NheI, site: "GCTAGC", cut_top: 1, cut_bottom: 5),
        KpnI: new(name: :KpnI, site: "GGTACC", cut_top: 5, cut_bottom: 1),
        SacI: new(name: :SacI, site: "GAGCTC", cut_top: 5, cut_bottom: 1),
        PstI: new(name: :PstI, site: "CTGCAG", cut_top: 5, cut_bottom: 1),
        SphI: new(name: :SphI, site: "GCATGC", cut_top: 5, cut_bottom: 1),
        NcoI: new(name: :NcoI, site: "CCATGG", cut_top: 1, cut_bottom: 5),
        NdeI: new(name: :NdeI, site: "CATATG", cut_top: 2, cut_bottom: 4),
        AgeI: new(name: :AgeI, site: "ACCGGT", cut_top: 1, cut_bottom: 5),
        AscI: new(name: :AscI, site: "GGCGCGCC", cut_top: 2, cut_bottom: 6),
        PacI: new(name: :PacI, site: "TTAATTAA", cut_top: 5, cut_bottom: 3),
        EcoRV: new(name: :EcoRV, site: "GATATC", cut_top: 3, cut_bottom: 3),
        SmaI: new(name: :SmaI, site: "CCCGGG", cut_top: 3, cut_bottom: 3),
        PmeI: new(name: :PmeI, site: "GTTTAAAC", cut_top: 4, cut_bottom: 4),
        DpnI: new(name: :DpnI, site: "GATC", cut_top: 2, cut_bottom: 2,
                  note: "Cuts only Dam-methylated DNA; used to remove the template."),
        BsaI: new(name: :BsaI, site: "GGTCTC", cut_top: 7, cut_bottom: 11, type_iis: true,
                  note: "Golden Gate workhorse; leaves a four-base 5' overhang of your choosing."),
        BsmBI: new(name: :BsmBI, site: "CGTCTC", cut_top: 7, cut_bottom: 11, type_iis: true,
                   note: "Second Golden Gate tier, used when BsaI sites are in the insert."),
        BbsI: new(name: :BbsI, site: "GAAGAC", cut_top: 8, cut_bottom: 12, type_iis: true,
                  note: "Standard for cloning spacers into U6 guide vectors."),
        SapI: new(name: :SapI, site: "GCTCTTC", cut_top: 8, cut_bottom: 11, type_iis: true,
                  note: "Leaves a three-base overhang, so it scars less."),
        BstXI: new(name: :BstXI, site: "CCANNNNNNTGG", cut_top: 8, cut_bottom: 4)
      }.freeze

      # :call-seq:
      #   Enzyme[name] -> enzyme
      #
      # Looks an enzyme up by name, case-insensitively. Raises
      # UnknownComponentError when the enzyme is not in the registry, because a
      # silent miss would let a digest look clean when it is not.
      def self.[](name)
        key = REGISTRY.keys.find { |candidate| candidate.to_s.casecmp?(name.to_s) }
        return REGISTRY.fetch(key) if key

        raise UnknownComponentError, "unknown restriction enzyme #{name.inspect}"
      end

      # Every registered enzyme.
      def self.all = REGISTRY.values

      # The Type IIS enzymes, the ones Golden Gate assembly can use.
      def self.type_iis = all.select(&:type_iis?)

      # :call-seq:
      #   matches?(text, position) -> boolean
      #
      # Whether the recognition site sits at +position+ in +text+, reading the
      # plus strand and honouring IUPAC codes.
      def matches?(text, position)
        @site.chars.each_with_index.all? do |code, index|
          base = text[position + index]
          base && Design::Nuclease::IUPAC.fetch(code, [code]).include?(base)
        end
      end
    end
  end
end
