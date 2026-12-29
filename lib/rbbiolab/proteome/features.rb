# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "json"
require_relative "../errors"
require_relative "../evidence"
require_relative "../proteome"

module RbBioLab
  module Proteome
    # What a protein is made of, read from the user's own UniProt download:
    # domains, the modifications UniProt records, sequence variants, and the
    # isoforms a gene produces.
    #
    # The isoform list is the part that matters most for an edit. An exon that
    # is in one isoform and not another is an edit to one protein and not the
    # other, and a design built against the canonical sequence alone will say
    # nothing about that.
    #
    #   entry = RbBioLab::Proteome::Features.read_json("P68871.json")
    #   entry.domains.first.label
    #   entry.isoforms.length
    #
    # UniProt is CC BY 4.0, so the attribution travels with every claim this
    # makes. The reader takes the JSON of one entry as UniProt's REST API
    # returns it, and the tab-separated export for a list of entries — both
    # downloaded by the user, because no database ships here.
    module Features
      # The feature kinds this reader keeps, mapped to what they mean for a
      # design. UniProt records many more; these are the ones an edit touches.
      KINDS = {
        "Domain" => :domain, "Region" => :region, "Motif" => :motif,
        "Active site" => :active_site, "Binding site" => :binding_site,
        "Modified residue" => :modification, "Glycosylation" => :modification,
        "Lipidation" => :modification, "Disulfide bond" => :disulfide,
        "Natural variant" => :variant, "Signal" => :signal,
        "Transmembrane" => :transmembrane, "Propeptide" => :propeptide
      }.freeze

      # Said wherever an isoform list appears.
      ISOFORM_WARNING =
        "An edit lands in one isoform and not another. The positions here are numbered in " \
        "the canonical sequence, and a residue that is canonical position 120 may be a " \
        "different residue, or absent, in an isoform the target cells actually express. " \
        "Check which isoform your cells make before reading a position as a consequence."

      # One feature of a protein.
      Feature = Struct.new(:kind, :category, :start, :stop, :description, :evidence,
                           keyword_init: true) do
        # Length of the feature in residues.
        def length = stop - start + 1

        # The feature as a person reads it: 1-based and inclusive.
        def locus = start == stop ? start.to_s : "#{start}-#{stop}"

        # A label for a table.
        def label = "#{kind} #{locus}#{": #{description}" if description}"

        # Hash form for reports, the command line and the windows.
        def to_h
          { kind: kind, category: category, start: start, stop: stop,
            description: description, evidence: evidence }.compact
        end
      end

      # One isoform of a protein.
      Isoform = Struct.new(:id, :name, :note, :canonical, keyword_init: true) do
        # True for the sequence the positions are numbered in.
        def canonical? = !!canonical

        # Hash form for reports and windows.
        def to_h = { id: id, name: name, note: note, canonical: canonical? }.compact
      end

      # One protein entry.
      Entry = Struct.new(:accession, :name, :gene, :organism, :residues, :features,
                         :isoforms, :source, keyword_init: true) do
        # Length of the canonical sequence in residues. The Struct member is
        # +residues+ because a member called +length+ overrides Struct#length.
        def length = residues

        # The features of one category, e.g. +:domain+.
        def of(category) = features.select { |feature| feature.category == category.to_sym }

        # The domains, which is the commonest question asked of an entry.
        def domains = of(:domain)

        # The modification sites UniProt itself records.
        def modifications = of(:modification)

        # The sequence variants UniProt records.
        def variants = of(:variant)

        # The features covering a residue, 1-based.
        def at(position)
          features.select { |feature| position.between?(feature.start, feature.stop) }
        end

        # What can be said about this entry, with its evidence level. UniProt's
        # own annotations are curated from published work, which is not the
        # same as measured here and is said so.
        def claims
          [Evidence.claim("#{accession} (#{gene || name}): #{features.length} feature(s) and " \
                          "#{isoforms.length} isoform(s) annotated", :published_once,
                          source: source || "UniProt, CC BY 4.0", biosample: organism)]
        end

        # Hash form for reports, +--json+ and the windows.
        def to_h
          { accession: accession, name: name, gene: gene, organism: organism, length: residues,
            features: features.map(&:to_h), isoforms: isoforms.map(&:to_h),
            source: source }.compact
        end
      end

      module_function

      # :call-seq:
      #   Features.read_json(path) -> Entry
      #
      # One entry from the JSON UniProt's REST API returns.
      def read_json(path)
        data = JSON.parse(File.read(path.to_s))
        raise FormatError, "not a UniProt entry: no primaryAccession" unless data["primaryAccession"]

        Entry.new(accession: data["primaryAccession"], name: recommended_name(data),
                  gene: data.dig("genes", 0, "geneName", "value"),
                  organism: data.dig("organism", "scientificName"),
                  residues: data.dig("sequence", "length"),
                  features: features_of(data), isoforms: isoforms_of(data),
                  source: "UniProt #{data["primaryAccession"]}, CC BY 4.0")
      end

      # :call-seq:
      #   Features.read_table(path) -> array of Entry
      #
      # Entries from UniProt's tab-separated export. The export carries no
      # feature positions unless the user asked for those columns, so an entry
      # read this way holds what the file holds and says so by having no
      # features rather than by inventing any.
      def read_table(path)
        rows = File.readlines(path.to_s).map { |line| line.chomp.split("\t") }
        raise FormatError, "the export has no header row" if rows.empty?

        header = rows.shift.map { |cell| cell.strip.downcase }
        rows.reject { |row| row.compact.empty? }.map do |row|
          fields = header.zip(row).to_h
          Entry.new(accession: fields["entry"] || fields["accession"],
                    name: fields["protein names"], gene: gene_of(fields),
                    organism: fields["organism"], residues: fields["length"]&.to_i,
                    features: [], isoforms: [],
                    source: "UniProt export #{File.basename(path.to_s)}, CC BY 4.0")
        end
      end

      # The recommended name, or the first submitted one.
      def recommended_name(data)
        data.dig("proteinDescription", "recommendedName", "fullName", "value") ||
          data.dig("proteinDescription", "submissionNames", 0, "fullName", "value")
      end

      # The gene name, whichever column the export used for it.
      def gene_of(fields)
        (fields["gene names"] || fields["gene names (primary)"] || "").to_s.split(/\s+/).first
      end

      # The features of an entry, keeping the kinds a design touches.
      def features_of(data)
        Array(data["features"]).filter_map do |feature|
          category = KINDS[feature["type"]]
          next if category.nil?

          start = feature.dig("location", "start", "value")
          stop = feature.dig("location", "end", "value") || start
          next if start.nil?

          Feature.new(kind: feature["type"], category: category, start: start, stop: stop,
                      description: feature["description"],
                      evidence: Array(feature["evidences"]).map { |item| item["evidenceCode"] }
                                                           .uniq.join(", "))
        end
      end

      # The isoforms an entry lists, canonical first.
      def isoforms_of(data)
        comments = Array(data["comments"]).select { |item| item["commentType"] == "ALTERNATIVE PRODUCTS" }
        comments.flat_map { |comment| Array(comment["isoforms"]) }.map do |isoform|
          Isoform.new(id: Array(isoform["isoformIds"]).first,
                      name: isoform.dig("name", "value"),
                      note: Array(isoform["isoformSequenceStatus"]).first ||
                            isoform["isoformSequenceStatus"],
                      canonical: isoform["isoformSequenceStatus"] == "Displayed")
        end
      end

      private_class_method :recommended_name, :gene_of, :features_of, :isoforms_of
    end
  end
end
