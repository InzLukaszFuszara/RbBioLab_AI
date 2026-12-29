# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "form"
require_relative "result"

module RbBioLab
  module Gui
    # The windows of the immunogenicity module, added in v2.8.0: the peptide map
    # of a delivered protein, the neoantigens the edit created, the
    # substitutions that could remove an epitope, what the population already
    # carries, and the experiment that tests all of it.
    #
    # What these windows hold to:
    #
    # * **No binding score of this application's own.** Where no predictor is
    #   installed the window says so and gives the peptide list and the
    #   characterised epitopes instead of filling the gap. MHCflurry is
    #   Apache-2.0 and may be installed; NetMHCpan is a DTU academic licence and
    #   is not redistributable; neither ships here.
    # * **No prevalence, only studies.** The pre-existing immunity window shows
    #   every published figure with its assay and cohort, and says in the title
    #   where they disagree — for anti-SpCas9 antibodies the two careful studies
    #   differ twentyfold, and reporting either alone would be a false picture.
    # * **No statement that a construct is safe for a patient**, and no
    #   eligibility rule: a titre does not exclude a patient here, a protocol
    #   and a clinician do.
    # * **The HLA type stays local.** It is as personal as a genome and is
    #   handled the same way: no window offers to send it anywhere.
    # * **A negative ligandome result is not an absence**, and the window says
    #   what would be needed to make it one.
    module ImmunityWindows
      # What each command asks for, and whether it can run without it.
      ASKS = {
        epitopes: { keys: %i[residues mhc_class iedb hla predictor], required: %i[residues] },
        neoantigens: { keys: %i[residues proteome junction peptide_length],
                       required: %i[residues proteome] },
        deimmunise: { keys: %i[residues epitope], required: %i[residues epitope] },
        immunity: { keys: %i[antigen], required: [] },
        ligandome: { keys: %i[antigen mhc_class intended presented], required: [] }
      }.freeze

      # Where leaving a field empty would otherwise answer for the user.
      DEFAULTS = { epitopes: { mhc_class: "i" }, ligandome: { mhc_class: "i" } }.freeze

      module_function

      # Whether this module runs a command.
      def runs?(id) = ASKS.key?(id.to_sym)

      # What the window says is running while a command runs.
      def label(id)
        { epitopes: "Epitope map", neoantigens: "Neoantigens from the edit",
          deimmunise: "Remove an epitope", immunity: "Pre-existing immunity",
          ligandome: "Immunopeptidomics" }.fetch(id.to_sym, id.to_s.capitalize)
      end

      # Reading an IEDB export and enumerating the peptides of a 1,400-residue
      # protein is the work here worth showing progress for.
      def long?(id, _document) = %i[epitopes neoantigens].include?(id.to_sym)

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

      # +epitopes+: the peptide map, with the characterised epitopes marked.
      def run_epitopes(_document, values)
        known = values[:iedb].to_s.empty? ? [] : Immunogenicity::Epitopes.read_iedb(values[:iedb])
        answer = Immunogenicity::Epitopes.map(
          sequence_of(values[:residues]), epitopes: known,
                                          mhc_class: values[:mhc_class] || "i",
                                          predictor: predictor_of(values[:predictor])
        )
        rows = answer[:known].map do |entry|
          [entry[:sequence], "#{entry[:start]}-#{entry[:stop]}", entry[:allele].to_s,
           entry[:outcome].to_s, entry[:reference].to_s]
        end
        Result.table(epitope_title(answer), %w[PEPTIDE AT ALLELE OUTCOME REFERENCE], rows,
                     notes: answer[:notes] + Array(answer[:claims]).map { |claim| claim[:statement] })
      end

      # The title says how much of the answer is measurement and how much is a
      # list, because without a predictor it is all list.
      def epitope_title(answer)
        scored = if answer[:predicted]
                   ", scored by #{answer[:predicted][:predictor]}"
                 else
                   ", no predictor installed"
                 end
        "#{answer[:peptides]} peptide(s) of #{answer[:length]} residues, " \
          "#{answer[:known].length} characterised epitope(s)#{scored}"
      end

      # An installed predictor, or nil where the user named none.
      def predictor_of(name)
        return nil if name.to_s.empty?
        return name.to_sym if Immunogenicity::Predictors.installed?(name)

        raise UnknownComponentError,
              "no predictor #{name} is installed. Nothing that predicts peptide-MHC binding " \
              "ships with this application: MHCflurry is Apache-2.0 and can be installed, " \
              "NetMHCpan is a DTU academic licence and cannot be redistributed."
      end

      # +neoantigens+: what the edit created.
      def run_neoantigens(_document, values)
        answer = Immunogenicity::Neoantigens.assess(
          sequence_of(values[:residues]),
          reference: Immunogenicity::Neoantigens.read_proteome(values[:proteome]),
          junction: values[:junction], length: values[:peptide_length] || 9
        )
        rows = answer[:novel].first(50).map do |peptide|
          [peptide[:sequence], "#{peptide[:start]}-#{peptide[:stop]}",
           peptide[:spans_junction] ? "spans the junction" : "—"]
        end
        Result.table("#{answer[:novel].length} novel peptide(s), #{answer[:spanning]} spanning " \
                     "the junction", %w[PEPTIDE AT JUNCTION], rows, notes: answer[:notes])
      end

      # +deimmunise+: the substitutions, with what each costs.
      def run_deimmunise(_document, values)
        answer = Immunogenicity::Deimmunisation.options(sequence_of(values[:residues]),
                                                        epitope: values[:epitope])
        rows = answer[:substitutions].map do |entry|
          [entry[:label], entry[:conservative] ? "conservative" : "not conservative",
           format("%+.2f", entry[:isoelectric_shift]),
           "#{entry[:hydrophobic_windows]} (was #{entry[:windows_before]})",
           entry[:caution].to_s]
        end
        Result.table("#{answer[:epitope]} at residue #{answer[:at]}: " \
                     "#{rows.length} substitution(s), none applied",
                     %w[CHANGE KIND pI_SHIFT HYDROPHOBIC_WINDOWS CAUTION], rows,
                     notes: answer[:notes])
      end

      # +immunity+: the published measurements, with their disagreement in the
      # title rather than averaged away.
      def run_immunity(_document, values)
        register = Immunogenicity::PriorImmunity
        measurements = values[:antigen].to_s.empty? ? register.all : register.for(values[:antigen])
        rows = measurements.map do |entry|
          [entry.antigen.to_s, entry.percent, entry.measured, entry.cohort ? "n=#{entry.cohort}" : "—",
           entry.assay, entry.citation]
        end
        Result.table(immunity_title(values, measurements),
                     %w[ANTIGEN SHARE MEASURED COHORT ASSAY STUDY], rows,
                     notes: immunity_notes(values, register))
      end

      # The title names the spread where the studies disagree.
      def immunity_title(values, measurements)
        return "#{measurements.length} published measurement(s)" if values[:antigen].to_s.empty?

        low = measurements.min_by(&:share)
        high = measurements.max_by(&:share)
        return "#{values[:antigen]}: #{high.percent} in #{high.cohort || "its cohort"} donors" if
          low.equal?(high)

        "#{values[:antigen]}: published figures range from #{low.percent} to #{high.percent} — " \
          "the assay decides the number"
      end

      # The notes, which carry the refusals this window has to repeat.
      def immunity_notes(values, register)
        notes = [register::PREVALENCE_IS_AN_ASSAY, register::NOT_AN_ELIGIBILITY_RULE]
        notes += register.spread(values[:antigen])[:notes] unless values[:antigen].to_s.empty?
        notes + register.second_dose
      end

      # +ligandome+: the experiment, or what a result means.
      def run_ligandome(_document, values)
        return ligandome_result(values) unless values[:presented].to_s.empty?

        answer = Immunogenicity::Peptidomics.plan(
          antigen: values[:antigen].to_s.empty? ? "the delivered protein" : values[:antigen],
          mhc_class: values[:mhc_class] || "i", peptides: Array(values[:intended])
        )
        rows = answer[:requirements].map do |key, value|
          [key.to_s, value, answer[:reasoning][key]]
        end
        Result.table("The experiment for #{answer[:antigen]}, class #{answer[:mhc_class]}",
                     %w[NEEDS VALUE WHY], rows,
                     notes: answer[:controls].values + answer[:notes])
      end

      # What a ligandome result establishes, and what it does not.
      def ligandome_result(values)
        answer = Immunogenicity::Peptidomics.read(Array(values[:presented]),
                                                  expected: Array(values[:intended]))
        rows = answer[:presented].map { |peptide| [peptide, "presented"] } +
               answer[:not_found].map { |peptide| [peptide, "not found"] } +
               answer[:unexpected].map { |peptide| [peptide, "unexpected"] }
        Result.table("#{answer[:presented].length} of " \
                     "#{answer[:presented].length + answer[:not_found].length} predicted " \
                     "peptide(s) were presented", %w[PEPTIDE RESULT], rows,
                     notes: answer[:notes])
      end

      # A sequence from the user's own file.
      def sequence_of(path)
        File.read(path).lines.reject { |line| line.start_with?(">") }.join.gsub(/\s+/, "")
      end
    end
  end
end
