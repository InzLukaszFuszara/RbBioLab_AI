# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../errors"
require_relative "gate"

module RbBioLab
  module Safety
    # Whether the work makes a genetically modified organism, and what follows
    # if it does.
    #
    #   obligation = RbBioLab::Safety::Gmo.classify(delivery: :lentivirus, host: :human_primary)
    #   obligation.regime      # => :contained_use
    #   obligation.category    # => 2
    #   obligation.authority   # who decides
    #
    # The question is not academic paperwork. A lentiviral vector is a modified
    # organism, so the laboratory work is contained use and the authority has
    # to be told before it starts. A Cas9 ribonucleoprotein on a gold particle
    # is a protein and a nucleic acid: nothing in the formulation replicates,
    # so no organism is being modified in the vial — though the cells it edits
    # are another question, answered by the clinical-trial regime rather than
    # by this one.
    #
    # The instruments are Directive 2009/41/EC on the contained use of
    # genetically modified micro-organisms, Directive 2001/18/EC on deliberate
    # release, and in Poland the ustawa z dnia 22 czerwca 2001 r. o
    # mikroorganizmach i organizmach genetycznie zmodyfikowanych, under which
    # the Minister of Climate and Environment decides and keeps the register.
    module Gmo
      # Delivery formats that put a modified organism in the vial.
      ORGANISM_DELIVERY = {
        lentivirus: { category: 2, note: "A replication-deficient lentiviral vector is still " \
                                         "a genetically modified organism." },
        retrovirus: { category: 2, note: "As for lentivirus; the integrating genome is the " \
                                         "modified organism." },
        gammaretrovirus: { category: 2, note: "As for retrovirus." },
        adenovirus: { category: 2, note: "Non-integrating, still a modified organism, and " \
                                         "shed by the treated subject." },
        aav: { category: 1, note: "Replication-defective and dependent on a helper virus; " \
                                  "usually category 1 work, but it is still a modified " \
                                  "organism and still notified." },
        herpesvirus: { category: 2, note: "A modified organism with a large genome and a " \
                                          "latency question." },
        bacterial: { category: 2, note: "A modified micro-organism in the strict sense of " \
                                        "Directive 2009/41/EC." }
      }.freeze

      # Delivery formats that put no organism in the vial.
      NON_ORGANISM_DELIVERY = {
        rnp: "A ribonucleoprotein is a protein and an RNA. Nothing in it replicates.",
        mrna: "Synthetic mRNA, with no vector behind it.",
        lnp: "A lipid nanoparticle carrying RNA; the particle is chemistry, not an organism.",
        gold: "A CRISPR-Gold particle: protein, nucleic acid, silica and polymer.",
        plasmid: "Naked plasmid DNA is a nucleic acid; the organism question arises where " \
                 "it is propagated in bacteria, which is separate contained-use work.",
        electroporation: "A method, not a carrier: what is electroporated decides."
      }.freeze

      # The four categories of contained use, by the risk the work carries.
      CATEGORIES = {
        1 => "no or negligible risk: the containment of an ordinary laboratory",
        2 => "low risk: containment level 2",
        3 => "moderate risk: containment level 3",
        4 => "high risk: containment level 4"
      }.freeze

      # The instruments, by regime.
      INSTRUMENTS = {
        contained_use: ["Directive 2009/41/EC on the contained use of genetically modified " \
                        "micro-organisms",
                        "ustawa z dnia 22 czerwca 2001 r. o mikroorganizmach i organizmach " \
                        "genetycznie zmodyfikowanych"],
        deliberate_release: ["Directive 2001/18/EC on the deliberate release of GMOs",
                             "ustawa z dnia 22 czerwca 2001 r., dział o zamierzonym uwolnieniu"],
        none: []
      }.freeze

      # Who decides, in Poland.
      AUTHORITY = "Minister Klimatu i Środowiska, który prowadzi rejestry GMM i GMO"

      # The obligation a design carries under the GMO regime.
      Obligation = Struct.new(:regime, :category, :organism, :authority, :instruments,
                              :steps, :notes, keyword_init: true) do
        # True when an authority has to be told before the work starts.
        def notifiable? = regime != :none

        # The containment the category describes, or nil outside contained use.
        def containment = category && CATEGORIES[category]
      end

      module_function

      # :call-seq:
      #   Gmo.classify(delivery:, host: nil, release: false) -> obligation
      #
      # What the GMO regime asks of this work. +release+ marks work that puts
      # the organism into the environment rather than keeping it in the
      # laboratory, which moves it to the deliberate-release regime.
      def classify(delivery:, host: nil, release: false)
        key = delivery.to_s.downcase.to_sym
        entry = ORGANISM_DELIVERY[key]
        return non_organism(key, host) if entry.nil? && NON_ORGANISM_DELIVERY.key?(key)
        raise Error, "unknown delivery format #{delivery.inspect}" if entry.nil?

        regime = release ? :deliberate_release : :contained_use
        Obligation.new(
          regime: regime, category: entry[:category], organism: key, authority: AUTHORITY,
          instruments: INSTRUMENTS.fetch(regime), steps: steps_for(regime, entry[:category]),
          notes: [entry[:note], *host_note(host)].compact
        ).freeze
      end

      # The obligation of a formulation with no organism in it.
      def non_organism(key, host)
        Obligation.new(
          regime: :none, category: nil, organism: nil, authority: nil,
          instruments: [], steps: [],
          notes: [NON_ORGANISM_DELIVERY.fetch(key),
                  "No GMO notification arises for the formulation itself. The clinical-trial " \
                  "regime still applies in full, and so does the biosafety committee.",
                  *host_note(host)].compact
        ).freeze
      end

      # The steps the regime asks for.
      def steps_for(regime, category)
        if regime == :deliberate_release
          return ["application for consent to the deliberate release, with the " \
                  "environmental risk assessment"]
        end

        steps = ["registration of the contained-use facility",
                 "notification of category #{category} contained use before the work starts"]
        steps << "consent, not merely notification, before the work starts" if category >= 3
        steps + ["record of the risk assessment, kept for the authority"]
      end

      # What the host adds, when one is named.
      def host_note(host)
        return nil if host.nil?

        text = host.to_s.downcase
        return nil unless text.include?("human")

        ["Human cells are not a genetically modified organism under these instruments: " \
         "an edited human subject is governed by the medicinal-product and clinical-trial " \
         "law, not by the GMO acts."]
      end
    end
  end
end
