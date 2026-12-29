# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../errors"
require_relative "../evidence"
require_relative "../proteome"

module RbBioLab
  module Proteome
    # What a protein binds, associates with, or sits in a complex with, read
    # from the user's own STRING, BioGRID or CORUM download.
    #
    # These three are not the same kind of statement, and printing them in one
    # table without saying so is how an association becomes a binding partner
    # in someone's figure legend. STRING scores an **association**, much of it
    # inferred from co-expression, text mining and transferred orthology.
    # BioGRID curates **experiments**, each with the method it used. CORUM
    # lists **complexes that were characterised as complexes**. So the reader
    # keeps the kind, the method and the evidence level on every edge.
    #
    #   edges = RbBioLab::Proteome::Interactions.read_string("links.txt")
    #   edges.first.inferred?   # => true for a text-mining-only edge
    #
    module Interactions
      # The STRING channels, and whether an edge from that channel alone is a
      # measurement of anything. The names are the column names of STRING's own
      # detailed links file.
      CHANNELS = {
        neighborhood: { label: "genomic neighbourhood", evidence: :inferred },
        fusion: { label: "gene fusion", evidence: :inferred },
        cooccurence: { label: "phylogenetic co-occurrence", evidence: :inferred },
        coexpression: { label: "co-expression", evidence: :inferred },
        experimental: { label: "experimental evidence", evidence: :published_once },
        database: { label: "curated in a database", evidence: :replicated },
        textmining: { label: "text mining", evidence: :inferred }
      }.freeze

      # Said wherever a STRING score appears.
      SCORE_IS_NOT_BINDING =
        "A STRING score is a confidence in a functional association, not a measurement of " \
        "binding. Much of it is inferred — from co-expression, from text mining, from " \
        "orthology — and an edge supported only by those channels means the two proteins " \
        "have been mentioned together, not that they touch."

      # Said wherever a complex is reported.
      COMPLEX_IS_A_SNAPSHOT =
        "A characterised complex is a composition reported in the cells it was purified " \
        "from. Subunit composition differs between cell types and conditions; take the list " \
        "as what to look for, not as what is present in yours."

      # One edge between two proteins.
      Edge = Struct.new(:from, :to, :kind, :score, :channels, :method_used, :evidence,
                        :source, keyword_init: true) do
        # True when nothing but inferred channels support this edge.
        def inferred? = evidence.to_sym == :inferred

        # The edge as a claim carrying its evidence level.
        def claim
          Evidence.claim("#{from} — #{to}: #{kind}#{", score #{score}" if score}" \
                         "#{", by #{method_used}" if method_used}",
                         evidence, source: source)
        end

        # Hash form for reports, the command line and the windows.
        def to_h
          { from: from, to: to, kind: kind, score: score, channels: channels,
            method: method_used, evidence: evidence, source: source }.compact
        end
      end

      # One characterised complex.
      Complex = Struct.new(:id, :name, :subunits, :organism, :source, keyword_init: true) do
        # Hash form for reports and windows.
        def to_h
          { id: id, name: name, subunits: subunits, organism: organism, source: source }.compact
        end

        # The complex as one line.
        def to_s = "#{name} (#{id}): #{Array(subunits).join(", ")}"
      end

      module_function

      # :call-seq:
      #   Interactions.read_string(path, minimum: 0.4) -> array of Edge
      #
      # STRING's detailed links file: a header naming the channels, then one
      # row per edge with a score per channel and a combined score, all of them
      # as integers out of 1000. Edges below +minimum+ are dropped, and the
      # channels that supported each edge are kept so that an association
      # inferred from text mining alone can be told apart from one with
      # experiments behind it.
      def read_string(path, minimum: 0.4)
        rows = File.readlines(path.to_s).map { |line| line.strip.split(/\s+/) }
        header = rows.shift.map { |cell| cell.downcase.to_sym }
        rows.filter_map do |row|
          fields = header.zip(row).to_h
          score = Integer(fields[:combined_score]) / 1_000.0
          next if score < minimum

          supported = supporting_channels(fields)
          Edge.new(from: fields[:protein1], to: fields[:protein2], kind: "functional association",
                   score: score.round(3), channels: supported.map(&:to_s),
                   evidence: channel_evidence(supported),
                   source: "STRING #{File.basename(path.to_s)}, CC BY 4.0")
        end
      end

      # :call-seq:
      #   Interactions.read_biogrid(path) -> array of Edge
      #
      # BioGRID's tab-separated export, keyed by its own column names. Each row
      # is an experiment, so the method is kept and the evidence level is a
      # published measurement rather than an inference.
      def read_biogrid(path)
        rows = File.readlines(path.to_s).map { |line| line.chomp.split("\t") }
        raise FormatError, "the export has no header row" if rows.empty?

        header = rows.shift.map { |cell| cell.strip.sub(/\A#/, "").downcase }
        rows.reject { |row| row.compact.empty? }.map do |row|
          fields = header.zip(row).to_h
          Edge.new(from: official(fields, "a"), to: official(fields, "b"),
                   kind: fields["experimental system type"] || "interaction",
                   method_used: fields["experimental system"], channels: [],
                   evidence: :published_once,
                   source: "BioGRID #{File.basename(path.to_s)}, MIT; " \
                           "cite the contributing authors")
        end
      end

      # :call-seq:
      #   Interactions.read_corum(path) -> array of Complex
      #
      # CORUM's tab-separated export: one row per characterised complex, with
      # its subunits in one cell separated by semicolons.
      def read_corum(path)
        rows = File.readlines(path.to_s).map { |line| line.chomp.split("\t") }
        raise FormatError, "the export has no header row" if rows.empty?

        header = rows.shift.map { |cell| cell.strip.downcase }
        rows.reject { |row| row.compact.empty? }.map do |row|
          fields = header.zip(row).to_h
          Complex.new(id: fields["complexid"] || fields["complex id"],
                      name: fields["complexname"] || fields["complex name"],
                      subunits: (fields["subunits(uniprot ids)"] ||
                                 fields["subunits uniprot id"] || "").split(/[;,]/).map(&:strip),
                      organism: fields["organism"],
                      source: "CORUM #{File.basename(path.to_s)}, CC BY 4.0")
        end
      end

      # The edges touching one protein.
      def touching(edges, protein)
        Array(edges).select { |edge| [edge.from, edge.to].include?(protein.to_s) }
      end

      # The complexes one protein is a subunit of.
      def complexes_with(complexes, protein)
        Array(complexes).select { |item| Array(item.subunits).include?(protein.to_s) }
      end

      # What has to be said with any answer built from these files.
      def notes(edges: [], complexes: [])
        notes = []
        notes << SCORE_IS_NOT_BINDING if Array(edges).any?(&:score)
        notes << COMPLEX_IS_A_SNAPSHOT unless Array(complexes).empty?
        inferred = Array(edges).select(&:inferred?)
        unless inferred.empty?
          notes << "#{inferred.length} of #{Array(edges).length} edge(s) rest on inferred " \
                   "channels alone: #{inferred.first(5).map { |edge| "#{edge.from}—#{edge.to}" }
                                               .join(", ")}."
        end
        notes << "No interaction database ships with this application; each of these files is " \
                 "your own download under the source's licence."
        notes
      end

      # The channels that gave an edge any support at all.
      def supporting_channels(fields)
        CHANNELS.keys.select { |channel| fields[channel].to_i.positive? }
      end

      # The level an edge rests on: the strongest channel that supported it.
      def channel_evidence(supported)
        levels = supported.map { |channel| CHANNELS.dig(channel, :evidence) }
        return :inferred if levels.empty?

        levels.max_by { |name| Evidence.level(name).rank }
      end

      # BioGRID names each partner in several columns; the official symbol is
      # the one a person recognises.
      def official(fields, side)
        fields["official symbol interactor #{side}"] ||
          fields["systematic name interactor #{side}"] ||
          fields["biogrid id interactor #{side}"]
      end

      private_class_method :supporting_channels, :channel_evidence, :official
    end
  end
end
