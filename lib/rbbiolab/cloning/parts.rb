# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../errors"
require_relative "../sequence"
require_relative "../io/genbank"
require_relative "../cloning"

module RbBioLab
  module Cloning
    # The catalogue of construct parts — promoters, markers, terminators,
    # recombinase sites — and the store the user keeps their sequences in.
    #
    #   part = RbBioLab::Cloning::Parts[:EF1a]
    #   part.length_hint       # => 1179
    #   part.sequence          # raises until the sequence is supplied
    #   Parts.load(:EF1a, path: "parts/EF1a.gb")
    #
    # **No part sequence ships with RbBioLab AI.** The catalogue records what a
    # part is, how long it should be, where it comes from and what its licence
    # says; the bases come from the file the user supplies, from their own
    # vector or from a repository such as Addgene. A promoter written from
    # memory would look right and be wrong, and a construct built on it would
    # fail at the bench, so the registry refuses to guess.
    #
    # A supplied sequence is checked against the catalogue's length hint, and a
    # mismatch is reported rather than accepted silently.
    module Parts
      # One catalogued part.
      Part = Struct.new(:name, :kind, :label, :length_hint, :source, :licence, :note,
                        keyword_init: true) do
        # True when a sequence has been supplied for this part.
        def loaded? = !Parts.store.key?(name).nil? && Parts.store.key?(name)

        # The part's bases. Raises UnknownComponentError until they are loaded.
        def sequence
          Parts.store.fetch(name) do
            raise UnknownComponentError,
                  "no sequence loaded for #{name}: supply it with Parts.load(#{name.inspect}, " \
                  "path:) — RbBioLab AI ships no part sequences"
          end
        end
      end

      # How far a supplied sequence may be from the catalogued length before it
      # is reported as the wrong part.
      LENGTH_TOLERANCE = 0.1

      # The catalogue. Lengths are the ones the cited vector or publication
      # uses; a part cloned from somewhere else may differ a little, which is
      # what LENGTH_TOLERANCE allows for.
      CATALOGUE = {
        U6: Part.new(name: :U6, kind: "promoter", label: "Human U6 promoter",
                     length_hint: 241, source: "Addgene #52961 (lentiCRISPR v2)",
                     licence: "Addgene material transfer terms apply to the plasmid",
                     note: "Pol III; transcription starts at the last G, so a spacer " \
                           "that does not start with G loses efficiency."),
        H1: Part.new(name: :H1, kind: "promoter", label: "Human H1 promoter",
                     length_hint: 230, source: "Addgene #41824",
                     licence: "Addgene material transfer terms apply to the plasmid",
                     note: "Weaker than U6 and shorter, which helps in an AAV."),
        CMV: Part.new(name: :CMV, kind: "promoter", label: "CMV immediate-early promoter",
                      length_hint: 589, source: "Addgene #19319 (pcDNA3 lineage)",
                      licence: "Addgene material transfer terms apply to the plasmid",
                      note: "Strong and ubiquitous, but silenced in many primary cells."),
        EF1a: Part.new(name: :EF1a, kind: "promoter", label: "Human EF-1α promoter",
                       length_hint: 1_179, source: "Addgene #11154",
                       licence: "Addgene material transfer terms apply to the plasmid",
                       note: "Resists silencing; the 212 bp EFS core fits an AAV."),
        EFS: Part.new(name: :EFS, kind: "promoter", label: "EF-1α core promoter (EFS)",
                      length_hint: 212, source: "Addgene #52961",
                      licence: "Addgene material transfer terms apply to the plasmid",
                      note: "The intron-less core, used when space is tight."),
        CAG: Part.new(name: :CAG, kind: "promoter", label: "CAG hybrid promoter",
                      length_hint: 1_733, source: "Addgene #11160",
                      licence: "Addgene material transfer terms apply to the plasmid",
                      note: "Very strong in most tissues; too large for a tight AAV."),
        PuroR: Part.new(name: :PuroR, kind: "CDS", label: "Puromycin N-acetyltransferase",
                        length_hint: 600, source: "Addgene #17487",
                        licence: "Addgene material transfer terms apply to the plasmid",
                        note: "Select at 1–2 µg/ml; kills untransduced cells in 48 h."),
        NeoR: Part.new(name: :NeoR, kind: "CDS", label: "Neomycin phosphotransferase II",
                       length_hint: 795, source: "Addgene #17392",
                       licence: "Addgene material transfer terms apply to the plasmid",
                       note: "G418 selection; slower than puromycin."),
        BlastR: Part.new(name: :BlastR, kind: "CDS", label: "Blasticidin S deaminase",
                         length_hint: 399, source: "Addgene #26777",
                         licence: "Addgene material transfer terms apply to the plasmid",
                         note: "The shortest common marker, which matters in an AAV."),
        EGFP: Part.new(name: :EGFP, kind: "CDS", label: "Enhanced green fluorescent protein",
                       length_hint: 720, source: "Addgene #54762",
                       licence: "Clontech/Takara terms apply to EGFP",
                       note: "Sortable, but it takes space and can be immunogenic in vivo."),
        T2A: Part.new(name: :T2A, kind: "CDS", label: "T2A self-cleaving peptide",
                      length_hint: 54, source: "Szymczak et al. 2004, Nat Biotechnol 22:589",
                      licence: "sequence published in the literature",
                      note: "Keeps a marker in frame with the gene before it; add a " \
                            "GSG linker in front to help it cleave."),
        WPRE: Part.new(name: :WPRE, kind: "regulatory",
                       label: "Woodchuck hepatitis post-transcriptional element",
                       length_hint: 593, source: "Addgene #12252",
                       licence: "Addgene material transfer terms apply to the plasmid",
                       note: "Raises expression severalfold; the mutated WPRE3 is " \
                             "shorter and avoids the X protein reading frame."),
        bGH_polyA: Part.new(name: :bGH_polyA, kind: "polyA_signal",
                            label: "Bovine growth hormone polyadenylation signal",
                            length_hint: 225, source: "Addgene #19319",
                            licence: "Addgene material transfer terms apply to the plasmid",
                            note: "The usual choice after a CMV or EF-1α cassette."),
        SV40_polyA: Part.new(name: :SV40_polyA, kind: "polyA_signal",
                             label: "SV40 late polyadenylation signal",
                             length_hint: 135, source: "Addgene #11154",
                             licence: "Addgene material transfer terms apply to the plasmid",
                             note: "Shorter than bGH, which helps in an AAV."),
        loxP: Part.new(name: :loxP, kind: "protein_bind", label: "loxP site",
                       length_hint: 34, source: "Sternberg and Hamilton 1981, J Mol Biol 150:467",
                       licence: "sequence published in the literature",
                       note: "Two in the same orientation excise what lies between them."),
        FRT: Part.new(name: :FRT, kind: "protein_bind", label: "FRT site",
                      length_hint: 34, source: "Senecoff et al. 1985, PNAS 82:7270",
                      licence: "sequence published in the literature",
                      note: "The Flp counterpart of loxP.")
      }.freeze

      module_function

      # The sequences supplied so far, by part name.
      def store = (@store ||= {})

      # :call-seq:
      #   Parts[name] -> part
      #
      # A catalogued part. Raises UnknownComponentError for a name the
      # catalogue does not hold.
      def [](name)
        CATALOGUE.fetch(name.to_sym) do
          raise UnknownComponentError, "unknown part #{name.inspect}"
        end
      end

      # Every catalogued part.
      def all = CATALOGUE.values

      # The catalogued parts of one kind, e.g. +"promoter"+.
      def of_kind(kind) = all.select { |part| part.kind == kind }

      # :call-seq:
      #   Parts.load(name, path: nil, sequence: nil) -> part
      #
      # Supplies a part's bases, from a GenBank or FASTA file or as a sequence.
      # The length is checked against the catalogue and a mismatch raises,
      # because a part of the wrong length is a different part.
      def load(name, path: nil, sequence: nil)
        part = self[name]
        bases = sequence || read(path)
        check_length(part, bases)
        store[part.name] = bases.is_a?(Sequence) ? bases : Sequence.new(bases)
        part
      end

      # Forgets a loaded sequence, which the tests and a project switch need.
      def forget(name) = store.delete(self[name].name)

      # Forgets every loaded sequence.
      def forget_all = store.clear

      # Reads a part's sequence from a GenBank or FASTA file.
      def read(path)
        raise ArgumentError, "give path: or sequence:" if path.nil?

        return IO::Genbank.read(path).sequence if File.extname(path) =~ /\.gbk?\z|\.genbank\z/

        IO::Fasta.read(path).first or raise FormatError, "no records in #{path}"
      end

      # Raises when a supplied sequence is too far from the catalogued length.
      def check_length(part, bases)
        length = bases.to_s.length
        slack = (part.length_hint * LENGTH_TOLERANCE).ceil
        return if (length - part.length_hint).abs <= slack

        raise FormatError,
              "#{part.name} should be about #{part.length_hint} bases but the sequence is " \
              "#{length}; check that this is the right part"
      end

      # :call-seq:
      #   Parts.attribution(names) -> array
      #
      # The source and licence line of each named part, for the report that
      # goes out with a construct.
      def attribution(names)
        names.map { |name| self[name] }.map do |part|
          "#{part.label} — #{part.source}; #{part.licence}."
        end
      end
    end
  end
end
