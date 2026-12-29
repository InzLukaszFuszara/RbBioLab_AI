# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "form"
require_relative "result"

module RbBioLab
  module Gui
    # The windows of the proteome reference layer, added in v2.5.0: which
    # source provides which kind of data and on what terms, what a protein is
    # made of, how much of it there is, and what it associates with.
    #
    # What these windows hold to:
    #
    # * **The terms are shown before the fetch.** The sources window lists every
    #   source for a kind of data with its licence, and names the restricted
    #   ones as restricted. Nothing in the application downloads a restricted
    #   dataset for the user or puts one inside an export.
    # * **A score is labelled as what it is.** A STRING score is a confidence in
    #   a functional association, much of it inferred, and the window says so
    #   rather than printing it beside a curated interaction as though the two
    #   were the same statement.
    # * **An abundance is a measurement in one tissue**, carried with the
    #   reading, and a protein missing from a file is reported as not measured
    #   rather than as absent.
    # * **The isoform warning travels with every entry.** An edit lands in one
    #   isoform and not another, and a position read off the canonical sequence
    #   may be a different residue in the isoform the target cells express.
    module ProteomeWindows
      # What each command asks for, and whether it can run without it.
      ASKS = {
        proteome: { keys: %i[kind], required: [] },
        protein: { keys: %i[entry position], required: %i[entry] },
        abundance: { keys: %i[abundance localisation tissue protein top],
                     required: %i[abundance tissue] },
        partners: { keys: %i[associations interactions complexes protein minimum_score top],
                    required: [] }
      }.freeze

      module_function

      # Whether this module runs a command.
      def runs?(id) = ASKS.key?(id.to_sym)

      # What the window says is running while a command runs.
      def label(id)
        { proteome: "Proteome sources", protein: "Protein features",
          abundance: "Protein abundance", partners: "Interaction partners" }
          .fetch(id.to_sym, id.to_s.capitalize)
      end

      # A STRING links file or a BioGRID export can be large, so reading one is
      # work the window shows progress for. Nothing here goes to the network:
      # every file is the user's own download.
      def long?(id, _document) = %i[abundance partners].include?(id.to_sym)

      # The form a command's window shows, prefilled from what is open.
      def form(id, document)
        asks = ASKS.fetch(id.to_sym)
        form = Form.new(id.to_sym, asks[:keys], required: asks[:required])
        asks[:keys].each do |key|
          value = document[key]
          form.set(key, value) unless value.nil?
        end
        form
      end

      # Carries out a command with what the form holds.
      def run(id, document, values, _token = nil)
        send("run_#{id}", document, values)
      rescue SafetyRefusal => e
        Result.refusal("Refused: #{label(id)}", e.reasons)
      end

      # +proteome+: the sources, their terms, and which are restricted — shown
      # before anything is fetched, which is the only time it is useful.
      def run_proteome(_document, values)
        catalogue = Proteome::Catalogue
        kinds = values[:kind].to_s.empty? ? catalogue.kinds : [values[:kind].to_sym]
        rows = kinds.flat_map do |kind|
          catalogue.for(kind).map do |source|
            [kind.to_s, source.title, source.licence, source.restricted? ? "RESTRICTED" : "open"]
          end
        end
        Result.table("#{rows.length} source(s) for #{kinds.length} kind(s) of proteome data",
                     %w[KIND SOURCE LICENCE TERMS], rows,
                     notes: kinds.flat_map { |kind| catalogue.before_fetch(kind) }.uniq)
      end

      # +protein+: what a protein is made of, from the user's own UniProt file.
      def run_protein(_document, values)
        entry = entry_of(values)
        features = values[:position] ? entry.at(values[:position]) : entry.features
        rows = features.map do |feature|
          [feature.kind, feature.locus, feature.description.to_s, feature.evidence.to_s]
        end
        Result.table("#{entry.accession} — #{entry.gene || entry.name}, " \
                     "#{entry.length} residues, #{rows.length} feature(s)",
                     %w[FEATURE AT DESCRIPTION EVIDENCE], rows,
                     notes: entry.isoforms.map { |isoform| "isoform #{isoform.id} #{isoform.name}" } +
                            entry.claims.map(&:to_s) +
                            [Proteome::Features::ISOFORM_WARNING])
      end

      # +abundance+: how much protein there is in one tissue, and where in the
      # cell it was reported to sit.
      def run_abundance(_document, values)
        table = Proteome::Abundance.read_paxdb(values[:abundance], tissue: values[:tissue])
        readings = if values[:protein].to_s.empty?
                     table.ranked
                   else
                     [table.for(values[:protein])].compact
                   end
        rows = readings.first(values[:top] || 20).map do |reading|
          [reading.protein, format("%.2f", reading.ppm), reading.tissue, reading.evidence.to_s]
        end
        Result.table(abundance_title(values, table, readings),
                     %w[PROTEIN PPM TISSUE EVIDENCE], rows,
                     notes: localisations(values) + table.notes)
      end

      # The title of an abundance answer, which has to say when the protein the
      # user asked about was simply not in the file.
      def abundance_title(values, table, readings)
        if readings.empty? && !values[:protein].to_s.empty?
          return "#{values[:protein]} was not measured in #{table.tissue} in this file"
        end

        "#{readings.length} protein(s) in #{table.tissue}"
      end

      # +partners+: what a protein associates with, and what it sits in.
      def run_partners(_document, values)
        edges = partner_edges(values)
        complexes = partner_complexes(values)
        rows = edges.first(values[:top] || 20).map do |edge|
          [edge.from, edge.to, edge.kind, edge.score ? format("%.3f", edge.score) : "—",
           edge.method_used || edge.channels.join("+"), edge.evidence.to_s]
        end
        Result.table("#{edges.length} edge(s) and #{complexes.length} complex(es)",
                     %w[FROM TO KIND SCORE SUPPORT EVIDENCE], rows,
                     notes: complexes.map { |complex| "complex: #{complex}" } +
                            edges.first(10).map { |edge| edge.claim.to_s } +
                            Proteome::Interactions.notes(edges: edges, complexes: complexes))
      end

      # The entry the form names, JSON or tab-separated export.
      def entry_of(values)
        path = values[:entry]
        raise Error, "give a UniProt entry you downloaded" if path.to_s.empty?

        return Proteome::Features.read_json(path) if File.extname(path) == ".json"

        found = Proteome::Features.read_table(path).first
        raise FormatError, "the export holds no entries" if found.nil?

        found
      end

      # The localisations the form names, as notes beside the abundance.
      def localisations(values)
        return [] if values[:localisation].to_s.empty?

        Proteome::Abundance.read_atlas_locations(values[:localisation])
                           .first(10).map { |place| "localisation: #{place}" }
      end

      # The edges the form's files hold, filtered to the protein when one was
      # named.
      def partner_edges(values)
        edges = []
        if values[:associations]
          edges.concat(Proteome::Interactions.read_string(
                         values[:associations], minimum: values[:minimum_score] || 0.4
                       ))
        end
        edges.concat(Proteome::Interactions.read_biogrid(values[:interactions])) if
          values[:interactions]
        return edges if values[:protein].to_s.empty?

        Proteome::Interactions.touching(edges, values[:protein])
      end

      # The complexes the form's file holds.
      def partner_complexes(values)
        return [] if values[:complexes].to_s.empty?

        found = Proteome::Interactions.read_corum(values[:complexes])
        return found if values[:protein].to_s.empty?

        Proteome::Interactions.complexes_with(found, values[:protein])
      end
    end
  end
end
