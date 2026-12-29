# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "form"
require_relative "result"

module RbBioLab
  module Gui
    # The windows that belong to the application itself rather than to a
    # domain: the reference-data cache, the capabilities report, the
    # preferences and About; and the four windows that write the project's own
    # record — applying a patient's variants to a guide set, adding a
    # construct, adding an experiment, and reading the project's audit trail.
    #
    # With these, every command the ribbon offers carries out its work.
    #
    # What these windows hold to:
    #
    # * **Preferences change this session and the project, and nothing else.**
    #   Nothing here edits a file outside the project or the cache directory
    #   the user named.
    # * **Adding a construct goes through `Project#add_construct`**, which
    #   enforces the safety gate, so a refused design is refused here too.
    # * **The audit window reads the trail; it never writes one.** A seal shows
    #   that a trail was changed and still does not say who changed it.
    # * **Capabilities reports what was found, never what is hoped for**: the
    #   renderer says it drew on the CPU where it did.
    module SystemWindows
      # What each command asks for, and whether it can run without it.
      ASKS = {
        cache_status: { keys: %i[cache_dir offline], required: [] },
        capabilities: { keys: [], required: [] },
        preferences: { keys: %i[cache_dir offline nuclease assembly], required: [] },
        about: { keys: [], required: [] },
        apply_variants: { keys: %i[variants sample gene nuclease max_mismatches],
                          required: %i[variants] },
        add_construct: { keys: %i[name kind notes], required: %i[name] },
        add_experiment: { keys: %i[construct title protocol], required: %i[construct title] },
        audit_trail: { keys: %i[project audit seal], required: [] }
      }.freeze

      # The keys a trail row shows in its own columns, so the detail column
      # does not repeat them.
      IGNORED_IN_SUMMARY = %i[at recorded_at event kind digest previous_digest].freeze

      module_function

      # Whether this module runs a command.
      def runs?(id) = ASKS.key?(id.to_sym)

      # What the window says is running while a command runs.
      def label(id)
        { cache_status: "Cache", about: "About", apply_variants: "Apply variants",
          add_construct: "Add construct", add_experiment: "Add experiment",
          audit_trail: "Audit trail" }.fetch(id.to_sym, id.to_s.capitalize)
      end

      # Nothing here reads a genome or goes to the network.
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

      # Carries out a command with what the form holds.
      def run(id, document, values, _token = nil)
        send("run_#{id}", document, values)
      rescue SafetyRefusal => e
        Result.refusal("Refused: #{label(id)}", e.reasons)
      end

      # +cache+: every reference source with its licence, whether its terms
      # restrict it, and what of it is held locally. The licence column is the
      # point of this window: a source that restricts redistribution is listed
      # with the restriction, not quietly used.
      def run_cache_status(_document, values)
        cache = Data::Cache.new(root: values[:cache_dir], offline: values[:offline])
        held = cache.entries.group_by { |entry| entry[:source].to_s }
        rows = Data::Source.all.map do |source|
          [source.title, source.licence, source.restricted? ? "restricted" : "",
           held.fetch(source.name.to_s, []).length]
        end
        Result.table("#{Data::Source.all.length} source(s), #{cache.entries.length} " \
                     "cached entry(ies), #{cache.size} bytes",
                     %w[SOURCE LICENCE TERMS CACHED], rows,
                     notes: ["Cache: #{cache.root}", "Offline: #{cache.offline}",
                             "#{Data::Source.all.count(&:restricted?)} source(s) restricted " \
                             "by their terms."] +
                            cache.attributions +
                            (if cache.entries.empty?
                               ["Nothing is cached yet — reference data " \
                                "is fetched on first use."]
                             else
                               []
                             end))
      end

      # +capabilities+: what this installation actually found, which is not
      # always what it would like to report. The renderer says where it drew.
      def run_capabilities(_document, _values)
        caps = RbBioLab.capabilities
        rows = [["version", caps[:version]],
                ["native", caps[:native][:native] ? caps[:native][:library] : "ruby fallback"],
                ["render", "#{caps[:render][:backend]} — #{caps[:render][:name]}"],
                ["vulkan", caps[:vulkan][:reason]],
                ["gui", caps[:gui] ? "gtk4 available" : "gtk4 not installed"]]
        Result.table("rbbiolab #{caps[:version]}", ["PART", "WHAT WAS FOUND"], rows,
                     notes: ["Each line is what this installation found when it looked, " \
                             "not what it supports in principle."])
      end

      # +preferences+: the settings a session keeps. They change this session
      # and nothing outside it.
      def run_preferences(document, values)
        %i[cache_dir offline nuclease assembly].each do |key|
          document.set(key, values[key]) unless values[key].nil?
        end
        rows = %i[cache_dir offline nuclease assembly].map do |key|
          [key, document[key].nil? ? "(default)" : document[key].to_s]
        end
        Result.table("Preferences", %w[SETTING VALUE], rows,
                     notes: ["These settings last for this session and travel with the " \
                             "project you save. Nothing outside the project or the cache " \
                             "directory is written.",
                             "Plug-in registries: " \
                             "#{Plugins.points.map(&:name).join(", ")} at API " \
                             "#{Plugins::API_VERSION}."])
      end

      # +version+: what this is, what it is licensed under, and what it is not
      # for.
      def run_about(_document, _values)
        Result.report("RbBioLab AI #{RbBioLab::VERSION}",
                      ["Code licensed under GPL-3.0-or-later.",
                       "Documentation and content licensed under CC BY-SA 4.0.",
                       "Plug-in API version #{Plugins::API_VERSION}."],
                      notes: ["RESEARCH USE ONLY. Nothing here has been validated or approved " \
                              "for use in humans, it is not medical advice, and it must not be " \
                              "used to treat anyone."])
      end

      # +guides --variants+: the guides that a patient's own variants change.
      # A guide whose site a variant falls in is reported, because designing
      # against the reference and dosing the patient is how a guide misses.
      def run_apply_variants(document, values)
        sequence = document.sequence or
          raise Error, "open a sequence first: Home ▸ Open FASTA"
        variants = read_variants(document, values)
        finder = Design::GuideFinder.new
        guides = finder.candidates(sequence,
                                   nuclease: values[:nuclease] || document[:nuclease] ||
                                             "SpCas9")
        assessed = finder.apply_variants(guides, variants, chromosome: document[:chromosome],
                                                           sample: values[:sample])
        rows = assessed.map do |item|
          [item.guide.start + 1, item.guide.spacer.to_s, item.status,
           Array(item.variants).length, Array(item.reasons).join("; ")]
        end
        changed = assessed.count { |item| item.status != :valid }
        Result.table("#{changed} of #{assessed.length} candidate(s) changed by this patient",
                     %w[AT GUIDE STATE VARIANTS WHY], rows,
                     notes: ["#{variants.length} variant(s) read",
                             "An invalidated candidate is shown, never dropped: a guide " \
                             "designed against the reference and used on this patient is how " \
                             "a guide misses.",
                             "#{assessed.count(&:allele_specific?)} candidate(s) could be " \
                             "allele-specific, because a heterozygous variant matches one " \
                             "allele and not the other."])
      end

      # The patient's variants: the file the form named, or the ones already
      # loaded into the window.
      def read_variants(document, values)
        return document.variants if values[:variants].nil?

        document.open(:vcf, values[:variants]).variants
      end

      # Adds a construct to the open project. It goes through the project's own
      # method, so the safety gate decides, here as everywhere.
      def run_add_construct(document, values)
        project = document.project or
          raise Error, "open or create a project first: Home ▸ New"
        construct = project.add_construct(name: values[:name], kind: values[:kind] || "plasmid",
                                          sequence: document.sequence&.to_s,
                                          notes: values[:notes])
        Result.report("Added #{construct[:name]}",
                      ["Kind: #{construct[:kind]}", "Id: #{construct[:id]}",
                       "Constructs in the project: #{project.constructs.length}"],
                      notes: ["Save the project to keep it: Home ▸ Save."])
      end

      # Adds an experiment against one of the project's constructs.
      def run_add_experiment(document, values)
        project = document.project or
          raise Error, "open or create a project first: Home ▸ New"
        construct = find_construct(project, values[:construct])
        experiment = project.add_experiment(construct_id: construct[:id], title: values[:title],
                                            protocol: values[:protocol])
        Result.report("Added #{experiment[:title]}",
                      ["Construct: #{construct[:name]}", "Id: #{experiment[:id]}",
                       "Experiments in the project: #{project.experiments.length}"],
                      notes: ["An experiment with no conclusion is one still running, not an " \
                              "error.", "Save the project to keep it: Home ▸ Save."])
      end

      # The construct a window was pointed at, by id or by name.
      def find_construct(project, named)
        project.constructs.find { |item| item[:id] == named || item[:name] == named } ||
          raise(Error, "the project holds no construct called #{named.inspect}")
      end

      # +trail+ from the Safety tab: the project's own audit trail, read or
      # sealed. A seal shows a later change and still does not say who made it.
      def run_audit_trail(document, values)
        entries = trail_entries(document, values)
        rows = entries.last(50).map do |entry|
          [entry[:at] || entry[:recorded_at], (entry[:event] || entry[:kind]).to_s,
           summarise(entry)]
        end
        Result.table("#{entries.length} entry(ies)", %w[WHEN WHAT DETAIL], rows,
                     notes: trail_notes(document, values, entries))
      end

      # The entries a trail window reads: a file if one was named, otherwise
      # the open project's own trail.
      def trail_entries(document, values)
        return Lab::Audit.read(values[:audit]) if values[:audit] && File.exist?(values[:audit])

        project = document.project or
          raise Error, "open a project, or give the audit file to read"
        project.audit
      end

      # What the window says about the trail it just read, and about sealing.
      def trail_notes(document, values, entries)
        notes = ["A sealed trail shows a later change; it does not say who wrote the file, " \
                 "which would need a signature."]
        return notes unless values[:seal]

        sealed = Lab::Audit.seal(document.project&.audit || entries)
        path = values[:audit] || "audit.json"
        Lab::Audit.write(sealed, path)
        ["Sealed #{sealed.length} entry(ies) to #{path}",
         "Digest: #{sealed.last[:digest]}"] + notes
      end

      # One line of what an entry recorded, without replaying the whole of it.
      def summarise(entry)
        entry.except(*IGNORED_IN_SUMMARY)
             .map { |key, value| "#{key}: #{value}" }.join(", ")
      end
    end
  end
end
