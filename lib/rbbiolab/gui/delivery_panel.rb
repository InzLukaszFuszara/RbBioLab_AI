# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "gtk4"

module RbBioLab
  module Gui
    # The delivery planner's panel: what the editor is made of, which vector
    # carries it, and what each choice costs.
    #
    # The panel shows the same sentences the CLI prints, because the rationale
    # is the product: a serotype or a lipid composition without the study
    # behind it is a number someone has to look up again.
    module DeliveryPanel
      module_function

      # :call-seq:
      #   DeliveryPanel.build(window, payload, vector) -> Gtk::Box
      #
      # The whole panel: the payload's chemistry, the vector's capacity and
      # every warning either of them carries.
      def build(window, payload, vector)
        panel = Gtk::Box.new(:vertical, 8)
        panel.name = MainWindow::WIDGET_IDS[:delivery]
        %i[margin_top margin_start margin_end].each { |margin| panel.send("#{margin}=", 16) }
        panel.append(window.heading("Delivery — #{payload.format.label}"))
        panel.append(payload_box(window, payload))
        panel.append(vector_box(window, vector)) if vector
        panel.append(warning_box(window, payload, vector))
        panel
      end

      # What the editor is made of and how long it lasts.
      def payload_box(window, payload)
        box = Gtk::Box.new(:vertical, 2)
        box.name = MainWindow::WIDGET_IDS[:delivery_payload]
        box.append(window.line("Persistence: #{payload.persistence}, onset #{payload.format.onset}"))
        chemistry = payload.guide_modifications.map(&:label)
        box.append(window.line("Guide chemistry: #{chemistry.empty? ? "none" : chemistry.join(", ")}"))
        payload.notes.each { |note| box.append(window.line(note)) }
        box
      end

      # The capsid or particle and what it can carry.
      def vector_box(window, vector)
        box = Gtk::Box.new(:vertical, 2)
        box.name = MainWindow::WIDGET_IDS[:delivery_vector]
        box.append(window.heading(vector_title(vector)))
        vector.notes.each { |note| box.append(window.line(note)) }
        box
      end

      # Every warning, which is the part a planner must read.
      def warning_box(window, payload, vector)
        box = Gtk::Box.new(:vertical, 2)
        box.name = MainWindow::WIDGET_IDS[:delivery_warnings]
        warnings = payload.warnings + (vector ? vector.warnings : [])
        box.append(window.line("no warnings")) if warnings.empty?
        warnings.each { |warning| box.append(window.line("WARNING: #{warning}")) }
        box
      end

      # The heading of the vector box, whichever kind of vector it is.
      def vector_title(vector)
        return "#{vector.serotype.name} — #{vector.cargo_length} bp as #{vector.strategy}" if
          vector.respond_to?(:serotype)
        return gold_title(vector) if vector.respond_to?(:layers)

        "Lipid nanoparticle — #{vector.size_nm} nm, N/P #{vector.np_ratio}"
      end

      # The heading of a CRISPR-Gold particle: what it is and what it reached.
      def gold_title(vector)
        reported = vector.reported_percent
        measured = reported ? "#{reported} % HDR in #{vector.model}" : "no editing rate measured"
        "CRISPR-Gold — #{vector.layers.length} layers, #{vector.route}, #{measured}"
      end
    end
  end
end
