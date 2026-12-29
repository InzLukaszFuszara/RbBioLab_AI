# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../errors"
require_relative "../project"
require_relative "../io/fasta"
require_relative "../io/genbank"
require_relative "../io/gff3"
require_relative "../io/vcf"

module RbBioLab
  module Gui
    # What the window currently has open.
    #
    # A command needs a target sequence, a reference, a patient VCF, a project
    # or a construct, and the window asked for none of them: every ribbon
    # command that needed a file said so and sent the user to the command line.
    # The document is where those things are kept, so that a file is named once
    # and every command that needs it finds it — the guide the designer
    # selected is the off-target scanner's input without being chosen again.
    #
    # It holds no widgets and knows nothing about GTK, which is what lets it be
    # tested, and loaded, without a display.
    #
    #   document = RbBioLab::Gui::Document.new
    #   document.open(:fasta, "examples/HBB_exon1.fa")
    #   document.sequence.id                       # => "HBB_exon1"
    #   document.options[:fasta]                   # => "examples/HBB_exon1.fa"
    #
    class Document
      # What each kind of file is read with, and the key the command line names
      # that file by. The keys are +Parameters+ keys, so what the document holds
      # and what a command is given are the same thing.
      READERS = {
        fasta: { key: :fasta, label: "FASTA" },
        genbank: { key: :genbank, label: "GenBank" },
        gff3: { key: :gff3, label: "GFF3" },
        vcf: { key: :variants, label: "VCF" },
        reference: { key: :reference, label: "reference FASTA" },
        genome: { key: :genome, label: "genome FASTA" },
        project: { key: :project, label: "project" }
      }.freeze

      # [Project, nil] the open project.
      attr_accessor :project
      # [Sequence, nil] the target sequence.
      attr_accessor :sequence
      # [Array] the guide candidates last designed.
      attr_accessor :guides
      # [Object, nil] the guide the user selected.
      attr_accessor :guide
      # [Object, nil] the construct being worked on.
      attr_accessor :construct
      # [Model::Structure, nil] the structure last read or fetched. It is kept
      # so that the next window works on the same model rather than fetching
      # it again.
      attr_accessor :structure
      # [Hash] the record, GenBank record, annotations and variants read in.
      attr_reader :records, :annotations, :variants, :paths
      # [IO::Genbank::Record, nil] the GenBank record, when one was opened. A
      # construct built from it keeps the features the file carried; one built
      # from a FASTA record has only the bases.
      attr_reader :genbank

      # :call-seq:
      #   Document.new(project: nil, sequence: nil, guides: []) -> document
      #
      # An empty document, or one holding what a window was opened with.
      def initialize(project: nil, sequence: nil, guides: [])
        @project = project
        @sequence = sequence
        @guides = guides
        @records = []
        @annotations = []
        @variants = []
        @paths = {}
      end

      # :call-seq:
      #   open(kind, path) -> self
      #
      # Reads a file of +kind+ — one of the keys of READERS — and keeps what it
      # holds. Raises UnknownComponentError for a kind the document does not
      # know, and lets the reader's own FormatError through, because the reader
      # says what is wrong with a file better than the window can.
      def open(kind, path)
        kind = kind.to_sym
        reader = READERS.fetch(kind) do
          raise UnknownComponentError, "the window cannot open #{kind.inspect}"
        end
        raise FormatError, "no such file: #{path}" unless File.exist?(path)

        send("read_#{kind}", path)
        @paths[reader[:key]] = path
        self
      end

      # :call-seq:
      #   save_project(path) -> path
      #
      # Writes the open project. Raises Error when nothing is open, because an
      # empty file written over someone's work is worse than a refusal.
      def save_project(path)
        raise Error, "there is no project open to save" unless @project

        @paths[:project] = @project.save(path)
      end

      # :call-seq:
      #   set(key, value) -> value
      #
      # Remembers a choice the user made — the nuclease to design against, the
      # assembly to work from, whether to go to the network — under the key the
      # command line names it by, so a command finds it the same way it finds a
      # file.
      def set(key, value)
        key = key.to_sym
        return @paths.delete(key) if value.nil?

        @paths[key] = value
      end

      # What a key holds, whether it is a file or a choice.
      def [](key) = @paths[key.to_sym]

      # Where the open project was last read from or written to.
      def project_path = @paths[:project]

      # :call-seq:
      #   options -> hash
      #
      # What a command would be given for what is open: the same keys the
      # command line uses, so a window and a flag reach the same code.
      def options = @paths.dup

      # Whether anything of +kind+ is open.
      def open?(kind) = @paths.key?(READERS.fetch(kind.to_sym, { key: kind.to_sym })[:key])

      # One line saying what is open, for the window's strip. Says so plainly
      # when nothing is.
      def summary
        parts = []
        parts << "project #{@project.name}" if @project
        parts << "#{@sequence.length} bp #{@sequence.id || "sequence"}" if @sequence
        parts << "#{@guides.length} guide(s)" unless @guides.empty?
        parts << "#{@annotations.length} annotation(s)" unless @annotations.empty?
        parts << "#{@variants.length} variant(s)" unless @variants.empty?
        parts << "nuclease #{@paths[:nuclease]}" if @paths[:nuclease]
        parts << "offline" if @paths[:offline]
        parts.empty? ? "Nothing open." : parts.join(" · ")
      end

      private

      # The first record of a FASTA file becomes the target sequence; the rest
      # are kept, because a file of several records is not an error.
      def read_fasta(path)
        @records = IO::Fasta.read(path)
        raise FormatError, "#{path} holds no records" if @records.empty?

        @sequence = @records.first
      end

      # A GenBank file carries the sequence and its features.
      def read_genbank(path)
        record = IO::Genbank.read(path)
        @sequence = record.sequence
        @annotations = record.features
        @genbank = record
      end

      # Annotations overlay whatever sequence is open.
      def read_gff3(path) = @annotations = IO::Gff3.read(path)

      # Patient variants overlay the candidates.
      def read_vcf(path) = @variants = IO::Vcf.read(path)

      # A reference or a genome is named, not read: a genome is scanned record
      # by record so that memory stays flat, which is the scanner's business.
      def read_reference(path) = path

      # :nodoc: a genome is named for the scanner, as a reference is.
      def read_genome(path) = path

      # A project file is read through Project.load, which upgrades an older
      # schema on the way in and records that it did.
      def read_project(path) = @project = Project.load(path)
    end
  end
end
