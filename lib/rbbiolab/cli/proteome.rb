# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

module RbBioLab
  class CLI
    # The commands of the proteome reference layer, added in v2.5.0:
    # +proteome+, +protein+, +abundance+ and +partners+.
    #
    # Every one of them reads a file the user fetched themselves. +proteome+
    # exists so that the terms are read **before** the fetch: it answers which
    # source provides a kind of data and what its licence says, and names the
    # restricted ones first.
    module Proteome
      private

      # +proteome+: which source provides which kind of proteome data, and on
      # what terms.
      def command_proteome(options)
        catalogue = RbBioLab::Proteome::Catalogue
        kinds = options[:kind] ? [options[:kind].to_sym] : catalogue.kinds
        return @out.puts(JSON.pretty_generate(proteome_hash(kinds))) if options[:json]

        kinds.each do |kind|
          @out.puts("#{kind}: #{catalogue.label(kind)}")
          catalogue.before_fetch(kind).each { |line| @out.puts("  #{line}") }
        end
      end

      # The catalogue as data, for --json.
      def proteome_hash(kinds)
        catalogue = RbBioLab::Proteome::Catalogue
        kinds.to_h do |kind|
          [kind, { label: catalogue.label(kind),
                   sources: catalogue.for(kind).map do |source|
                     { name: source.name, title: source.title, licence: source.licence,
                       restricted: source.restricted? }
                   end }]
        end
      end

      # +protein+: what a protein is made of, from the user's UniProt download.
      def command_protein(options)
        path = options[:entry] or raise Error, "give --entry, a UniProt entry you downloaded"
        entry = if File.extname(path) == ".json"
                  RbBioLab::Proteome::Features.read_json(path)
                else
                  RbBioLab::Proteome::Features.read_table(path).first
                end
        return @out.puts(JSON.pretty_generate(entry.to_h)) if options[:json]

        print_protein(entry, options)
      end

      # One entry, as the command line prints it.
      def print_protein(entry, options)
        @out.puts("#{entry.accession}  #{entry.gene || entry.name} " \
                  "(#{entry.organism}, #{entry.length} residues)")
        features = options[:position] ? entry.at(options[:position]) : entry.features
        features.each { |feature| @out.puts("  #{feature.label}") }
        entry.isoforms.each do |isoform|
          numbered = isoform.canonical? ? " (the sequence the positions are numbered in)" : nil
          @out.puts("ISOFORM     #{isoform.id} #{isoform.name}#{numbered}")
        end
        print_claims(entry.claims)
        @out.puts("WARNING     #{RbBioLab::Proteome::Features::ISOFORM_WARNING}")
      end

      # +abundance+: how much protein there is in one tissue.
      def command_abundance(options)
        path = options[:abundance] or raise Error, "give --abundance, a PaxDb file"
        tissue = options[:tissue] || options[:cell_type] or raise Error, "give --tissue"
        table = RbBioLab::Proteome::Abundance.read_paxdb(path, tissue: tissue)
        readings = options[:protein] ? [table.for(options[:protein])].compact : table.ranked
        return @out.puts(JSON.pretty_generate(readings.map(&:to_h))) if options[:json]

        print_abundance(table, readings, options)
      end

      # The abundance answer, as the command line prints it.
      def print_abundance(table, readings, options)
        if readings.empty? && options[:protein]
          @out.puts("#{options[:protein]} was not measured in #{table.tissue} in this file.")
        end
        readings.first(options[:top] || 20).each do |reading|
          @out.puts(format("%-24s %12.2f ppm  %s", reading.protein, reading.ppm, reading.tissue))
        end
        table.notes.each { |line| @out.puts("NOTE        #{line}") }
      end

      # +partners+: what a protein associates with, and what it sits in.
      def command_partners(options)
        edges = partner_edges(options)
        complexes = partner_complexes(options)
        return @out.puts(JSON.pretty_generate(partners_hash(edges, complexes))) if options[:json]

        print_partners(edges, complexes, options)
      end

      # The partners answer as data, for --json.
      def partners_hash(edges, complexes)
        { edges: edges.map(&:to_h), complexes: complexes.map(&:to_h) }
      end

      # The edges named by --links and --interactions, filtered to the protein
      # when one was named.
      def partner_edges(options)
        edges = []
        if options[:associations]
          edges.concat(RbBioLab::Proteome::Interactions.read_string(
                         options[:associations], minimum: options[:minimum_score] || 0.4
                       ))
        end
        if options[:interactions]
          edges.concat(RbBioLab::Proteome::Interactions.read_biogrid(options[:interactions]))
        end
        return edges if options[:protein].nil?

        RbBioLab::Proteome::Interactions.touching(edges, options[:protein])
      end

      # The complexes named by --complexes.
      def partner_complexes(options)
        return [] if options[:complexes].nil?

        found = RbBioLab::Proteome::Interactions.read_corum(options[:complexes])
        return found if options[:protein].nil?

        RbBioLab::Proteome::Interactions.complexes_with(found, options[:protein])
      end

      # The partners answer, as the command line prints it.
      def print_partners(edges, complexes, options)
        if edges.empty? && complexes.empty? && options[:associations].nil? &&
           options[:interactions].nil? && options[:complexes].nil?
          raise Error, "give --associations, --interactions or --complexes"
        end

        edges.first(options[:top] || 20).each do |edge|
          @out.puts(format("%-14s %-14s %-24s %s", edge.from, edge.to, edge.kind,
                           edge.method_used || edge.channels.join("+")))
        end
        complexes.each { |complex| @out.puts("COMPLEX     #{complex}") }
        print_claims(edges.first(10).map(&:claim))
        RbBioLab::Proteome::Interactions.notes(edges: edges, complexes: complexes)
                                        .each { |line| @out.puts("NOTE        #{line}") }
      end
    end
  end
end
