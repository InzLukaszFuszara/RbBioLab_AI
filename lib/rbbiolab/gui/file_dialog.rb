# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "file_host"

module RbBioLab
  module Gui
    # The real file chooser: the GTK4 dialog the application puts behind the
    # window's Open and Save buttons.
    #
    # Until v2.0.1 there was none. `FileHost#choose_path` asks a chooser the
    # window holds, so that a visual scenario can drive the code behind the
    # choice without stopping at a native dialog — but nothing ever installed
    # a chooser for the application itself, so every Open and Save answered
    # "…was cancelled." and no dialog appeared. The seam was right and the
    # other side of it was missing.
    #
    # `Gtk::FileDialog` is asynchronous: it calls back when the user has
    # chosen. The window's commands are written straight through, so the
    # choosing is made to look synchronous here by turning the main loop until
    # the callback has run. That is what a modal dialog does anyway, and it
    # keeps the one contract every caller and every test already relies on:
    # a chooser is called with a kind and a mode, and answers with a path or
    # nil.
    module FileDialog
      # What each kind of file is called in a dialog's title.
      LABELS = {
        fasta: "FASTA", genbank: "GenBank", gff3: "GFF3", vcf: "VCF",
        reference: "reference FASTA", genome: "genome FASTA", project: "project"
      }.freeze

      module_function

      # :call-seq:
      #   FileDialog.chooser(parent) -> proc
      #
      # The chooser to give a window: a proc of (kind, mode) that opens the
      # dialog over +parent+ and answers with a path, or nil when the user
      # cancelled.
      def chooser(parent)
        ->(kind, mode) { choose(parent, kind, mode) }
      end

      # :call-seq:
      #   FileDialog.choose(parent, kind, mode, cancellable: nil) -> string or nil
      #
      # Shows the dialog and waits for the answer. +cancellable+ is a
      # Gio::Cancellable the caller can use to take the dialog away again,
      # which is how the visual scenario closes it without a human.
      def choose(parent, kind, mode, cancellable: nil)
        dialog = build(kind, mode)
        answer = WAITING
        callback = proc { |_source, result| answer = finish(dialog, result, mode) }
        if mode.to_sym == :save
          dialog.save(parent, cancellable, &callback)
        else
          dialog.open(parent, cancellable, &callback)
        end
        turn_until { answer != WAITING }
        answer
      end

      # What the answer holds while the user has not chosen yet.
      WAITING = :waiting

      # The dialog for one kind of file, with that kind's patterns.
      def build(kind, mode)
        dialog = Gtk::FileDialog.new
        dialog.title = title(kind, mode)
        dialog.modal = true
        filter = filter_for(kind)
        return dialog unless filter

        filters = Gio::ListStore.new(Gtk::FileFilter)
        filters.append(filter)
        dialog.filters = filters
        dialog.default_filter = filter
        dialog
      end

      # What the dialog's title bar says.
      def title(kind, mode)
        "#{mode.to_sym == :save ? "Save" : "Open"} a #{LABELS.fetch(kind.to_sym, kind)} file"
      end

      # The filter for a kind of file, built from the patterns FileHost
      # already declares, so the dialog offers what the reader accepts.
      def filter_for(kind)
        patterns = FileHost::FILTERS[kind.to_sym] or return nil

        filter = Gtk::FileFilter.new
        filter.name = "#{LABELS.fetch(kind.to_sym, kind)} (#{patterns.join(" ")})"
        patterns.each { |pattern| filter.add_pattern(pattern) }
        filter
      end

      # The path the user chose, or nil. A cancelled dialog raises in GTK, and
      # cancelling is not an error here: it is the user saying no.
      def finish(dialog, result, mode)
        file = mode.to_sym == :save ? dialog.save_finish(result) : dialog.open_finish(result)
        file&.path
      rescue StandardError
        nil
      end

      # Turns the main loop until the block says the answer has arrived. The
      # dialog is modal, so this is the waiting the user sees as the dialog
      # being open.
      def turn_until
        context = GLib::MainContext.default
        context.iteration(true) until yield
      end
    end
  end
end
