# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../errors"
require_relative "../translate"
require_relative "../delivery/animal"

module RbBioLab
  module Translate
    # The animal models, and which question each one can answer.
    #
    #   model = RbBioLab::Translate::AnimalModel.find(:nbsgw)
    #   model.answers        # what it is evidence for
    #   model.cannot_answer  # what it is not evidence for
    #
    # Choosing a model is choosing which questions the programme will be able
    # to answer. A humanised mouse carrying human blood cells says something
    # about editing human cells in vivo and almost nothing about immunity,
    # because the animal has no immune system to speak of — that is the point
    # of it. A macaque says something about both and cannot be scaled up from.
    #
    # Each entry therefore carries both lists, and the module refuses to treat
    # a person as a model, as the whole delivery layer does.
    module AnimalModel
      # One model.
      Model = Struct.new(:name, :species, :label, :models_what, :answers, :cannot_answer,
                         :reference, :note, keyword_init: true) do
        # True when this model has an immune system that can respond to the editor.
        def immunocompetent? = !answers.grep(/immun/i).empty?
      end

      # The models RbBioLab AI knows how to reason about.
      MODELS = {
        nsg: {
          species: :mouse, label: "NSG (NOD scid gamma)",
          models_what: "engraftment of human cells in an animal with no adaptive immunity",
          answers: ["whether edited human cells engraft and persist",
                    "editing rate in human cells in vivo"],
          cannot_answer: ["any immune response to the editor, the vector or the edited cell",
                          "toxicity mediated by immunity"],
          reference: "Shultz et al. 2005, J Immunol 174:6477",
          note: "The missing immune system is the feature; it is also the limit."
        },
        nbsgw: {
          species: :mouse, label: "NBSGW",
          models_what: "human haematopoietic engraftment without irradiation",
          answers: ["engraftment of edited human HSPCs without conditioning",
                    "lineage output of edited cells"],
          cannot_answer: ["immune response", "conditioning-related toxicity, which the " \
                                             "model exists to avoid"],
          reference: "McIntosh et al. 2015, Stem Cell Reports 4:171",
          note: "The usual host for edited human HSPCs, because it needs no irradiation."
        },
        townes: {
          species: :mouse, label: "Townes sickle cell mouse",
          models_what: "sickle cell disease with human globin genes",
          answers: ["whether correction changes the sickling phenotype",
                    "haemoglobin switching after an edit"],
          cannot_answer: ["human marrow dose", "immunity to the editor"],
          reference: "Ryan et al. 1997, Science 278:873",
          note: "Carries human HBB and HBG, which is what makes the readout meaningful."
        },
        mdx: {
          species: :mouse, label: "mdx (dystrophin null)",
          models_what: "Duchenne muscular dystrophy, mildly",
          answers: ["dystrophin restoration in muscle", "local delivery to muscle"],
          cannot_answer: ["the severity of the human disease, which the mouse does not " \
                          "reproduce", "systemic dose for a larger animal"],
          reference: "Bulfield et al. 1984, PNAS 81:1189",
          note: "The mouse is far less affected than a boy with the same mutation."
        },
        fmr1: {
          species: :mouse, label: "Fmr1 knockout",
          models_what: "fragile X syndrome",
          answers: ["editing in brain tissue after local delivery",
                    "behavioural readouts"],
          cannot_answer: ["brain-wide distribution", "human cognition"],
          reference: "The Dutch-Belgian Fragile X Consortium 1994, Cell 78:23",
          note: "The readout is behavioural, which is a weaker currency than an " \
                "editing rate and has to be reported as such."
        },
        macaque: {
          species: :macaque, label: "Cynomolgus or rhesus macaque",
          models_what: "an immunocompetent primate with human-like anatomy and immunity",
          answers: ["immune response to the editor and the vector",
                    "pre-existing antibodies to an AAV serotype",
                    "editing in a primate organ at a published dose"],
          cannot_answer: ["a human dose, which is not scaled from here",
                          "a disease phenotype, since these are healthy animals"],
          reference: "Published AAV and LNP primate studies; see Delivery::Animal",
          note: "Expensive, slow, and the only model that answers the immunology " \
                "question before a person does."
        },
        pig: {
          species: :pig, label: "Pig",
          models_what: "organ size and anatomy close to a human's",
          answers: ["delivery device and volume feasibility",
                    "cardiac and hepatic anatomy"],
          cannot_answer: ["human immunity", "human dose"],
          reference: "Published porcine gene-therapy studies; see Delivery::Animal",
          note: "Used where the question is the catheter rather than the biology."
        }
      }.freeze

      # What a programme usually needs a model for, and which models answer it.
      QUESTIONS = {
        engraftment: %i[nsg nbsgw],
        phenotype: %i[townes mdx fmr1],
        immunity: %i[macaque],
        anatomy: %i[pig macaque]
      }.freeze

      module_function

      # :call-seq:
      #   AnimalModel.find(name) -> model
      #
      # One model by name. Raises Error for one it does not know.
      def find(name)
        key = name.to_s.downcase.to_sym
        entry = MODELS[key] or raise Error, "unknown animal model #{name.inspect}"
        Model.new(name: key, **entry).freeze
      end

      # :call-seq:
      #   AnimalModel.for(question) -> array
      #
      # The models that answer a question. Raises Error for a question it has
      # no model for, rather than offering one that does not answer it.
      def for(question)
        key = question.to_s.downcase.to_sym
        names = QUESTIONS[key] or
          raise Error, "no model listed for #{question.inspect}: " \
                       "#{QUESTIONS.keys.join(", ")}"
        names.map { |name| find(name) }
      end

      # :call-seq:
      #   AnimalModel.gaps(names) -> array
      #
      # The questions a set of models leaves unanswered, which is the list a
      # programme is usually surprised by.
      def gaps(names)
        covered = names.map { |name| find(name).name }
        QUESTIONS.reject { |_, models| models.intersect?(covered) }.keys
      end

      # :call-seq:
      #   AnimalModel.refuse_person!(species) -> nil
      #
      # A person is not an animal model. Raises SafetyRefusal, through the same
      # refusal the delivery layer uses.
      def refuse_person!(species) = Delivery::Animal.refuse_person!(species)
    end
  end
end
