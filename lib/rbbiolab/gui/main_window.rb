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
require_relative "shortcuts"
require_relative "panel_host"
require_relative "commands"
require_relative "command_host"
require_relative "wizard_host"
require_relative "file_host"
require_relative "form_host"
require_relative "work_host"
require_relative "work_area_host"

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
      include CommandHost
      include WizardHost
      include FileHost
      include FormHost
      include WorkHost
      include WorkAreaHost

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
      # [Commands::Response, nil] what the last ribbon command answered.
      attr_reader :last_response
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
        @document = Document.new(project: project, sequence: sequence, guides: Array(guides))
        @project = project
        @sequence = sequence
        @guides = Array(guides)
        @texts = []
        @command_buttons = {}
        @form_widgets = {}
        @last_response = nil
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
      #   reveal_command(id) -> button or nil
      #
      # Switches to the tab a command is on and scrolls its group into view,
      # returning the button it brought on screen, or nil when there is none.
      #
      # A tab wider than the window keeps its last groups behind a scroller,
      # and v3.4.0 put a fourth group on the Design tab, which is where this
      # was noticed: the Crops group was on screen only after a scroll nobody
      # had asked the application for. The search box reaches every command
      # already; this is what lets the window show one.
      def reveal_command(id)
        id = id.to_sym
        tab = Ribbon::TABS.find do |entry|
          entry[:groups].any? { |group| group[:commands].any? { |command| command[:id].to_sym == id } }
        end
        return nil if tab.nil?

        select_ribbon_tab(tab[:id])
        button = @command_buttons[id]
        scrolled_to_button?(button) ? button : nil
      end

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

      # :call-seq:
      #   search_command(text) -> Commands::Response or nil
      #
      # Runs the command the search text names, by pressing its button. Says
      # so on the status line when nothing matches, rather than doing nothing.
      def search_command(text)
        match = Shortcuts.matches(text).first
        unless match
          @status_label&.text = remember("No command matches #{text.inspect}.")
          return nil
        end

        @search_entry&.text = ""
        click_command(match[:id])
      end

      # :call-seq:
      #   press_shortcut(keys) -> object
      #
      # Carries out the accelerator +keys+ as pressing it does, so a test can
      # drive the keyboard without a key event. Raises when nothing is bound
      # to it, because a shortcut nobody wired should fail rather than pass
      # quietly.
      def press_shortcut(keys)
        name = if keys == Shortcuts::SEARCH
                 "focus-search"
               else
                 id = Shortcuts::ACCELERATORS.key(keys) or
                   raise UnknownComponentError, "nothing is bound to #{keys}"
                 "run-#{id}"
               end
        @actions.activate_action(name)
        name == "focus-search" ? nil : @last_response
      end

      private

      # Builds the whole widget tree.
      def build_root
        box = Gtk::Box.new(:vertical, 0)
        @ribbon_widget = build_ribbon
        box.append(@ribbon_widget)
        box.append(build_banner)
        box.append(build_search_row)
        box.append(build_status_row)
        @work_area = build_work_area
        box.append(@work_area)
        box.insert_action_group("win", @actions) if @actions
        box.add_controller(@shortcut_controller) if @shortcut_controller
        box
      end

      # The command search: the keyboard's way to every command, since a
      # ribbon has no menu bar to walk and eighty-four accelerators would
      # collide with each other. Ctrl+K focuses it; Enter presses the button
      # of the first command that matches, which is the same button a mouse
      # presses.
      def build_search_row
        entry = Gtk::Entry.new
        entry.name = WIDGET_IDS[:search]
        entry.placeholder_text = remember("Ctrl+K — search commands")
        entry.hexpand = true
        entry.signal_connect("activate") { search_command(entry.text) }
        @search_entry = entry
        add_search_shortcuts
        entry
      end

      # Ctrl+K focuses the search, and the named accelerators press their own
      # buttons. Each accelerator is bound to an action of the window's own
      # action group, so an accelerator and a click reach the same code — a
      # callback action segfaults in this binding, and a named action is the
      # route that works.
      def add_search_shortcuts
        @actions = Gio::SimpleActionGroup.new
        controller = Gtk::ShortcutController.new
        controller.scope = :global
        bind_shortcut(controller, "focus-search", Shortcuts::SEARCH) { @search_entry&.grab_focus }
        Shortcuts::ACCELERATORS.each do |id, keys|
          bind_shortcut(controller, "run-#{id}", keys) { click_command(id) }
        end
        @shortcut_controller = controller
      rescue StandardError => e
        # A missing display or an older GTK is not a reason to refuse to open
        # the window; the mouse and the search still reach every command.
        @shortcut_failure = e.message
      end

      # One accelerator, bound to an action of the window's action group.
      def bind_shortcut(controller, name, keys, &block)
        action = Gio::SimpleAction.new(name)
        action.signal_connect("activate") { block.call }
        @actions.add_action(action)
        found, key, modifiers = Gtk.accelerator_parse(keys)
        return nil unless found

        controller.add_shortcut(Gtk::Shortcut.new(Gtk::KeyvalTrigger.new(key, modifiers),
                                                  Gtk::NamedAction.new("win.#{name}")))
      end

      # The status line, with the Cancel button of a long command beside it.
      def build_status_row
        row = Gtk::Box.new(:horizontal, 8)
        row.append(build_status)
        row.append(build_cancel)
        row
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

      # Scrolls a ribbon button's tab until the button is inside the visible
      # part of the scroller. Answers false when there is no button, which is
      # the case in the tests that build no widgets at all.
      def scrolled_to_button?(button)
        return false if button.nil?

        scroller = @ribbon_widget.get_nth_page(@ribbon_widget.page)
        return false unless scroller.respond_to?(:hadjustment)

        adjustment = scroller.hadjustment
        bounds = button.compute_bounds(scroller.child)
        return false if bounds.nil?

        rectangle = bounds.is_a?(Array) ? bounds.last : bounds
        left = rectangle.origin.x
        right = left + rectangle.size.width
        adjustment.value = left if left < adjustment.value
        adjustment.value = right - adjustment.page_size if right > adjustment.value + adjustment.page_size
        true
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
        button = Gtk::Button.new(label: remember(Ribbon.button_label(command)))
        button.name = Ribbon.widget_id(command[:id])
        button.sensitive = command[:enabled] != false
        # Without this the button is drawn, named, measured by the visual
        # tests — and does nothing when it is pressed, which is what shipped
        # up to v1.0.3.
        button.signal_connect("clicked") { activate_command(command) }
        @command_buttons[command[:id].to_sym] = button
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
    end
  end
end
