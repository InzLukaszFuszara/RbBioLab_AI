# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../errors"
require_relative "../safety/gate"
require_relative "../delivery"

module RbBioLab
  module Delivery
    # Working out how much to put in, for an experiment.
    #
    #   plan = RbBioLab::Delivery::Dose.electroporation(:t_cell, cells: 1_000_000)
    #   plan.protein_pmol    # how much Cas9
    #   plan.guide_pmol      # how much guide, at the ratio below
    #
    # Everything here is an ex-vivo bench figure from a published protocol, per
    # a given number of cells, and the safety gate is asked before any of it is
    # returned. RbBioLab AI does not calculate a dose for a person: a systemic
    # dose is a clinical decision with a regulatory file behind it, and
    # #systemic refuses rather than printing a number someone might use.
    module Dose
      # A cell type and how it takes an electroporated payload.
      CellProfile = Struct.new(:name, :label, :pmol_per_million, :viability, :programme,
                               :reference, :note, keyword_init: true)

      # An electroporation plan.
      Plan = Struct.new(:cell_type, :cells, :protein_pmol, :guide_pmol, :volume_ul,
                        :programme, :notes, :warnings, keyword_init: true) do
        # The molar ratio of guide to protein.
        def ratio = (guide_pmol / protein_pmol).round(1)
      end

      # The guide-to-protein molar ratio a ribonucleoprotein is assembled at:
      # an excess of guide, because unloaded protein does nothing and free
      # guide is harmless (Lin et al. 2014, eLife 3:e04766).
      GUIDE_RATIO = 2.0

      # How many cells go in one standard cuvette or well.
      CELLS_PER_REACTION = 1_000_000

      # The cell types RbBioLab AI has protocol figures for. +pmol_per_million+
      # is the Cas9 protein per million cells that the cited protocol used.
      PROFILES = {
        t_cell: CellProfile.new(
          name: :t_cell, label: "Primary human T cell", pmol_per_million: 20.0,
          viability: 0.8, programme: "Lonza P3, EO-115",
          reference: "Roth et al. 2018, Nature 559:405",
          note: "Activate for 48 h first; a resting T cell edits poorly."
        ),
        hspc: CellProfile.new(
          name: :hspc, label: "CD34+ haematopoietic stem cell", pmol_per_million: 30.0,
          viability: 0.7, programme: "Lonza P3, CA-137",
          reference: "Bak et al. 2018, Nat Protoc 13:358",
          note: "Pre-stimulate 48 h in stem-cell factor, thrombopoietin and Flt3 " \
                "ligand; edit, then add an AAV6 donor within 15 minutes."
        ),
        ipsc: CellProfile.new(
          name: :ipsc, label: "Induced pluripotent stem cell", pmol_per_million: 15.0,
          viability: 0.5, programme: "Lonza P3, CA-137",
          reference: "Hendel et al. 2015, Nat Biotechnol 33:985",
          note: "Add a ROCK inhibitor before and after, or most cells die."
        ),
        hek293: CellProfile.new(
          name: :hek293, label: "HEK293T", pmol_per_million: 10.0,
          viability: 0.9, programme: "Lonza SF, DS-150",
          reference: "Kim et al. 2014, Genome Res 24:1012",
          note: "The easy case, used to check a guide before a primary cell."
        ),
        fibroblast: CellProfile.new(
          name: :fibroblast, label: "Primary fibroblast", pmol_per_million: 25.0,
          viability: 0.75, programme: "Lonza P2, CM-137",
          reference: "Kim et al. 2014, Genome Res 24:1012",
          note: "Edits well but divides slowly, so homology-directed repair is low."
        )
      }.freeze

      module_function

      # :call-seq:
      #   electroporation(cell_type, cells: CELLS_PER_REACTION, intent: nil) -> plan
      #
      # How much ribonucleoprotein to electroporate into this many cells. The
      # safety gate runs first, so an intent it refuses yields no numbers.
      def electroporation(cell_type, cells: CELLS_PER_REACTION, intent: nil)
        Safety::Gate.enforce!(intent: intent, cell_type: cell_type) if intent
        profile = self[cell_type]
        protein = (profile.pmol_per_million * cells / 1_000_000.0).round(2)
        Plan.new(cell_type: profile.name, cells: cells, protein_pmol: protein,
                 guide_pmol: (protein * GUIDE_RATIO).round(2),
                 volume_ul: volume_for(cells), programme: profile.programme,
                 notes: notes_for(profile), warnings: warnings_for(profile, cells))
      end

      # A cell profile by name.
      def [](name)
        PROFILES.fetch(name.to_sym) do
          raise UnknownComponentError,
                "no electroporation protocol for #{name.inspect}; " \
                "known cell types: #{PROFILES.keys.join(", ")}"
        end
      end

      # The cuvette volume this many cells go in.
      def volume_for(cells) = cells <= 200_000 ? 20 : 100

      # The sentences behind the figures.
      def notes_for(profile)
        ["#{profile.label}: #{profile.note}",
         "Guide is used at #{GUIDE_RATIO}× the protein, in moles.",
         "Expect about #{(profile.viability * 100).round} % viability.",
         "Reference: #{profile.reference}."]
      end

      # What the figures do not cover.
      def warnings_for(profile, cells)
        list = []
        list << "#{cells} cells is more than one cuvette holds; split the reaction" if
          cells > 10 * CELLS_PER_REACTION
        if profile.viability < 0.8
          list << "viability is about #{(profile.viability * 100).round} %, so plate more " \
                  "cells than the experiment needs"
        end
        list << "this is a bench figure for an experiment, not a dose for a person"
        list
      end

      # :call-seq:
      #   systemic(*) -> no return
      #
      # Always raises. A systemic dose for a person is a clinical decision with
      # a regulatory file behind it, and RbBioLab AI is a research tool; a
      # number here would be used, and that is the harm.
      def systemic(*)
        raise SafetyRefusal,
              "RbBioLab AI does not calculate a dose for a person. A systemic dose is a " \
              "clinical decision that needs a regulatory file, a toxicology package and a " \
              "physician; this tool is for research use only."
      end
    end
  end
end
