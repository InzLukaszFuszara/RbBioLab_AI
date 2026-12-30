# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "json"

module RbBioLab
  class CLI
    # The notebook commands: +protocol+, +inventory+, +passages+, +register+,
    # +pipeline+, +trail+ and +report+.
    module Lab
      private

      # +protocol+: build or revise a versioned protocol and print its digest.
      def command_protocol(options)
        protocol = protocol_from(options)
        @out.puts("PROTOCOL    #{protocol.label}")
        @out.puts("STEPS       #{protocol.steps.length}, #{protocol.duration_min} min hands-on")
        @out.puts("SUPERSEDES  #{protocol.supersedes}") if protocol.supersedes
        protocol.steps.each do |step|
          mark = step.critical ? "*" : " "
          @out.puts("STEP      #{mark} #{step.number}. #{step.text}")
        end
        write_json(options[:output], protocol_hash(protocol)) if options[:output]
        @out.puts("NOTE        An experiment records this digest, so a later edit cannot change " \
                  "what was followed at the bench.")
      end

      # +inventory+: add to, take from or list the freezer.
      def command_inventory(options)
        inventory = inventory_from(options)
        apply_inventory_change(inventory, options) if options[:item] && options[:amount]
        inventory.items.each do |item|
          left = item[:opening].positive? ? format("%g %s", inventory.stock(item[:name]), item[:unit]) : "—"
          @out.puts(format("ITEM        %-28s %-11s %-12s %s", item[:name], item[:kind], left,
                           item[:location]))
        end
        inventory.low_stock.each do |entry|
          @out.puts("WARNING     #{entry[:name]} is down to #{format("%g", entry[:left])} " \
                    "#{entry[:unit]} of #{format("%g", entry[:opening])}")
        end
        inventory.expired.each { |entry| @out.puts("WARNING     #{entry[:name]} is #{entry[:status]}") }
        write_json(options[:inventory], inventory.to_h) if options[:inventory]
      end

      # +passages+: a lineage's passage history and what it does not support.
      def command_passages(options)
        lineage = lineage_from(options)
        current = lineage.passages.last
        summary = lineage.summary(current[:id])
        @out.puts("SAMPLE      #{summary[:name]} (#{summary[:cell_type]})")
        @out.puts("PASSAGE     #{summary[:passage]}")
        @out.puts("DOUBLINGS   #{summary[:doublings]} since the thaw, from the split ratios")
        limit = summary[:limit]
        @out.puts("LIMIT       #{limit[:passages]} passages — #{limit[:note]}") if limit
        summary[:warnings].each { |warning| @out.puts("WARNING     #{warning}") }
      end

      # +register+: the project's graph, and where it is incomplete.
      def command_register(options)
        project = project_from(options)
        summary = RbBioLab::Lab::Register.summary(project)
        summary.each { |key, value| @out.puts(format("%-11s %s", key.to_s.upcase, value)) }
        gaps = RbBioLab::Lab::Register.gaps(project)
        gaps.each { |gap| @out.puts("GAP         #{gap[:text]}") }
        return unless gaps.any? { |gap| gap[:kind] == :experiment_open }

        @out.puts("NOTE        An open experiment is not an error; it is an experiment still " \
                  "running.")
      end

      # +pipeline+: write a Nextflow or Snakemake workflow.
      def command_pipeline(options)
        name = options[:kind] or raise Error, "give --kind amplicon, off_target or sanger"
        plan = RbBioLab::Lab::Pipeline.plan(
          name, engine: (options[:workflow_engine] || :nextflow).to_sym,
                containers: options[:containers] || {}
        )
        paths = RbBioLab::Lab::Pipeline.write(plan, options[:output] || "pipeline")
        @out.puts("PIPELINE    #{plan.label} for #{plan.engine_spec[:label]}")
        plan.steps.each { |step| @out.puts("STEP        #{step.name} — #{step.tool}") }
        RbBioLab::Lab::Pipeline.container_lines(plan).each do |line|
          @out.puts("CONTAINER   #{line.delete_prefix("* ").gsub("`", "")}")
        end
        paths.each { |path| @out.puts("WROTE       #{path}") }
        @out.puts("NOTE        Nothing has been executed; these are the files a run needs.")
      end

      # +trail+: seal an audit trail, or verify a sealed one.
      def command_trail(options)
        if options[:seal]
          project = project_from(options)
          sealed = RbBioLab::Lab::Audit.seal(project.audit)
          path = options[:audit] || "audit.json"
          RbBioLab::Lab::Audit.write(sealed, path)
          @out.puts("SEALED      #{sealed.length} entries to #{path}")
          @out.puts("DIGEST      #{sealed.last[:digest]}")
        else
          path = options[:audit] or raise Error, "give --audit PATH, or --seal with --project"
          result = RbBioLab::Lab::Audit.verify(RbBioLab::Lab::Audit.read(path))
          @out.puts("ENTRIES     #{result[:entries]}")
          broken = "CHAIN       broken at entry #{result[:broken_at]}: #{result[:reason]}"
          @out.puts(result[:ok] ? "CHAIN       intact" : broken)
        end
        @out.puts("NOTE        A sealed trail shows a later change; it does not say who wrote the " \
                  "file, which would need a signature.")
      end

      # +report+: the chain for one experiment, as HTML or PDF.
      def command_report(options)
        project = project_from(options)
        experiment = options[:experiment] || project.experiments.first&.fetch(:id) or
          raise Error, "the project has no experiments"
        document = RbBioLab::Lab::Report.build(
          project, experiment_id: experiment, protocol: options[:protocol] && protocol_from(options),
                   audit: RbBioLab::Lab::Audit.seal(project.audit)
        )
        path = options[:output] || "report.#{options[:format] || "html"}"
        write_report(document, path, options[:format] || File.extname(path).delete(".") || "html")
        @out.puts("REPORT      #{document.title}")
        document.empty_sections.each { |key| @out.puts("MISSING     #{key} is not on record") }
        @out.puts("WROTE       #{path}")
      end

      # A protocol as plain data, for a JSON file.
      def protocol_hash(protocol)
        protocol.to_h.merge(steps: protocol.steps.map(&:to_h),
                            materials: protocol.materials.map(&:to_h))
      end

      # The protocol named by --protocol, revised when --revise is given.
      def protocol_from(options)
        path = options[:protocol] or raise Error, "give --protocol PATH"
        attributes = JSON.parse(File.read(path), symbolize_names: true)
        built = RbBioLab::Lab::Protocol.build(
          name: attributes.fetch(:name), steps: attributes.fetch(:steps),
          materials: attributes[:materials] || [], notes: attributes[:notes]
        )
        return built unless options[:revise]

        previous = JSON.parse(File.read(options[:revise]), symbolize_names: true)
        RbBioLab::Lab::Protocol.revise(restore_protocol(previous), steps: attributes.fetch(:steps))
      end

      # A protocol version read back from a file written by +protocol+.
      def restore_protocol(attributes)
        RbBioLab::Lab::Protocol.build(
          name: attributes.fetch(:name), steps: attributes.fetch(:steps),
          materials: attributes[:materials] || [], notes: attributes[:notes],
          version: attributes[:version] || 1, supersedes: attributes[:supersedes]
        )
      end

      # The inventory named by --inventory, or an empty one.
      def inventory_from(options)
        inventory = RbBioLab::Lab::Inventory.new
        path = options[:inventory]
        return inventory unless path && File.file?(path)

        JSON.parse(File.read(path), symbolize_names: true).fetch(:items).each do |item|
          inventory.items << item.merge(kind: item[:kind].to_sym)
        end
        inventory
      end

      # Adds to or takes from an item, as --consume asks.
      def apply_inventory_change(inventory, options)
        if options[:consume]
          inventory.consume(name: options[:item], amount: options[:amount], used_for: options[:experiment])
        elsif inventory.find(options[:item])
          inventory.restock(name: options[:item], amount: options[:amount], lot: options[:lot])
        else
          inventory.add(kind: (options[:kind] || :reagent).to_sym, name: options[:item],
                        amount: options[:amount], unit: options[:unit] || "ul",
                        location: options[:location] || "unrecorded", lot: options[:lot],
                        expires_on: options[:expires_on])
        end
      end

      # A lineage built from --passage and --passages.
      def lineage_from(options)
        lineage = RbBioLab::Lab::Sample::Lineage.new(
          name: options[:name] || "sample", cell_type: (options[:cell_type] || :hek293t).to_sym
        )
        current = lineage.thaw(passage: options[:passage] || 1, vial: options[:lot])
        (options[:passages] || []).each do |ratio|
          current = lineage.split(from: current[:id], ratio: ratio)
        end
        lineage
      end

      # The project named by --project.
      def project_from(options)
        path = options[:project] or raise Error, "give --project PATH"
        RbBioLab::Project.load(path)
      end

      # Writes a report in the format asked for.
      def write_report(document, path, format)
        case format.to_s
        when "html" then RbBioLab::Lab::Report.html(document, path)
        when "pdf" then RbBioLab::Lab::Report.pdf(document, path)
        else raise Error, "unknown report format #{format.inspect}: html or pdf"
        end
      end

      # Writes a hash as pretty JSON.
      def write_json(path, hash)
        File.write(path, "#{JSON.pretty_generate(hash)}\n")
        path
      end
    end
  end
end
