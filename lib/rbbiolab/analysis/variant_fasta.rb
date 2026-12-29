# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "digest"
require_relative "../errors"
require_relative "../evidence"
require_relative "../codon_table"
require_relative "../analysis"

module RbBioLab
  module Analysis
    # The search database that contains the patient's own alleles and every
    # predicted edit product.
    #
    # A proteomics search identifies a spectrum by matching it against
    # sequences in a database. A peptide absent from the database cannot be
    # identified however clean its spectrum is, and the peptides spanning an
    # edit are exactly the ones a reference database does not hold. The result
    # is that the edited region comes back empty, and the emptiness reads as
    # "the protein was not there" when it means "the sequence was never
    # searched for".
    #
    #   entries = RbBioLab::Analysis::VariantFasta.build(
    #     reference: reference_entries,
    #     alleles: [{ name: "HBB allele 1", cds: edited_cds }]
    #   )
    #   RbBioLab::Analysis::VariantFasta.write(entries, "search/variants.fasta")
    #
    # The reference entries come from the user's own download. Nothing of
    # anyone's proteome ships with this application, and the database written
    # here holds the patient's own sequences, so it is the patient's data under
    # the same rule as their genome: it stays in the local project store.
    module VariantFasta
      # Said on every database this module writes.
      ABSENCE_FROM_THE_DATABASE =
        "A peptide that is not in the search database cannot be identified, however good its " \
        "spectrum is. Without the edited sequences here, the peptides spanning the edit come " \
        "back as nothing found — which reads as the protein not being there, and means that " \
        "the sequence was never searched for."

      # Said wherever the database holds a patient's own alleles.
      THE_DATABASE_IS_PATIENT_DATA =
        "This database holds the patient's own sequences, so it is their genetic data. It " \
        "stays in the local project store under the same rule as everything else of theirs: " \
        "nothing here uploads it, and a search run on somebody else's service would send it " \
        "there."

      # Said wherever decoys come up.
      DECOYS_ARE_THE_ENGINE_S =
        "Decoy sequences are not written here. Comet and Sage generate their own, and a " \
        "database carrying both its own decoys and the engine's would report a false " \
        "discovery rate that is wrong in a direction nobody notices."

      # What a header records about where a sequence came from.
      PROVENANCE = %i[reference patient predicted].freeze

      # One entry of the database.
      Entry = Struct.new(:identifier, :description, :sequence, :provenance, :source,
                         keyword_init: true) do
        # The FASTA record.
        def to_fasta = ">#{header}\n#{sequence.scan(/.{1,60}/).join("\n")}\n"

        # The header line, without its angle bracket.
        def header
          "#{identifier} #{description} provenance=#{provenance}" \
            "#{" source=#{source}" if source}"
        end

        # How many residues the entry holds.
        def residues = sequence.length

        # Hash form for reports and the windows.
        def to_h
          { identifier: identifier, description: description, residues: residues,
            provenance: provenance, source: source }.compact
        end
      end

      module_function

      # :call-seq:
      #   VariantFasta.build(reference:, alleles:, patient: [], label: nil) -> array of Entry
      #
      # The entries of a search database. +reference+ is what the user
      # downloaded, as +{ identifier:, description:, sequence: }+ hashes;
      # +alleles+ are the predicted edit products, each as +{ name:, cds: }+ or
      # +{ name:, residues: }+; +patient+ holds their own non-reference
      # alleles, which are the other half of the problem.
      def build(reference:, alleles: [], patient: [], label: nil)
        entries = Array(reference).map { |entry| reference_entry(entry) } +
                  Array(patient).map { |entry| variant_entry(entry, :patient, label) } +
                  Array(alleles).map { |entry| variant_entry(entry, :predicted, label) }
        raise ValidationError, "a search database needs at least one sequence" if entries.empty?

        check_for_duplicates(entries)
        entries
      end

      # :call-seq:
      #   VariantFasta.write(entries, path) -> Hash
      #
      # Writes the database and returns what the record has to carry: the path,
      # the counts, and the checksum a search result must be able to name.
      def write(entries, path)
        text = entries.map(&:to_fasta).join
        File.write(path, text)
        { path: path, entries: entries.length, residues: entries.sum(&:residues),
          sha256: Digest::SHA256.hexdigest(text),
          provenance: entries.group_by(&:provenance).transform_values(&:length),
          notes: notes_for(entries) }
      end

      # :call-seq:
      #   VariantFasta.summary(entries) -> Hash
      #
      # What the database holds, without writing it.
      def summary(entries)
        { entries: entries.length, residues: entries.sum(&:residues),
          provenance: entries.group_by(&:provenance).transform_values(&:length),
          sha256: Digest::SHA256.hexdigest(entries.map(&:to_fasta).join),
          claims: [Evidence.claim("#{entries.count { |e| e.provenance != :reference }} " \
                                  "sequence(s) in this database are not in any reference " \
                                  "proteome", :measured_here,
                                  source: "the sequences given")].map(&:to_h),
          notes: notes_for(entries) }
      end

      # One entry of the user's own reference download.
      def reference_entry(entry)
        identifier = entry[:identifier] || entry["identifier"] or
          raise ValidationError, "a reference entry needs an identifier"
        Entry.new(identifier: identifier.to_s,
                  description: (entry[:description] || entry["description"]).to_s,
                  sequence: residues_of(entry[:sequence] || entry["sequence"]),
                  provenance: :reference,
                  source: entry[:source] || entry["source"] || "the user's own download").freeze
      end

      # One predicted or patient-specific entry.
      def variant_entry(entry, provenance, label)
        name = entry[:name] || entry["name"] or
          raise ValidationError, "a variant entry needs a name, so the hit can be read"
        residues = entry[:residues] || entry["residues"]
        residues ||= translated(entry[:cds] || entry["cds"], name)
        Entry.new(identifier: identifier_for(name, provenance, label),
                  description: (entry[:description] || entry["description"] ||
                                "#{provenance} sequence, not in any reference proteome").to_s,
                  sequence: residues_of(residues), provenance: provenance,
                  source: entry[:source] || entry["source"]).freeze
      end

      # The protein a coding sequence makes, up to its first stop.
      def translated(cds, name)
        if cds.to_s.empty?
          raise ValidationError,
                "give #{name} either its residues or the coding sequence to translate"
        end

        CodonTable.translate(cds).split("*").first.to_s
      end

      # An identifier a search result can be read back from.
      def identifier_for(name, provenance, label)
        slug = name.to_s.strip.gsub(/\s+/, "_")
        ["rbb", provenance, label, slug].compact.reject(&:empty?).join("|")
      end

      # The residues of a sequence, with whitespace and FASTA headers dropped.
      def residues_of(sequence)
        text = sequence.to_s.lines.reject { |line| line.start_with?(">") }.join
        residues = text.gsub(/\s+/, "").upcase
        raise ValidationError, "an entry with no residues cannot be searched against" if
          residues.empty?

        residues
      end

      # Two entries under one identifier make a hit impossible to read back.
      def check_for_duplicates(entries)
        repeated = entries.map(&:identifier).tally.select { |_, count| count > 1 }.keys
        return if repeated.empty?

        raise ValidationError,
              "#{repeated.join(", ")} appears more than once: a search hit on a repeated " \
              "identifier cannot be read back to the sequence it came from"
      end

      # What the record has to carry alongside the database.
      def notes_for(entries)
        notes = [ABSENCE_FROM_THE_DATABASE, DECOYS_ARE_THE_ENGINE_S]
        notes << THE_DATABASE_IS_PATIENT_DATA if
          entries.any? { |entry| entry.provenance == :patient }
        if entries.none? { |entry| entry.provenance == :reference }
          notes << "This database holds no reference entries. A search against variants " \
                   "alone assigns every spectrum to a variant, because there is nothing else " \
                   "for it to match: the reference proteome belongs in the same file."
        end
        if entries.none? { |entry| entry.provenance == :predicted }
          notes << "No predicted edit product is in this database, so it answers the question " \
                   "a reference database already answers."
        end
        notes << "Record this database's SHA-256 with the search result. A result whose " \
                 "database cannot be named again is not reproducible, and the database is the " \
                 "part of a proteomics run that changes most often."
        notes
      end

      private_class_method :reference_entry, :variant_entry, :translated, :identifier_for,
                           :residues_of, :check_for_duplicates, :notes_for
    end
  end
end
