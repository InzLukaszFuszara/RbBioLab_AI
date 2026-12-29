# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "gtk4"

module RbBioLab
  module Gui
    # The Reference data tab's panel: every source, with its licence.
    #
    # The licence is on the same line as the source rather than behind a link,
    # because the moment a person needs it is the moment they are choosing
    # where to get data from. A restricted source is marked on that line too,
    # for the same reason.
    module SourcesPanel
      module_function

      # :call-seq:
      #   SourcesPanel.build(window, sources) -> Gtk::Box
      #
      # The whole panel: the sources, their licences and what is restricted.
      def build(window, sources)
        panel = Gtk::Box.new(:vertical, 8)
        panel.name = MainWindow::WIDGET_IDS[:sources]
        %i[margin_top margin_start margin_end].each { |margin| panel.send("#{margin}=", 16) }
        panel.append(window.heading("Reference data — #{sources.length} source(s)"))
        panel.append(list_box(window, sources))
        panel.append(restricted_box(window, sources))
        panel
      end

      # One line per source, licence included.
      def list_box(window, sources)
        box = Gtk::Box.new(:vertical, 2)
        box.name = MainWindow::WIDGET_IDS[:sources_list]
        sources.each do |source|
          box.append(window.line("#{source.title} — #{source.licence}"))
        end
        box
      end

      # What may not simply be bundled into an export.
      def restricted_box(window, sources)
        restricted = sources.select(&:restricted)
        box = Gtk::Box.new(:vertical, 2)
        box.name = MainWindow::WIDGET_IDS[:sources_restricted]
        box.append(window.heading("Restricted"))
        box.append(window.line("No source here is restricted.")) if restricted.empty?
        restricted.each do |source|
          box.append(window.line("RESTRICTED: #{source.title} — a licence is needed before " \
                                 "this data goes into an export"))
        end
        box
      end
    end
  end
end
