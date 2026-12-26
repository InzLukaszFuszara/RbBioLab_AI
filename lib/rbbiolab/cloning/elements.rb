# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../sequence"
require_relative "../io/genbank"
require_relative "../cloning"

module RbBioLab
  module Cloning
    # Recognisable short elements of a construct, and the annotation pass that
    # finds them on a map.
    #
    #   RbBioLab::Cloning::Elements.annotate(plasmid).map(&:name)
    #   # => ["T7 promoter", "Kozak sequence", "polyA signal"]
    #
    # Only elements with a short, unambiguous signature are here: promoters,
    # priming sites, recombinase sites and processing signals that are defined
    # by their sequence. Long elements such as a WPRE, an AAV ITR or a
    # tissue-specific promoter are defined by much more than a motif, and
    # RbBioLab AI annotates those from the features of the GenBank record they
    # came with rather than guessing them from a few bases.
    module Elements
      # One recognisable element.
      Element = Struct.new(:name, :kind, :motif, :strandless, :note, keyword_init: true) do
        # Length of the signature in bases.
        def length = motif.length

        # True when the element reads the same whichever strand it is on, so it
        # is reported once rather than twice.
        def strandless? = !!strandless
      end

      # The signatures RbBioLab AI looks for.
      LIBRARY = [
        Element.new(name: "T7 promoter", kind: "promoter", motif: "TAATACGACTCACTATAG",
                    note: "Transcription starts at the last G."),
        Element.new(name: "SP6 promoter", kind: "promoter", motif: "ATTTAGGTGACACTATAG"),
        Element.new(name: "T3 promoter", kind: "promoter", motif: "AATTAACCCTCACTAAAG"),
        Element.new(name: "lac operator", kind: "protein_bind", motif: "GGAATTGTGAGCGGATAACAATT"),
        Element.new(name: "CAP binding site", kind: "protein_bind", motif: "GTGAGTTAGCTCACTCATTAGG"),
        Element.new(name: "M13 forward priming site", kind: "primer_bind",
                    motif: "GTAAAACGACGGCCAGT"),
        Element.new(name: "M13 reverse priming site", kind: "primer_bind",
                    motif: "CAGGAAACAGCTATGAC"),
        Element.new(name: "T7 terminator", kind: "terminator",
                    motif: "CTAGCATAACCCCTTGGGGCCTCTAAACGGGTCTTGAGGGGTTTTTTG"),
        Element.new(name: "loxP site", kind: "protein_bind", strandless: true,
                    motif: "ATAACTTCGTATAATGTATGCTATACGAAGTTAT",
                    note: "Cre recombines two of these; their relative orientation " \
                          "decides whether the intervening DNA is excised or inverted."),
        Element.new(name: "FRT site", kind: "protein_bind", strandless: true,
                    motif: "GAAGTTCCTATTCTCTAGAAAGTATAGGAACTTC"),
        Element.new(name: "Kozak sequence", kind: "regulatory", motif: "GCCACCATGG",
                    note: "A purine at -3 and a G at +4 matter most."),
        Element.new(name: "polyA signal", kind: "polyA_signal", motif: "AATAAA",
                    note: "Six bases only, so a hit outside a 3' untranslated region " \
                          "is probably chance."),
        Element.new(name: "TATA box", kind: "regulatory", motif: "TATAAA",
                    note: "Six bases only; read it together with the promoter around it."),
        Element.new(name: "U6 transcription start", kind: "regulatory", motif: "CTTGTGGAAAGGACGAAACACCG",
                    note: "The 3' end of the human U6 promoter; a spacer follows the final G."),
        Element.new(name: "sgRNA scaffold", kind: "misc_RNA",
                    motif: "GTTTTAGAGCTAGAAATAGCAAGTTAAAATAAGGCTAGTCCG",
                    note: "The Streptococcus pyogenes scaffold, with the tetraloop " \
                          "extension used in most vectors.")
      ].freeze

      # The shortest signature that is still worth reporting without context.
      SHORT_MOTIF = 8

      module_function

      # :call-seq:
      #   annotate(target, library: LIBRARY) -> array
      #
      # Finds every signature in +target+, which may be a Plasmid, a Sequence
      # or a String, and returns them as GenBank features in map order. A
      # circular construct is searched across its origin too.
      def annotate(target, library: LIBRARY)
        text = text_of(target)
        search = circular?(target) ? text + text[0, [longest(library) - 1, 0].max].to_s : text
        library.flat_map { |element| hits_for(element, search, text.length) }
               .sort_by { |feature| [feature.start, feature.kind] }
      end

      # Whether a signature is short enough that a hit may be chance.
      def chance_hit?(element) = element.length < SHORT_MOTIF

      # The hits of one element, on both strands unless the element reads the
      # same on both.
      def hits_for(element, search, limit)
        forward = positions(search, element.motif, limit).map do |position|
          feature_for(element, position, :plus)
        end
        return forward if element.strandless?

        reverse = Sequence.new(element.motif).reverse_complement.to_s
        return forward if reverse == element.motif

        forward + positions(search, reverse, limit).map do |position|
          feature_for(element, position, :minus)
        end
      end

      # Every start position of +motif+ in +search+ that begins before +limit+.
      def positions(search, motif, limit)
        found = []
        position = 0
        while (hit = search.index(motif, position))
          break if hit >= limit

          found << hit
          position = hit + 1
        end
        found
      end

      # One hit as a GenBank feature.
      def feature_for(element, position, strand)
        qualifiers = { "label" => element.name }
        qualifiers["note"] = element.note if element.note
        if chance_hit?(element)
          qualifiers["note"] = [qualifiers["note"], "short signature, may be chance"]
                               .compact.join("; ")
        end
        IO::Genbank::Feature.new(kind: element.kind, start: position,
                                 stop: position + element.length, strand: strand,
                                 qualifiers: qualifiers)
      end

      # The sequence of a Plasmid, Sequence or String as a String.
      def text_of(target)
        return target.to_s unless target.respond_to?(:sequence)

        target.sequence.to_s
      end

      # Whether the target is a circular construct.
      def circular?(target) = target.respond_to?(:circular?) && target.circular?

      # Length of the longest signature in +library+.
      def longest(library) = library.map(&:length).max.to_i
    end
  end
end
