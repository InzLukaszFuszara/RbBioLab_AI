# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "json"
require_relative "form"
require_relative "result"

module RbBioLab
  module Gui
    # The windows of the Notebook tab: the protocol editor, the inventory, the
    # passage history, the project register, the pipeline writer, the audit
    # trail and the report export.
    #
    # What the notebook windows are careful about:
    #
    # * **A protocol version is identified by the digest of its content**, and
    #   the window shows that digest, because an experiment records it: a
    #   later edit cannot change what was followed at the bench.
    # * **Stock is the sum of its movements.** The window never writes a
    #   number over the running total.
    # * **Passages are counted in population doublings** from the split
    #   ratios, not from the passage number.
    # * **A sealed trail shows that it was changed, and never who changed
    #   it.** Saying who would need a signature, which this does not have.
    # * **Nothing is executed from a window.** The pipeline writer writes the
    #   files a run needs and says so.
    module NotebookWindows
      # What each command asks for, and whether it can run without it.
      ASKS = {
        protocol: { keys: %i[protocol revise output], required: %i[protocol] },
        inventory: { keys: %i[inventory item amount consume kind unit location lot expires_on
                              experiment],
                     required: [] },
        passages: { keys: %i[name cell_type passage passages], required: [] },
        register: { keys: %i[project], required: [] },
        pipeline: { keys: %i[kind workflow_engine containers output], required: %i[kind] },
        trail: { keys: %i[audit seal project], required: [] },
        export_report: { keys: %i[project experiment protocol format output], required: [] }
      }.freeze

      module_function

      # Whether this module runs a command.
      def runs?(id) = ASKS.key?(id.to_sym)

      # What the window says is running while a command runs.
      def label(id) = id.to_s.tr("_", " ").capitalize

      # Everything here is a file read or written in a moment.
      def long?(_id, _document) = false

      # The form a command's window shows, prefilled from what is open.
      def form(id, document)
        asks = ASKS.fetch(id.to_sym)
        form = Form.new(id.to_sym, asks[:keys], required: asks[:required])
        asks[:keys].each do |key|
          value = document[key]
          form.set(key, value) unless value.nil?
        end
        form
      end

      # :call-seq:
      #   NotebookWindows.run(id, document, values) -> Result
      #
      # Carries out a command with what the form holds.
      def run(id, document, values, _token = nil)
        send("run_#{id}", document, values)
      rescue SafetyRefusal => e
        Result.refusal("Refused: #{label(id)}", e.reasons)
      end

      # The project a notebook window works on: the one the window has open,
      # or the file the form names.
      def project(document, values)
        return RbBioLab::Project.load(values[:project]) if values[:project]

        document.project || raise(Error, "open a project first: Home ▸ Open project")
      end

      # +protocol+: the steps, and the digest that identifies this version.
      def run_protocol(_document, values)
        protocol = protocol_from(values)
        rows = protocol.steps.map do |step|
          [step.number, step.critical ? "critical" : "", step.text]
        end
        write_protocol(protocol, values[:output]) if values[:output]
        Result.table("#{protocol.label} — #{protocol.steps.length} step(s), " \
                     "#{protocol.duration_min} min hands-on",
                     %w[STEP WHEN WHAT], rows, notes: protocol_notes(protocol, values))
      end

      # The protocol the form named, revised where it named a previous one.
      def protocol_from(values)
        attributes = JSON.parse(File.read(values[:protocol]), symbolize_names: true)
        built = RbBioLab::Lab::Protocol.build(
          name: attributes.fetch(:name), steps: attributes.fetch(:steps),
          materials: attributes[:materials] || [], notes: attributes[:notes]
        )
        return built unless values[:revise]

        previous = JSON.parse(File.read(values[:revise]), symbolize_names: true)
        RbBioLab::Lab::Protocol.revise(restore_protocol(previous), steps: attributes.fetch(:steps))
      end

      # A version read back from a file this window wrote.
      def restore_protocol(attributes)
        RbBioLab::Lab::Protocol.build(
          name: attributes.fetch(:name), steps: attributes.fetch(:steps),
          materials: attributes[:materials] || [], notes: attributes[:notes],
          version: attributes[:version] || 1, supersedes: attributes[:supersedes]
        )
      end

      # Writes the version out, so that an experiment can record its digest.
      def write_protocol(protocol, path)
        data = protocol.to_h.merge(steps: protocol.steps.map(&:to_h),
                                   materials: protocol.materials.map(&:to_h))
        File.write(path, JSON.pretty_generate(data))
      end

      # What goes under a protocol: the digest, and why it is there.
      def protocol_notes(protocol, values)
        notes = []
        notes << "Supersedes #{protocol.supersedes}" if protocol.supersedes
        notes << "Wrote #{values[:output]}" if values[:output]
        notes << "An experiment records this version's digest, so a later edit cannot change " \
                 "what was followed at the bench."
        notes
      end

      # +inventory+: the freezer, with stock as the sum of its movements.
      def run_inventory(_document, values)
        inventory = inventory_from(values)
        apply_change(inventory, values) if values[:item] && values[:amount]
        rows = inventory.items.map do |item|
          left = if item[:opening].positive?
                   format("%g %s", inventory.stock(item[:name]),
                          item[:unit])
                 else
                   "—"
                 end
          [item[:name], item[:kind], left, item[:location]]
        end
        File.write(values[:inventory], JSON.pretty_generate(inventory.to_h)) if values[:inventory]
        Result.table("#{inventory.items.length} item(s)", %w[ITEM KIND LEFT WHERE], rows,
                     notes: inventory_notes(inventory))
      end

      # The freezer as the file holds it, or an empty one.
      def inventory_from(values)
        inventory = RbBioLab::Lab::Inventory.new
        path = values[:inventory]
        return inventory unless path && File.file?(path)

        JSON.parse(File.read(path), symbolize_names: true).fetch(:items).each do |item|
          inventory.items << item.merge(kind: item[:kind].to_sym)
        end
        inventory
      end

      # Adds to or takes from an item, as the form asked.
      def apply_change(inventory, values)
        if values[:consume]
          inventory.consume(name: values[:item], amount: values[:amount],
                            used_for: values[:experiment])
        elsif inventory.find(values[:item])
          inventory.restock(name: values[:item], amount: values[:amount], lot: values[:lot])
        else
          inventory.add(kind: (values[:kind] || :reagent).to_sym, name: values[:item],
                        amount: values[:amount], unit: values[:unit] || "ul",
                        location: values[:location] || "unrecorded", lot: values[:lot],
                        expires_on: values[:expires_on])
        end
      end

      # What the freezer is short of, and what has gone off.
      def inventory_notes(inventory)
        low = inventory.low_stock.map do |entry|
          "#{entry[:name]} is down to #{format("%g", entry[:left])} #{entry[:unit]} of " \
            "#{format("%g", entry[:opening])}"
        end
        low + inventory.expired.map { |entry| "#{entry[:name]} is #{entry[:status]}" } +
          ["Stock is the sum of the movements recorded, never a number written over them."]
      end

      # +passages+: the doublings since the thaw, from the split ratios. A
      # passage number counts splits; doublings count cells.
      def run_passages(_document, values)
        lineage = lineage_from(values)
        summary = lineage.summary(lineage.passages.last[:id])
        lines = ["Passage #{summary[:passage]}",
                 "#{summary[:doublings]} population doubling(s) since the thaw, " \
                 "from the split ratios"]
        limit = summary[:limit]
        lines << "Limit: #{limit[:passages]} passages — #{limit[:note]}" if limit
        Result.report("#{summary[:name]} (#{summary[:cell_type]})", lines,
                      notes: summary[:warnings])
      end

      # The lineage the form described.
      def lineage_from(values)
        lineage = RbBioLab::Lab::Sample::Lineage.new(
          name: values[:name] || "sample", cell_type: (values[:cell_type] || :hek293t).to_sym
        )
        current = lineage.thaw(passage: values[:passage] || 1, vial: values[:lot])
        Array(values[:passages]).each do |ratio|
          current = lineage.split(from: current[:id], ratio: ratio)
        end
        lineage
      end

      # +register+: the project's graph, and where it is incomplete. An open
      # experiment is not an error; it is an experiment still running.
      def run_register(document, values)
        project = project(document, values)
        summary = RbBioLab::Lab::Register.summary(project)
        gaps = RbBioLab::Lab::Register.gaps(project)
        rows = summary.map { |key, value| [key.to_s, value] }
        notes = gaps.map { |gap| "Gap: #{gap[:text]}" }
        if gaps.any? { |gap| gap[:kind] == :experiment_open }
          notes << "An open experiment is not an error; it is an experiment still running."
        end
        Result.table(project.name.to_s, %w[WHAT COUNT], rows, notes: notes)
      end

      # +pipeline+: the files a run needs. Nothing is executed from here, and
      # every container image is pinned by digest.
      def run_pipeline(_document, values)
        plan = RbBioLab::Lab::Pipeline.plan(values[:kind],
                                            engine: (values[:workflow_engine] || :nextflow).to_sym,
                                            containers: values[:containers] || {})
        paths = RbBioLab::Lab::Pipeline.write(plan, values[:output] || "pipeline")
        lines = plan.steps.map { |step| "#{step.name} — #{step.tool}" }
        lines += RbBioLab::Lab::Pipeline.container_lines(plan).map do |line|
          line.delete_prefix("* ").gsub("`", "")
        end
        Result.report("#{plan.label} for #{plan.engine_spec[:label]}", lines,
                      notes: paths.map { |path| "Wrote #{path}" } +
                             ["Nothing has been executed; these are the files a run needs."])
      end

      # +trail+: seal a trail, or verify one that was sealed. The window says
      # that a trail was changed; it never says who changed it, which would
      # need a signature this does not have.
      def run_trail(document, values)
        return seal_trail(document, values) if values[:seal]

        path = values[:audit] or raise Error, "give an audit file, or tick Seal with a project open"
        result = RbBioLab::Lab::Audit.verify(RbBioLab::Lab::Audit.read(path))
        state = result[:ok] ? "intact" : "broken at entry #{result[:broken_at]}: #{result[:reason]}"
        Result.report("#{result[:entries]} entries — chain #{state}",
                      ["Chain #{state}"], notes: [trail_note])
      end

      # Seals the open project's trail to a file.
      def seal_trail(document, values)
        sealed = RbBioLab::Lab::Audit.seal(project(document, values).audit)
        path = values[:audit] || "audit.json"
        RbBioLab::Lab::Audit.write(sealed, path)
        Result.report("Sealed #{sealed.length} entries to #{path}",
                      ["Digest: #{sealed.last[:digest]}"], notes: [trail_note])
      end

      # The line that keeps a seal from being read as a signature.
      def trail_note
        "A sealed trail shows a later change; it does not say who wrote the file, which " \
          "would need a signature."
      end

      # +report+: the chain behind one experiment, written out. A section with
      # nothing on record is named as missing rather than left out quietly.
      def run_export_report(document, values)
        project = project(document, values)
        experiment = values[:experiment] || project.experiments.first&.fetch(:id) ||
                     raise(Error, "this project has no experiments to report on")
        protocol = values[:protocol] && protocol_from(values)
        report = RbBioLab::Lab::Report.build(project, experiment_id: experiment,
                                                      protocol: protocol,
                                                      audit: RbBioLab::Lab::Audit.seal(
                                                        project.audit
                                                      ))
        path = values[:output] || "report.#{values[:format] || "html"}"
        write_report(report, path, values[:format] || File.extname(path).delete(".").to_s)
        Result.report(report.title,
                      report.empty_sections.map { |key| "Missing: #{key} is not on record" },
                      notes: ["Wrote #{path}"])
      end

      # Writes the report in the format asked for, through the project's own
      # writer — no gem is needed for either.
      def write_report(report, path, format)
        case format.to_s
        when "pdf" then RbBioLab::Lab::Report.pdf(report, path)
        when "html", "" then RbBioLab::Lab::Report.html(report, path)
        else raise Error, "unknown report format #{format.inspect}: html or pdf"
        end
      end
    end
  end
end
