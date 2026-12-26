# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../design"
require_relative "../errors"
require_relative "../safety/gate"

module RbBioLab
  module Design
    # The target of an edit: which tissue, which cell type, and whether the
    # cells are edited outside the body and given back (ex vivo) or edited where
    # they are (in vivo).
    #
    # The cell type decides more of the design than the nuclease does. It says
    # whether homology-directed repair is available at all, which delivery
    # formats can reach the cells, how much of the tissue has to be corrected
    # before the patient benefits, and whether a mosaic result is a treatment or
    # a dead end. Those properties are declared here as data so the strategy
    # planner, the wizard and the reports read the same table.
    #
    #   context = RbBioLab::Design::Target.context(:hspc)
    #   context.mode              # => :ex_vivo
    #   context.hdr_competent?    # => true
    #   context.required_edit_fraction # => 0.2
    #
    # Germline contexts are not in this table and never will be: Target.context
    # refuses them through RbBioLab::Safety::Gate, which cannot be overridden.
    module Target
      # How the cells are reached.
      MODES = %i[ex_vivo in_vivo].freeze

      # How the cells divide, which is what decides whether HDR is on offer.
      CYCLES = %i[self_renewing proliferating post_mitotic].freeze

      # The cell types this version models. +required_edit_fraction+ is the
      # share of the target cell population that published work suggests has to
      # carry the edit before the phenotype changes; it is a planning figure,
      # not a clinical endpoint.
      CELL_TYPES = {
        hspc: {
          label: "Haematopoietic stem and progenitor cell", tissue: "bone marrow",
          mode: :ex_vivo, cell_cycle: :self_renewing, hdr_competent: true,
          delivery: %i[rnp mrna lentivirus aav6], required_edit_fraction: 0.2,
          mosaic_tolerant: true,
          notes: "Edited outside the body, selected and infused; engraftment is the bottleneck."
        },
        t_cell: {
          label: "T lymphocyte", tissue: "peripheral blood",
          mode: :ex_vivo, cell_cycle: :proliferating, hdr_competent: true,
          delivery: %i[rnp mrna lentivirus aav6], required_edit_fraction: 0.3,
          mosaic_tolerant: true,
          notes: "Expanded in culture, so an edited clone can be enriched before infusion."
        },
        ipsc: {
          label: "Induced pluripotent stem cell", tissue: "cell line",
          mode: :ex_vivo, cell_cycle: :proliferating, hdr_competent: true,
          delivery: %i[rnp mrna plasmid], required_edit_fraction: 1.0,
          mosaic_tolerant: false,
          notes: "Single clones are genotyped, so an exact edit is reachable; differentiation is the risk."
        },
        hepatocyte: {
          label: "Hepatocyte", tissue: "liver",
          mode: :in_vivo, cell_cycle: :post_mitotic, hdr_competent: false,
          delivery: %i[lnp aav8 aav5], required_edit_fraction: 0.05,
          mosaic_tolerant: true,
          notes: "Reachable by LNP; a secreted protein means a small edited fraction can suffice."
        },
        cns_neuron: {
          label: "Central nervous system neuron", tissue: "brain",
          mode: :in_vivo, cell_cycle: :post_mitotic, hdr_competent: false,
          delivery: %i[aav9 aavphp_eb], required_edit_fraction: 0.5,
          mosaic_tolerant: false,
          notes: "Post-mitotic and hard to reach; editing is one-shot and cannot be repeated."
        },
        retinal_pigment_epithelium: {
          label: "Retinal pigment epithelium", tissue: "retina",
          mode: :in_vivo, cell_cycle: :post_mitotic, hdr_competent: false,
          delivery: %i[aav8 aav5], required_edit_fraction: 0.3,
          mosaic_tolerant: true,
          notes: "Subretinal injection reaches a small, immune-privileged, enclosed compartment."
        },
        airway_epithelium: {
          label: "Airway epithelial cell", tissue: "lung",
          mode: :in_vivo, cell_cycle: :proliferating, hdr_competent: false,
          delivery: %i[lnp aav6], required_edit_fraction: 0.25,
          mosaic_tolerant: true,
          notes: "Turns over, so the edit has to reach the basal progenitors to last."
        },
        skeletal_muscle: {
          label: "Skeletal muscle fibre", tissue: "muscle",
          mode: :in_vivo, cell_cycle: :post_mitotic, hdr_competent: false,
          delivery: %i[aav9 aav8], required_edit_fraction: 0.15,
          mosaic_tolerant: true,
          notes: "Multinucleated syncytium; a dose large enough for the whole body is the limit."
        }
      }.freeze

      # One target context, built from the table above.
      Context = Struct.new(:id, :label, :tissue, :mode, :cell_cycle, :hdr_competent, :delivery,
                           :required_edit_fraction, :mosaic_tolerant, :notes, keyword_init: true) do
        # True when homology-directed repair is available in these cells.
        def hdr_competent? = !!hdr_competent

        # True when a partially edited population is still a usable result.
        def mosaic_tolerant? = !!mosaic_tolerant

        # True when the cells are edited outside the body.
        def ex_vivo? = mode == :ex_vivo

        # True when the cells divide, so a repair template can be copied.
        def dividing? = cell_cycle != :post_mitotic

        # Hash form for reports, the CLI, the GUI and the project record.
        def to_h
          {
            id: id, label: label, tissue: tissue, mode: mode, cell_cycle: cell_cycle,
            hdr_competent: hdr_competent?, delivery: delivery,
            required_edit_fraction: required_edit_fraction,
            mosaic_tolerant: mosaic_tolerant?, notes: notes
          }
        end
      end

      module_function

      # Ids of the cell types this version models.
      def cell_type_ids = CELL_TYPES.keys

      # :call-seq:
      #   Target.context(cell_type) -> Context
      #
      # The target context for +cell_type+. Raises UnknownComponentError for a
      # cell type this version does not model, and RbBioLab::SafetyRefusal for a
      # germline context — the refusal comes from the safety gate and is not
      # a lookup failure.
      def context(cell_type)
        id = cell_type.to_s.downcase.to_sym
        Safety::Gate.enforce!(cell_type: id, context: id)
        definition = CELL_TYPES[id] or
          raise UnknownComponentError, "unknown target cell type #{cell_type.inspect}"

        Context.new(id: id, **definition)
      end

      # :call-seq:
      #   Target.somatic_sufficiency(context, cell_autonomous: true) -> hash
      #
      # Whether editing this cell population can be expected to treat the
      # patient without touching the germline. Answers the question the safety
      # layer asks of every design: is a somatic edit enough here?
      def somatic_sufficiency(context, cell_autonomous: true)
        reachable = context.mosaic_tolerant? || context.ex_vivo?
        sufficient = reachable && (cell_autonomous || context.required_edit_fraction <= 0.5)
        {
          sufficient: sufficient,
          required_edit_fraction: context.required_edit_fraction,
          cell_autonomous: cell_autonomous,
          rationale: sufficiency_rationale(context, cell_autonomous, sufficient)
        }
      end

      # The sentence .somatic_sufficiency reports.
      def sufficiency_rationale(context, cell_autonomous, sufficient)
        share = (context.required_edit_fraction * 100).round
        if sufficient && context.ex_vivo?
          "Cells are edited outside the body and the corrected population can be selected before " \
            "infusion, so a somatic edit reaching about #{share}% of #{context.label.downcase}s suffices."
        elsif sufficient
          "A somatic edit is enough: about #{share}% of #{context.label.downcase}s have to carry it, " \
            "and the tissue tolerates a mosaic result."
        elsif !cell_autonomous
          "The gene product is not cell-autonomous, so edited cells cannot rescue their neighbours; " \
            "a somatic edit of #{context.label.downcase}s may not be enough on its own."
        else
          "#{context.label}s do not tolerate a mosaic result and cannot be selected outside the body, " \
            "so reaching about #{share}% of them is the open question in this plan."
        end
      end

      private_class_method :sufficiency_rationale
    end
  end
end
