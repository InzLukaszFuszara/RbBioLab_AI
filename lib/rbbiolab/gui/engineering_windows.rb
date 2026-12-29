# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "form"
require_relative "result"

module RbBioLab
  module Gui
    # The windows of effector engineering, added in v2.6.0: the domains an
    # editor is built from, a fusion laid out against the cargo budget, a split
    # across two vectors, the switch that ends the exposure, what the sequence
    # says about solubility, and the coding sequence that will be ordered.
    #
    # What these windows hold to:
    #
    # * **No protein sequence is shown, because none ships.** The domains window
    #   lists a length, a source and a licence, and says in the window that the
    #   sequence comes from the user's own file. A fusion with nothing loaded is
    #   reported as a layout and a length, never as an assembled construct.
    # * **Domain order is stated on every layout.** A deaminase N-terminal to
    #   the nickase is a different editor, and the window says so rather than
    #   letting the arrangement look like a formatting choice.
    # * **A split point inside a domain is a warning, not a silent answer**, and
    #   a published point is trusted over this application's own boundary table.
    # * **Off is a measurement.** The switches window never reports an editor as
    #   absent because a ligand was withdrawn, and lists what has to be measured
    #   instead.
    # * **Nothing here predicts folding.** The solubility window reports a pI, a
    #   charge and hydrophobic windows, and says in the window that no ΔΔG is
    #   calculated and why.
    module EngineeringWindows
      # What each command asks for, and whether it can run without it.
      ASKS = {
        domains: { keys: %i[domain], required: [] },
        fusion: { keys: %i[nuclease effector linker tags control_method effector_first delivery],
                  required: %i[nuclease] },
        split: { keys: %i[nuclease position intein], required: %i[nuclease] },
        switches: { keys: %i[control_method duration], required: [] },
        solubility: { keys: %i[residues buffer_ph], required: %i[residues] },
        coding: { keys: %i[coding upstream enzymes], required: %i[coding] }
      }.freeze

      # The default arrangement each window starts from, where leaving a field
      # empty would otherwise answer for the user.
      DEFAULTS = { fusion: { linker: :XTEN }, split: { intein: :"Npu DnaE" } }.freeze

      module_function

      # Whether this module runs a command.
      def runs?(id) = ASKS.key?(id.to_sym)

      # What the window says is running while a command runs.
      def label(id)
        { domains: "Editor domains", fusion: "Fusion layout", split: "Split the editor",
          switches: "Turn the editor off", solubility: "Solubility and charge",
          coding: "Coding sequence" }.fetch(id.to_sym, id.to_s.capitalize)
      end

      # Optimising a 4 kb coding sequence is the one piece of work here that
      # takes long enough to show progress for.
      def long?(id, _document) = id.to_sym == :coding

      # The form a command's window shows, prefilled from what is open.
      def form(id, document)
        asks = ASKS.fetch(id.to_sym)
        form = Form.new(id.to_sym, asks[:keys], required: asks[:required])
        asks[:keys].each do |key|
          value = document[key] || DEFAULTS.dig(id.to_sym, key)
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

      # +domains+: what an editor is built from, with each part's terms.
      def run_domains(_document, values)
        domains = Effector::Domains
        listed = values[:domain].to_s.empty? ? domains.all : [domains[values[:domain]]]
        rows = listed.map do |domain|
          [domain.name.to_s, domain.role.to_s, domain.residues.to_s, domain.label,
           domain.licence, domain.loaded? ? "loaded" : "not loaded"]
        end
        Result.table("#{rows.length} domain(s)",
                     %w[NAME ROLE RESIDUES DOMAIN LICENCE SEQUENCE], rows,
                     notes: [domains::NO_SEQUENCE] + linker_notes(values))
      end

      # The linkers, listed under the domains unless one domain was asked for.
      def linker_notes(values)
        return [] unless values[:domain].to_s.empty?

        Effector::Domains::LINKERS.map do |name, linker|
          "#{name}, #{linker[:residues]} residues, #{linker[:rigidity]}: #{linker[:note]} " \
            "(#{linker[:citation]})"
        end
      end

      # +fusion+: the arrangement, its size, and what it can be delivered in.
      def run_fusion(_document, values)
        plan = Effector::Fusion.design(
          enzyme: values[:nuclease], effector: blank_to_nil(values[:effector]),
          linker: values[:linker] || :XTEN, tags: Array(values[:tags]),
          control: blank_to_nil(values[:control_method]),
          effector_first: values[:effector_first] ? true : false
        )
        rows = plan.elements.map do |element|
          [element.kind.to_s, element.name.to_s, element.residues.to_s, element.label.to_s]
        end
        Result.table(fusion_title(plan, values), %w[PART NAME RESIDUES DESCRIPTION], rows,
                     notes: route_note(plan, values) + plan.advice + plan.notes +
                            plan.claims.map(&:to_s))
      end

      # The title of a fusion answer, which says the size and what it fits.
      def fusion_title(plan, values)
        "#{plan} — #{plan.residues} residues, #{plan.coding_bases} bases" \
          "#{", effector N-terminal" if values[:effector_first]}"
      end

      # What one named delivery route makes of this construct.
      def route_note(plan, values)
        return ["Fits: #{plan.routes.join(", ")}."] if values[:delivery].to_s.empty?

        budget = Effector::Fusion.budget(values[:delivery])
        ["#{values[:delivery]}: #{plan.fits?(values[:delivery]) ? "fits" : "does not fit"}. " \
         "#{budget[:note]}"]
      end

      # +split+: the halves, and whether the cut falls where it should.
      def run_split(_document, values)
        plans = if values[:position]
                  [Effector::Split.plan(values[:nuclease], at: values[:position],
                                                           intein: values[:intein] || :"Npu DnaE")]
                else
                  Effector::Split.suggest(values[:nuclease],
                                          intein: values[:intein] || :"Npu DnaE")
                end
        rows = plans.flat_map { |plan| split_rows(plan) }
        Result.table(split_title(plans), %w[AT HALF RESIDUES BASES AAV POINT], rows,
                     notes: plans.flat_map { |plan| plan.warnings + plan.advice }.uniq +
                            plans.flat_map { |plan| plan.claims.map(&:to_s) }.uniq)
      end

      # One split plan's two rows.
      def split_rows(plan)
        plan.halves.map do |half|
          [plan.position.to_s, half.side.to_s, half.residues.to_s, half.coding_bases.to_s,
           half.fits?(:aav) ? "fits" : "too large",
           plan.published? ? "published" : "untested here"]
        end
      end

      # The title of a split answer.
      def split_title(plans)
        unsafe = plans.reject(&:safe?)
        return "#{plans.length} split point(s)" if unsafe.empty?

        "#{plans.length} split point(s); #{unsafe.length} fall inside a domain"
      end

      # +switches+: how the exposure ends, and what has to be measured.
      def run_switches(_document, values)
        if values[:control_method].to_s.empty?
          listed = Effector::Control.options
          rows = listed.map do |method|
            [method.name.to_s, method.kind.to_s, method.acts_on.to_s, method.onset,
             method.reversible ? "reversible" : "one way"]
          end
          return Result.table("#{rows.length} way(s) to control an editor",
                              %w[NAME KIND ACTS_ON ONSET REVERSIBLE], rows,
                              notes: [Effector::Control::OFF_IS_MEASURED])
        end
        switch_report(values)
      end

      # One control method, with what it needs and what to measure.
      def switch_report(values)
        answer = Effector::Control.plan(values[:control_method], duration_hours: values[:duration])
        method = answer[:method]
        Result.report(label(:switches),
                      ["#{method[:label]} (#{method[:kind]}, acts on #{method[:acts_on]})",
                       "onset #{method[:onset]}", "needs #{method[:needs]}", method[:note]] +
                      answer[:measurements],
                      notes: answer[:notes])
      end

      # +solubility+: the arithmetic the sequence supports, and no more.
      def run_solubility(_document, values)
        report = Effector::Properties.assess(residues_of(values[:residues]),
                                             buffer_ph: values[:buffer_ph] || 7.4)
        rows = report.patches.map do |patch|
          [patch.start.to_s, patch.finish.to_s, format("%.2f", patch.mean)]
        end
        Result.table("#{report.residues} residues, isoelectric point " \
                     "#{report.isoelectric_point.round(2)}, net charge " \
                     "#{report.charge_at.values.last.round(1)} at pH " \
                     "#{report.charge_at.keys.last}",
                     %w[FROM TO MEAN_HYDROPATHY], rows,
                     notes: report.notes + report.claims.map(&:to_s))
      end

      # +coding+: the sequence as it would be ordered, with what to look at.
      def run_coding(_document, values)
        review = Effector::Coding.review(residues_of(values[:coding]),
                                         avoid: Array(values[:enzymes]),
                                         context: blank_to_nil(values[:upstream]))
        rows = review[:splice_sites].map do |match|
          [match[:position].to_s, match[:kind].to_s, match[:motif], match[:label]]
        end
        Result.table(coding_title(review), %w[AT KIND MOTIF CONSENSUS], rows,
                     notes: review[:warnings] + [kozak_line(review[:kozak])] + review[:notes])
      end

      # The title of a coding answer, which has to say when the rewrite broke
      # the protein, because that is the one outcome that must stop the order.
      def coding_title(review)
        return "The rewrite changed the protein: do not use this sequence" unless
          review[:protein_unchanged]

        "#{review[:bases]} bases, #{review[:changes]} codon(s) changed, " \
          "#{review[:splice_sites].length} splice-motif match(es)"
      end

      # What the start context came to.
      def kozak_line(kozak)
        "Start context #{kozak[:context]}: " \
          "#{kozak[:matches] ? "matches" : "does not match"} the Kozak consensus; " \
          "G at +4 #{kozak[:g_at_plus_four] ? "present" : "absent"}. #{kozak[:note]}"
      end

      # A protein or coding sequence from the user's own file.
      def residues_of(path)
        File.read(path).lines.reject { |line| line.start_with?(">") }.join.gsub(/\s+/, "")
      end

      # An empty field means "not given", not an empty name.
      def blank_to_nil(value) = value.to_s.empty? ? nil : value
    end
  end
end
