# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

module RbBioLab
  module Gui
    # The panes of the work area: the project dashboard on one side, and the
    # sequence, the candidates and their off-targets on the other.
    #
    # They live beside the window for the same reason the panel openers do:
    # the window is the frame around the work, and a frame that grows a method
    # per pane stops being one.
    module WorkAreaHost
      # The project dashboard.
      def build_dashboard
        box = Gtk::Box.new(:vertical, 4)
        box.name = MainWindow::WIDGET_IDS[:dashboard]
        box.margin_start = 12
        box.margin_end = 12
        box.margin_top = 8
        @dashboard = box
        fill_dashboard(box)
        box
      end

      # The dashboard's lines. Separate from the box so that opening a project
      # can redraw them without rebuilding the window around them.
      def fill_dashboard(box)
        box.append(heading("Project"))
        box.append(line(@project ? @project.name : "No project open"))

        if @project
          verdict = @project.safety_verdict
          box.append(line("Gene: #{@project.gene}"))
          box.append(line("Safety: #{verdict.status} · #{verdict.biosafety[:containment]}"))
          box.append(line("Constructs: #{@project.constructs.length}"))
          box.append(line("Experiments: #{@project.experiments.length}"))
        end
        box.append(line("Candidates: #{@guides.length}"))
        box
      end

      # Redraws the dashboard after the project behind it changed.
      def refresh_dashboard
        return unless @dashboard

        @dashboard.observe_children.to_a.each { |child| @dashboard.remove(child) }
        fill_dashboard(@dashboard)
        @dashboard
      end

      # Redraws the panes that show what the document holds.
      #
      # Until v3.4.0 only the dashboard was redrawn, so a sequence opened
      # through the Open FASTA button was counted in the dashboard's summary
      # and the pane beside it went on saying "Open a FASTA or GenBank file to
      # see the target sequence", and candidates ranked by Find guides never
      # reached the table under it. Both panes were filled once, when the
      # window was built, and the visual scenarios had been handing the window
      # its sequence at construction — so no test ever opened a file and then
      # looked at the pane.
      def refresh_work_area
        refresh_sequence_view
        refresh_guide_table
      end

      # Puts the open sequence into the sequence pane.
      def refresh_sequence_view
        return unless @sequence_text

        @sequence_text.buffer.text = sequence_listing
        @sequence_text
      end

      # Puts the candidates the document holds into the table.
      def refresh_guide_table
        return unless @guide_store

        @guide_store.clear
        fill_guide_store
        @guide_store
      end

      # The design pane: sequence above, candidates and off-targets below.
      def build_design_pane
        box = Gtk::Box.new(:vertical, 6)
        box.append(build_sequence_view)
        box.append(build_guide_table)
        @offtarget_box = build_offtarget_view
        box.append(@offtarget_box)
        box
      end

      # The annotated sequence view.
      def build_sequence_view
        @sequence_text = Gtk::TextView.new
        @sequence_text.name = MainWindow::WIDGET_IDS[:sequence_view]
        @sequence_text.monospace = true
        @sequence_text.editable = false
        @sequence_text.buffer.text = sequence_listing
        scroller = Gtk::ScrolledWindow.new
        scroller.child = @sequence_text
        scroller.set_size_request(-1, 150)
        scroller
      end

      # The sequence as a numbered listing, 60 bases per line, 1-based
      # coordinates as users read them.
      def sequence_listing
        return "Open a FASTA or GenBank file to see the target sequence." if @sequence.nil?

        @sequence.to_s.chars.each_slice(60).with_index.map do |bases, index|
          format("%8d  %s", (index * 60) + 1 + @sequence.offset, bases.join)
        end.join("\n")
      end

      # The sortable guide-candidate table.
      def build_guide_table
        @guide_store = Gtk::ListStore.new(String, String, String, Integer, Float, Float, String)
        fill_guide_store
        @guide_tree = Gtk::TreeView.new(@guide_store)
        @guide_tree.name = MainWindow::WIDGET_IDS[:guide_table]

        MainWindow::GUIDE_COLUMNS.each_with_index do |title, index|
          column = Gtk::TreeViewColumn.new(title, Gtk::CellRendererText.new, text: index)
          column.sort_column_id = index
          column.resizable = true
          @guide_tree.append_column(column)
        end

        scroller = Gtk::ScrolledWindow.new
        scroller.child = @guide_tree
        scroller.vexpand = true
        scroller
      end

      # Puts the candidates into the table's model.
      def fill_guide_store
        @guides.each do |entry|
          guide = entry.is_a?(Hash) ? entry[:guide] : entry
          row = @guide_store.append
          row[0] = guide.spacer.to_s
          row[1] = guide.pam
          row[2] = guide.strand.to_s
          row[3] = guide.start
          row[4] = entry.is_a?(Hash) ? entry[:on_target].round(3) : 0.0
          row[5] = entry.is_a?(Hash) ? entry[:specificity].round(3) : 0.0
          row[6] = entry.is_a?(Hash) && entry[:assessment] ? entry[:assessment].status.to_s : "—"
        end
      end

      # The off-target view.
      def build_offtarget_view
        box = Gtk::Box.new(:vertical, 2)
        box.name = MainWindow::WIDGET_IDS[:offtarget_view]
        box.margin_start = 8
        box.margin_bottom = 8
        box.append(heading("Off-targets"))
        box.append(line("Select a candidate to scan its off-targets."))
        box
      end
    end
  end
end
