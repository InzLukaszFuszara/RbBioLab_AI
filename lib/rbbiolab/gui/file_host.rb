# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "document"

module RbBioLab
  module Gui
    # Opening and saving files from the window.
    #
    # Up to v1.1.1 the window could not open anything: every command that needed
    # a file named the command line that reads one. The file commands now ask
    # for a path and put what they read in the window's document, where the
    # other commands find it.
    #
    # Which file is chosen comes from a chooser the window holds, rather than
    # from a dialog built into these methods. A native file dialog cannot be
    # driven by a visual scenario, and a scenario that stopped at the dialog
    # would prove only that the dialog opens — so the chooser is replaceable,
    # the scenario presses the real button with a chooser that answers with a
    # path, and everything after the choice is the code the user runs.
    module FileHost
      # What the window can open, in the order the Home and Reference data tabs
      # offer them, with the filter a chooser should apply.
      FILTERS = {
        fasta: %w[*.fa *.fasta *.fna *.ffn],
        genbank: %w[*.gb *.gbk *.genbank],
        gff3: %w[*.gff3 *.gff],
        vcf: %w[*.vcf],
        reference: %w[*.fa *.fasta],
        genome: %w[*.fa *.fasta],
        project: %w[*.json]
      }.freeze

      # [Document] what the window has open.
      attr_reader :document

      # The chooser the window asks for a path. It is called with the kind of
      # file and +:open+ or +:save+, and answers with a path or nil when the
      # user cancelled.
      attr_writer :file_chooser

      # :call-seq:
      #   open_file(kind) -> Commands::Response
      #
      # Asks for a path and reads it into the document. A cancelled chooser is
      # not an error and says so; a file the reader refuses is reported in the
      # reader's own words, which say more about what is wrong with a file than
      # the window can.
      def open_file(kind, id: nil)
        id ||= kind
        path = choose_path(kind, :open)
        return response(id, "Opening a #{label(kind)} file was cancelled.", :needs) unless path

        @document.open(kind, path)
        refresh_document
        response(id, "Opened #{File.basename(path)}. #{@document.summary}", :shown)
      rescue RbBioLab::Error => e
        response(id, "#{File.basename(path.to_s)}: #{e.message}", :needs)
      end

      # :call-seq:
      #   save_project_file -> Commands::Response
      #
      # Writes the open project, asking where only when it has no path yet, so
      # that Save on a project that came from a file does not ask again.
      def save_project_file
        return response(:save_project, "There is no project open to save.", :needs) unless @document.project

        path = @document.project_path || choose_path(:project, :save)
        return response(:save_project, "Saving the project was cancelled.", :needs) unless path

        @document.save_project(path)
        response(:save_project, "Saved #{File.basename(path)}.", :shown)
      rescue RbBioLab::Error => e
        response(:save_project, e.message, :needs)
      end

      # :call-seq:
      #   choose_path(kind, mode) -> string or nil
      #
      # The path the chooser answers with. Without a chooser — a window built
      # headless, as the visual harness and the specs build it — nothing is
      # chosen, and the command says the choice was cancelled rather than
      # raising.
      def choose_path(kind, mode)
        @file_chooser&.call(kind, mode)
      end

      # What the document holds, put back on screen after a file was read.
      def refresh_document
        @project = @document.project
        @sequence = @document.sequence
        @guides = @document.guides
        refresh_dashboard
        refresh_work_area
        @document.summary
      end

      private

      # The window's own word for a kind of file.
      def label(kind) = Document::READERS.fetch(kind.to_sym, { label: kind.to_s })[:label]

      # An answer in the shape every ribbon command answers in.
      def response(id, text, kind) = Commands::Response.new(id: id, text: text, kind: kind)
    end
  end
end
