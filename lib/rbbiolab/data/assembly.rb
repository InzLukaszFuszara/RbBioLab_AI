# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../errors"

module RbBioLab
  module Data
    # Reference assemblies and their chromosome naming.
    #
    # A project mixes files that spell the same chromosome three ways — +chr11+
    # in a BED file, +11+ in a VCF, +NC_000011.10+ in a RefSeq record — and a
    # mismatch silently produces no results. Assembly#resolve maps any of them
    # onto the assembly's canonical name.
    #
    #   grch38 = RbBioLab::Data::Assembly[:GRCh38]
    #   grch38.resolve("chr11")   # => "11"
    #   grch38.length("11")       # => 135086622
    #
    class Assembly
      # [Symbol] registry key, e.g. +:GRCh38+.
      attr_reader :name
      # [String] human-readable title.
      attr_reader :title
      # [Hash{String=>Integer}] canonical chromosome name to length in bases.
      attr_reader :chromosomes
      # [String] where the assembly comes from.
      attr_reader :provider
      # [Boolean] whether the assembly is complete, telomere to telomere.
      attr_reader :complete

      # :call-seq:
      #   Assembly.new(name:, title:, chromosomes:, provider:, complete: false,
      #                aliases: {}) -> assembly
      #
      # Builds an immutable assembly description. Prefer Assembly.[] to look up
      # a registered assembly; this is for a project that ships its own.
      def initialize(name:, title:, chromosomes:, provider:, complete: false, aliases: {})
        @name = name.to_sym
        @title = title.freeze
        @chromosomes = chromosomes.freeze
        @provider = provider.freeze
        @complete = complete
        @aliases = aliases.freeze
        freeze
      end

      # True when the assembly is a complete, telomere-to-telomere sequence.
      def complete? = @complete

      # :call-seq:
      #   resolve(name) -> string
      #
      # The canonical chromosome name for any accepted spelling. Raises
      # UnknownComponentError when the name belongs to no chromosome of this
      # assembly, rather than returning a name that would silently match nothing.
      def resolve(name)
        text = name.to_s.strip
        candidate = @aliases[text] || text.sub(/\Achr/i, "")
        candidate = candidate.upcase if %w[x y mt m].include?(candidate.downcase)
        candidate = "MT" if %w[M MT].include?(candidate)
        return candidate if @chromosomes.key?(candidate)

        raise UnknownComponentError, "#{text.inspect} is not a chromosome of #{@name}"
      end

      # Length in bases of a chromosome, under any accepted spelling.
      def length(name) = @chromosomes.fetch(resolve(name))

      # True when the chromosome exists in this assembly under any spelling.
      def chromosome?(name)
        resolve(name)
        true
      rescue UnknownComponentError
        false
      end

      # Total length of the assembly in bases.
      def total_length = @chromosomes.values.sum

      # Chromosome lengths of the human nuclear genome and mitochondrion in
      # GRCh38.p14, from the Ensembl and RefSeq assembly reports.
      GRCH38_CHROMOSOMES = {
        "1" => 248_956_422, "2" => 242_193_529, "3" => 198_295_559, "4" => 190_214_555,
        "5" => 181_538_259, "6" => 170_805_979, "7" => 159_345_973, "8" => 145_138_636,
        "9" => 138_394_717, "10" => 133_797_422, "11" => 135_086_622, "12" => 133_275_309,
        "13" => 114_364_328, "14" => 107_043_718, "15" => 101_991_189, "16" => 90_338_345,
        "17" => 83_257_441, "18" => 80_373_285, "19" => 58_617_616, "20" => 64_444_167,
        "21" => 46_709_983, "22" => 50_818_468, "X" => 156_040_895, "Y" => 57_227_415,
        "MT" => 16_569
      }.freeze

      # Chromosome lengths of T2T-CHM13v2.0, the complete assembly.
      CHM13_CHROMOSOMES = {
        "1" => 248_387_328, "2" => 242_696_752, "3" => 201_105_948, "4" => 193_574_945,
        "5" => 182_045_439, "6" => 172_126_628, "7" => 160_567_428, "8" => 146_259_331,
        "9" => 150_617_247, "10" => 134_758_134, "11" => 135_127_769, "12" => 133_324_548,
        "13" => 113_566_686, "14" => 101_161_492, "15" => 99_753_195, "16" => 96_330_374,
        "17" => 84_276_897, "18" => 80_542_538, "19" => 61_707_364, "20" => 66_210_255,
        "21" => 45_090_682, "22" => 51_324_926, "X" => 154_259_566, "Y" => 62_460_029,
        "MT" => 16_569
      }.freeze

      # RefSeq accessions of the GRCh38 chromosomes, so a RefSeq record resolves.
      REFSEQ_ALIASES = (1..22).to_h { |n| ["NC_0000#{format("%02d", n)}", n.to_s] }
                              .merge("NC_000023" => "X", "NC_000024" => "Y", "NC_012920" => "MT")
                       .freeze

      # The registered assemblies.
      REGISTRY = {
        GRCh38: new(
          name: :GRCh38, title: "GRCh38.p14", chromosomes: GRCH38_CHROMOSOMES,
          provider: "Genome Reference Consortium / Ensembl / RefSeq",
          aliases: REFSEQ_ALIASES
        ),
        "T2T-CHM13": new(
          name: :"T2T-CHM13", title: "T2T-CHM13v2.0", chromosomes: CHM13_CHROMOSOMES,
          provider: "Telomere-to-Telomere consortium", complete: true
        )
      }.freeze

      class << self
        # :call-seq:
        #   Assembly[name] -> assembly
        #
        # Looks up a registered assembly, accepting the common spellings
        # +hg38+ and +chm13+.
        def [](name)
          key = SPELLINGS.fetch(name.to_s.downcase, name.to_s).to_sym
          REGISTRY.fetch(key) do
            raise UnknownComponentError, "unknown assembly #{name.inspect}; known: #{names.join(", ")}"
          end
        end

        # Every registered assembly.
        def all = REGISTRY.values

        # Names of every registered assembly.
        def names = REGISTRY.keys

        # The assembly used when a project names none.
        def default = self[:GRCh38]
      end

      # Spellings accepted by Assembly.[] besides the registry keys.
      SPELLINGS = {
        "hg38" => "GRCh38", "grch38" => "GRCh38",
        "chm13" => "T2T-CHM13", "t2t" => "T2T-CHM13", "t2t-chm13" => "T2T-CHM13"
      }.freeze
    end
  end
end
