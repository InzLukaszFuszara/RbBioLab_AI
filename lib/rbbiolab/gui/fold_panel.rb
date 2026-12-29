# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "gtk4"

module RbBioLab
  module Gui
    # The Model tab's panel: an RNA's own fold and a protein's secondary
    # structure, both worked out in this project's code.
    #
    # The order on screen follows what a reader checks. The sequence and its
    # dot-bracket line come first, because that is the answer. The parameter
    # note comes directly under the energy rather than at the foot of the
    # panel, so that nobody copies a free energy out of here without the
    # sentence saying what it is worth.
    module FoldPanel
      module_function

      # :call-seq:
      #   FoldPanel.build(window, fold, assignment: nil) -> Gtk::Box
      #
      # The whole panel: the fold, what its energy rests on, and the secondary
      # structure of a protein where one was assigned.
      def build(window, fold, assignment: nil)
        panel = Gtk::Box.new(:vertical, 8)
        panel.name = MainWindow::WIDGET_IDS[:fold]
        %i[margin_top margin_start margin_end].each { |margin| panel.send("#{margin}=", 16) }
        panel.append(window.heading("RNA fold — #{fold.pair_count} pair(s)"))
        panel.append(fold_box(window, fold))
        panel.append(parameters_box(window, fold))
        panel.append(structure_box(window, assignment)) if assignment
        panel
      end

      # The sequence over its dot-bracket line, so the pairs line up.
      def fold_box(window, fold)
        box = Gtk::Box.new(:vertical, 2)
        box.name = MainWindow::WIDGET_IDS[:fold_structure]
        box.append(window.monospace(fold.sequence))
        box.append(window.monospace(fold.structure))
        box.append(window.line("#{fold.energy} kcal/mol, #{fold.paired_fraction} of bases paired"))
        box
      end

      # What the energy rests on, next to the energy itself.
      def parameters_box(window, fold)
        box = Gtk::Box.new(:vertical, 2)
        box.name = MainWindow::WIDGET_IDS[:fold_parameters]
        box.append(window.heading("What this energy is"))
        fold.notes.each { |note| box.append(window.line(note)) }
        fold.limits.first(2).each { |limit| box.append(window.line("LIMIT: #{limit}")) }
        box
      end

      # The protein's secondary structure, where one was assigned.
      def structure_box(window, assignment)
        box = Gtk::Box.new(:vertical, 2)
        box.name = MainWindow::WIDGET_IDS[:fold_secondary]
        box.append(window.heading("Secondary structure from the coordinates"))
        assignment.strings.each do |chain, codes|
          box.append(window.monospace("#{chain}: #{codes}"))
        end
        box.append(window.line("helix #{assignment.fraction(:helix)}, " \
                               "strand #{assignment.fraction(:strand)}"))
        box.append(window.line(assignment.basis))
        box
      end
    end
  end
end
