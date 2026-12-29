# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "gtk4"
require_relative "../../rbbiolab"
require_relative "ribbon"
require_relative "wizard"
require_relative "wizard_panel"
require_relative "panels"
require_relative "plasmid_panel"
require_relative "delivery_panel"
require_relative "amplicon_panel"
require_relative "notebook_panel"
require_relative "compliance_panel"
require_relative "programme_panel"
require_relative "fold_panel"
require_relative "sources_panel"
require_relative "widget_ids"
require_relative "panel_host"

module RbBioLab
  module Gui
    # The contents of the main window: the ribbon, the research-use-only
    # banner, the project dashboard, the sequence view, the guide table and the
    # off-target view.
    #
    # It is a plain widget builder, not an application: it needs a GTK display
    # but no application lifecycle, which is what lets the visual harness open
    # it under Xvfb, drive it and photograph it (VISUAL.md).
    #
    #   window = Gtk::Window.new
    #   window.child = RbBioLab::Gui::MainWindow.new(guides: ranked).root
    #
    class MainWindow
      include PanelHost

      # Widget identifiers the visual tests refer to by name (VISUAL.md §4).
      # The names the visual harness looks the widgets up by.
      WIDGET_IDS = WidgetIds::ALL

      # Columns of the guide table, in order.
      GUIDE_COLUMNS = ["Spacer", "PAM", "Strand", "Start", "On-target score",
                       "Off-target score", "Patient"].freeze

      # [Gtk::Box] the root widget.
      attr_reader :root
      # [Gtk::Notebook] the ribbon.
      attr_reader :ribbon_widget
      # [Gtk::TreeView] the guide table.
      attr_reader :guide_tree
      # [Gtk::ListStore] the model behind the guide table.
      attr_reader :guide_store
      # [Gtk::TextView] the sequence view.
      attr_reader :sequence_text
      # [Gtk::Box] the off-target view.
      attr_reader :offtarget_box
      # [Array<String>] every label and button caption the window has put on
      # screen, in creation order. The visual harness checks the promised text
      # against this list instead of walking the GTK widget tree.
      attr_reader :texts

      # :call-seq:
      #   MainWindow.new(project: nil, sequence: nil, guides: []) -> main window
      #
      # +guides+ is what RbBioLab.design_guides returns; entries carrying a
      # Design::GuideAssessment show their patient status in the last column.
      def initialize(project: nil, sequence: nil, guides: [])
        @project = project
        @sequence = sequence
        @guides = Array(guides)
        @texts = []
        self.class.apply_style
        @root = build_root
      end

      # The window's own stylesheet. Only what the panels actually rely on:
      # a fixed-width face where characters have to line up under each other.
      STYLE = ".monospace { font-family: monospace; }"

      # :call-seq:
      #   MainWindow.apply_style -> true or false
      #
      # Loads the stylesheet for this display, once. Returns false where there
      # is no display to style, which is the headless case rather than an
      # error.
      def self.apply_style
        return false if @styled

        display = Gdk::Display.default or return false

        provider = Gtk::CssProvider.new
        provider.load_from_data(STYLE)
        Gtk::StyleContext.add_provider_for_display(display, provider,
                                                   Gtk::StyleProvider::PRIORITY_APPLICATION)
        @styled = true
      end

      # Records a string the window displays and returns it.
      def remember(text)
        @texts << text.to_s
        text
      end

      # :call-seq:
      #   select_ribbon_tab(id) -> integer
      #
      # Switches the ribbon to a tab by its id and returns the page index.
      def select_ribbon_tab(id)
        index = Ribbon.tab_ids.index(id.to_sym) or
          raise UnknownComponentError, "unknown ribbon tab #{id.inspect}"
        @ribbon_widget.page = index
        index
      end

      # The id of the ribbon tab that is showing.
      def current_ribbon_tab = Ribbon.tab_ids[@ribbon_widget.page]

      # :call-seq:
      #   sort_guides_by(column) -> symbol
      #
      # Sorts the guide table by a column title, as clicking its header does,
      # and returns the sort order.
      def sort_guides_by(column, order: :ascending)
        index = GUIDE_COLUMNS.index(column) or
          raise UnknownComponentError, "unknown guide column #{column.inspect}"
        @guide_store.set_sort_column_id(index, order == :ascending ? :ascending : :descending)
        order
      end

      # The rows of the guide table as arrays, in the order they are displayed.
      def guide_rows
        @guide_store.map do |_model, _path, iter|
          GUIDE_COLUMNS.each_index.map { |column| iter[column] }
        end
      end

      # :call-seq:
      #   show_offtargets(guide, hits) -> integer
      #
      # Fills the off-target view with a guide's hits, marking the mismatching
      # positions, and returns how many were shown.
      def show_offtargets(guide, hits)
        @offtarget_box.observe_children.to_a.each { |child| @offtarget_box.remove(child) }
        @offtarget_box.append(heading("Off-targets of #{guide.spacer}"))

        Panels.offtarget_rows(self, guide, hits).each { |row| @offtarget_box.append(row) }
        [hits.length, Panels::OFFTARGETS_SHOWN].min
      end

      # :call-seq:
      #   show_safety_refusal(verdict) -> Gtk::Box
      #
      # Replaces the work area with the refusal panel: what the safety gate
      # refused and why. The panel is what the +germline-block-dialog+ visual
      # scenario photographs, and it cannot be dismissed into a design.
      def show_safety_refusal(verdict)
        panel = Panels.refusal(self, verdict)
        @work_area.visible = false
        @root.append(panel)
        @refusal_panel = panel
      end

      # :call-seq:
      #   show_wizard(plan) -> Gtk::Box
      #
      # Replaces the work area with the design wizard for a
      # Design::Strategy::Plan: the numbered steps, the ranked strategies and
      # the rationale panel that says why the top one is recommended and what
      # is still open. Steps belonging to a later version are shown disabled.
      def show_wizard(plan)
        @wizard_plan = plan
        panel = Gtk::Box.new(:vertical, 8)
        panel.name = WIDGET_IDS[:wizard]
        %i[margin_top margin_start margin_end].each { |margin| panel.send("#{margin}=", 16) }

        panel.append(heading("Design wizard — #{plan.gene}"))
        panel.append(WizardPanel.steps_row(self))
        @wizard_prompt = line(Wizard.step(:target)[:prompt])
        @wizard_prompt.name = WIDGET_IDS[:wizard_prompt]
        panel.append(@wizard_prompt)
        panel.append(WizardPanel.strategies(self, plan))
        panel.append(WizardPanel.rationale(self, plan))

        @wizard_step = Wizard::STEPS.first[:id]
        @work_area.visible = false
        @root.append(panel)
        @wizard_panel = panel
      end

      # :call-seq:
      #   select_wizard_step(id) -> string
      #
      # Moves the wizard to a step, as clicking its button does, and returns the
      # prompt now showing. Raises UnknownComponentError for an unknown step and
      # for a step this version does not implement.
      def select_wizard_step(id)
        step = Wizard.step(id)
        step[:available] or
          raise UnknownComponentError, "wizard step #{id} is not implemented in this version"

        @wizard_step = step[:id]
        @wizard_prompt.text = remember(step[:prompt])
        step[:prompt]
      end

      # The id of the wizard step showing, or +nil+ when the wizard is closed.
      def current_wizard_step = @wizard_step

      # A bold section heading. Public because WizardPanel and Panels build
      # their sections with the same helpers, so one window looks like one window.
      def heading(text)
        label = Gtk::Label.new(remember(text))
        label.xalign = 0
        label.add_css_class("heading")
        label
      end

      # A left-aligned line of text.
      def line(text)
        label = Gtk::Label.new(remember(text))
        label.xalign = 0
        label
      end

      # :call-seq:
      #   monospace(text) -> Gtk::Label
      #
      # A line in a fixed-width face. Sequence and structure lines go through
      # this: a dot-bracket line under a sequence claims that its characters
      # line up with the bases above them, and in a proportional face they do
      # not, which turns a correct answer into a misleading picture.
      def monospace(text)
        label = line(text)
        label.add_css_class("monospace")
        label
      end

      private

      # Builds the whole widget tree.
      def build_root
        box = Gtk::Box.new(:vertical, 0)
        @ribbon_widget = build_ribbon
        box.append(@ribbon_widget)
        box.append(build_banner)
        @work_area = build_work_area
        box.append(@work_area)
        box
      end

      # The ribbon: one notebook page per tab, a labelled frame per group, a
      # button per command. There is no menu bar; the ribbon is the menu.
      def build_ribbon
        notebook = Gtk::Notebook.new
        notebook.name = Ribbon::WIDGET_ID
        Ribbon::TABS.each do |tab|
          notebook.append_page(build_ribbon_tab(tab), Gtk::Label.new(remember(tab[:label])))
        end
        notebook
      end

      # One ribbon tab: its groups side by side, in a scroller.
      #
      # The scroller is what keeps a wide tab from widening the window itself:
      # without it, a tab with many groups pushes the research-use-only banner
      # off the right edge, which the compliance-packet visual scenario caught.
      def build_ribbon_tab(tab)
        row = Gtk::Box.new(:horizontal, 12)
        row.name = "rbbiolab-ribbon-tab-#{tab[:id]}"
        %i[margin_start margin_end].each { |m| row.send("#{m}=", 8) }
        %i[margin_top margin_bottom].each { |m| row.send("#{m}=", 6) }
        tab[:groups].each { |group| row.append(build_ribbon_group(group)) }
        scroller = Gtk::ScrolledWindow.new
        scroller.set_policy(:automatic, :never)
        scroller.child = row
        scroller
      end

      # One labelled group of ribbon buttons.
      def build_ribbon_group(group)
        frame = Gtk::Frame.new(remember(group[:label]))
        buttons = Gtk::Box.new(:horizontal, 4)
        buttons.margin_start = 4
        buttons.margin_end = 4
        buttons.margin_bottom = 4
        group[:commands].each { |command| buttons.append(build_ribbon_button(command)) }
        frame.child = buttons
        frame
      end

      # One ribbon button. A command of a later version is shown disabled
      # rather than hidden, so the shape of the workflow stays visible.
      def build_ribbon_button(command)
        button = Gtk::Button.new(label: remember(command[:label]))
        button.name = Ribbon.widget_id(command[:id])
        button.sensitive = command[:enabled] != false
        button
      end

      # The research-use-only banner, shown in every window.
      def build_banner
        label = Gtk::Label.new(remember(Safety::RESEARCH_USE_ONLY))
        label.name = WIDGET_IDS[:banner]
        label.wrap = true
        label.margin_top = 6
        label.margin_bottom = 6
        label.add_css_class("warning")
        label
      end

      # Dashboard on the left, design panes on the right.
      def build_work_area
        paned = Gtk::Paned.new(:horizontal)
        paned.start_child = build_dashboard
        paned.end_child = build_design_pane
        paned.position = 300
        paned.vexpand = true
        paned
      end

      # The project dashboard.
      def build_dashboard
        box = Gtk::Box.new(:vertical, 4)
        box.name = WIDGET_IDS[:dashboard]
        box.margin_start = 12
        box.margin_end = 12
        box.margin_top = 8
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
        @sequence_text.name = WIDGET_IDS[:sequence_view]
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
        @guide_tree.name = WIDGET_IDS[:guide_table]

        GUIDE_COLUMNS.each_with_index do |title, index|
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
        box.name = WIDGET_IDS[:offtarget_view]
        box.margin_start = 8
        box.margin_bottom = 8
        box.append(heading("Off-targets"))
        box.append(line("Select a candidate to scan its off-targets."))
        box
      end
    end
  end
end
