# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "form"
require_relative "result"
require_relative "windows"

module RbBioLab
  module Gui
    # Showing a command's parameters, and its answer, in the window.
    #
    # A form's fields are built from the parameter declarations rather than
    # written out here, so the window asks for exactly what the command line
    # takes. The widgets are thin: a field writes what the user typed into the
    # form, and the form turns it into the value the command is given.
    module FormHost
      # [Form, nil] the form on screen.
      attr_reader :form
      # [Result, nil] the answer on screen.
      attr_reader :result

      # :call-seq:
      #   show_form(form, run: nil) -> Gtk::Widget
      #
      # Puts a form's fields in the work area, with a Run button that calls
      # +run+ with the values once the required ones are there.
      def show_form(form, run: nil)
        @form = form
        panel = Gtk::Box.new(:vertical, 8)
        panel.name = MainWindow::WIDGET_IDS[:form]
        %i[margin_top margin_start margin_end].each { |margin| panel.send("#{margin}=", 16) }
        panel.append(heading("#{form.command.to_s.tr("_", " ").capitalize} — what it needs"))
        form.fields.each { |field| panel.append(build_field(form, field)) }
        panel.append(build_run_button(form, run))
        @form_panel = host(panel)
      end

      # :call-seq:
      #   ask(command, keys, required: []) -> Commands::Response
      #
      # Shows the form a command needs and says so on the status line. What the
      # user enters is kept in the document when the form is run, so the next
      # command works from it.
      def ask(command, keys, required: [])
        form = Form.new(command, keys, required: required)
        show_form(form, run: method(:remember_choices))
        Commands::Response.new(id: command, kind: :needs,
                               text: "#{form.command.to_s.tr("_", " ").capitalize}: " \
                                     "#{keys.map { |key| Parameters.fetch(key)[:flag] }.join(", ")} " \
                                     "— enter and press Run.")
      end

      # What Run does for a form that only records a choice: puts the values in
      # the document and says what was kept.
      def remember_choices(values)
        values.each { |key, value| @document.set(key, value) }
        "Kept #{values.map { |key, value| "#{key} #{value}" }.join(", ")}."
      end

      # :call-seq:
      #   ask_command(id) -> Commands::Response
      #
      # Opens a command's window: the form it needs, prefilled from what is
      # open, and a Run that carries the command out and shows its answer.
      def ask_command(id)
        id = id.to_sym
        form = Windows.for(id).form(id, @document)
        # A window that asks for nothing has nothing to show: it answers at
        # once, the way the command line does.
        return run_and_show(id) if form.fields.empty?

        show_form(form, run: ->(values) { run_command(id, values) })
        Commands::Response.new(id: id, kind: :needs,
                               text: "#{id.to_s.tr("_", " ").capitalize}: " \
                                     "#{form.needs || "press Run"}.")
      end

      # Runs a command that asks for nothing and shows what it answered.
      def run_and_show(id)
        text = run_command(id, {})
        Commands::Response.new(id: id, kind: :shown, text: text)
      end

      # Carries out a command and shows what it answered. An error the domain
      # layer raised is shown as the sentence it wrote: it says what to do
      # next, which a backtrace does not.
      #
      # Anything else is caught here too, and named rather than re-raised. A
      # Ruby exception that leaves a GTK signal handler does not land in a
      # console where anyone can read it: it takes the process down with a
      # segmentation fault, which is what an unknown primer purpose typed into
      # a window did until v3.4.0. A window that cannot answer says so; a
      # window that disappears has lost the user's work.
      def run_command(id, values)
        return run_wizard(values) if id == :wizard

        windows = Windows.for(id)
        if windows.long?(id, @document)
          start_work(windows.label(id)) { |token| windows.run(id, @document, values, token) }
          return "#{windows.label(id)}… press Cancel to stop it."
        end

        result = windows.run(id, @document, values)
        show_result(result)
        # A command that ranked candidates has changed what the document
        # holds, and the table under the sequence shows the document.
        @guides = @document.guides
        refresh_work_area
        result.summary
      rescue RbBioLab::Error => e
        e.message
      rescue StandardError => e
        "#{windows ? windows.label(id) : id} could not run: #{e.message} (#{e.class}). " \
        "Nothing was changed."
      end

      # The wizard walks the plan's steps rather than showing it as a table,
      # so it opens on the plan the form just built.
      def run_wizard(values)
        plan = DesignWindows.plan(@document, values)
        show_wizard(plan)
        "Wizard open on #{plan.gene}: #{plan.strategies.length} strategy(ies) ranked."
      end

      # :call-seq:
      #   enter(key, text) -> value
      #
      # Types into a field of the form on screen, as a user does, and returns
      # what the form made of it. Raises when no form is showing, because a
      # scenario that types into nothing should fail rather than pass quietly.
      def enter(key, text)
        raise Error, "no form is showing" unless @form

        widget = @form_widgets[key.to_sym] or
          raise UnknownComponentError, "the form does not ask for #{key.inspect}"
        apply_to_widget(widget, text)
        @form.set(key, text)
      end

      # :call-seq:
      #   submit_form -> object
      #
      # Presses the form's Run button, as a user does.
      def submit_form
        raise Error, "no form is showing" unless @form

        @form_run_button.signal_emit("clicked")
        @last_response
      end

      # :call-seq:
      #   show_result(result) -> Gtk::Widget
      #
      # Shows a command's answer: a table under its headings, a report line by
      # line, a sequence in the monospace face, or a refusal, which is shown as
      # a refusal and never as an ordinary answer.
      def show_result(result)
        @result = result
        return show_safety_refusal_lines(result) if result.refusal?

        panel = Gtk::Box.new(:vertical, 4)
        panel.name = MainWindow::WIDGET_IDS[:result]
        %i[margin_top margin_start margin_end].each { |margin| panel.send("#{margin}=", 16) }
        panel.append(heading(result.title))
        append_body(panel, result)
        result.notes.each { |note| panel.append(line(note)) }
        @result_panel = host(panel)
      end

      private

      # The rows of an answer, in the shape its kind calls for.
      def append_body(panel, result)
        case result.kind
        when :table
          table_lines(result).each { |text| panel.append(monospace(text)) }
        when :sequence
          result.lines.each { |bases| panel.append(monospace(bases)) }
        else
          result.lines.each { |text| panel.append(line(text)) }
        end
      end

      # A table as lines, each column as wide as its widest cell, heading
      # included — a heading in one face above rows in another lines up with
      # nothing, which is how a table stops being readable.
      def table_lines(result)
        rows = [result.columns, *result.rows].map { |row| row.map(&:to_s) }
        widths = rows.first.each_index.map { |index| rows.map { |row| row[index].to_s.length }.max }
        rows.map do |row|
          row.each_with_index.map { |cell, index| cell.ljust(widths[index]) }.join("  ").rstrip
        end
      end

      # A refusal, through the window's own refusal panel, so that it looks
      # like what it is.
      def show_safety_refusal_lines(result)
        show_report(result.title, result.lines)
      end

      # One field: its label and the widget its kind calls for.
      def build_field(form, field)
        row = Gtk::Box.new(:horizontal, 8)
        row.append(line("#{field[:flag]} — #{field[:help]}"))
        widget = build_widget(form, field)
        (@form_widgets ||= {})[field[:key]] = widget
        row.append(widget)
        row
      end

      # The widget a kind of parameter is entered with.
      def build_widget(form, field)
        case field[:kind]
        when :flag then build_check(form, field)
        when :choice then build_choice(form, field)
        else build_entry(form, field)
        end
      end

      # A check button, for a parameter that is simply so or not so.
      def build_check(form, field)
        check = Gtk::CheckButton.new
        check.active = form.value(field[:key]) ? true : false
        check.signal_connect("toggled") { form.set(field[:key], check.active?) }
        check
      end

      # A drop-down, for a parameter whose declaration lists what it allows.
      def build_choice(form, field)
        combo = Gtk::ComboBoxText.new
        Array(form.choices(field[:key])).each { |choice| combo.append_text(choice.to_s) }
        combo.signal_connect("changed") { form.set(field[:key], combo.active_text) }
        current = form.value(field[:key])
        combo.active = Array(form.choices(field[:key])).map(&:to_s).index(current.to_s) || 0
        combo
      end

      # A text entry, for everything else. What the text means — a number, a
      # list, NAME=VALUE pairs — is the parameter's business, not the field's.
      def build_entry(form, field)
        entry = Gtk::Entry.new
        entry.placeholder_text = field[:arg].to_s
        entry.text = form.value(field[:key]).to_s
        entry.signal_connect("changed") do
          form.set(field[:key], entry.text)
        rescue ValidationError => e
          @status_label&.text = remember(e.message)
        end
        entry
      end

      # The Run button, which says what is still missing rather than running
      # with a value the command would have had to invent.
      def build_run_button(form, run)
        button = Gtk::Button.new(label: remember("Run"))
        button.halign = :start
        button.signal_connect("clicked") do
          @last_response = if form.complete?
                             Commands::Response.new(id: form.command, kind: :shown,
                                                    text: run ? run.call(form.values).to_s : form.values.to_s)
                           else
                             Commands::Response.new(id: form.command, kind: :needs,
                                                    text: "#{form.command}: #{form.needs}")
                           end
          @status_label&.text = remember(@last_response.text)
        end
        @form_run_button = button
      end

      # A drop-down is set by the position of the entry, which is the only way
      # GTK offers; an entry it does not hold leaves it where it was.
      def select_choice(combo, text)
        index = Array(@form.choices(@form_widgets.key(combo))).map(&:to_s).index(text.to_s)
        combo.active = index if index
      end

      # Puts a value into a widget, so that what the scenario typed is what the
      # screenshot shows.
      def apply_to_widget(widget, text)
        case widget
        when Gtk::CheckButton then widget.active = text ? true : false
        when Gtk::ComboBoxText then select_choice(widget, text)
        else widget.text = text.to_s
        end
      end
    end
  end
end
