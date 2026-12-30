# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "view"
require_relative "../render/vulkan"
require_relative "../render/molecular_view"

module RbBioLab
  module Browser
    # A structure with the patient's variants mapped onto it: the residues a
    # variant changes drawn apart from the ones it does not.
    #
    #   view = RbBioLab::Browser::StructureView.view(
    #     structure: RbBioLab::Model::Structure.read("1A8O.pdb"),
    #     variants: [{ residue: 23, chain: "A", label: "p.Leu23Pro" }]
    #   )
    #
    # Showing a variant on a structure is where a viewer most easily overstates
    # itself: a residue drawn in another colour looks like a mechanism. It is a
    # position. Whether the substitution changes folding, binding or stability
    # is a measurement, and this application calculates no ΔΔG for the reason
    # given in v2.6.0.
    module StructureView
      # Colour of a residue a variant changes.
      VARIED = [240, 196, 92, 255].freeze
      # Colour of the rest of the chain, dimmed so the variants read.
      QUIET = [96, 104, 124, 255].freeze
      # Colour of a variant whose residue is not in the model.
      MISSING = [220, 80, 80, 255].freeze

      # Said on every frame.
      A_POSITION_IS_NOT_AN_EFFECT =
        "A residue drawn in another colour is a position in the model, not an effect. " \
        "Whether the substitution changes folding, binding or stability is a " \
        "measurement, and no stability prediction is made here."

      # Said whenever a variant falls outside the model's residues.
      ABSENT_FROM_THE_MODEL =
        "A residue the model does not contain cannot be drawn. A disordered loop, an " \
        "unmodelled terminus or a different numbering scheme all look the same here, " \
        "and none of them means the residue is absent from the protein."

      # Said where the structure is a prediction.
      A_PREDICTION_IS_NOT_A_STRUCTURE =
        "This model is a prediction. Its confidence travels with it, and a variant " \
        "drawn on a low-confidence region is drawn on a guess about that region."

      # The frame: a scene the render layer draws when a PNG is asked for.
      Frame = Struct.new(:scene) do
        # The frame as a PNG, drawn by the render layer's CPU rasteriser.
        def png = Render::Vulkan.new.frame_png(scene)
      end

      module_function

      # :call-seq:
      #   view(structure:, variants:, width: 900, height: 900, rotation: 0.0) -> Browser::View
      #
      # +variants+ is an array of hashes with +:residue+, optionally +:chain+
      # and +:label+. Every variant is listed, including the ones the model
      # cannot show, because a variant missing from the picture is the one a
      # reader would otherwise assume was fine.
      def view(structure:, variants:, width: 900, height: 900, rotation: 0.0)
        marked = Array(variants).map { |variant| locate(structure, variant) }
        scene = Render::Vulkan::Scene.new(width: width, height: height, view: 0...1)
        spheres = draw(structure, marked, rotation)
        scene.atoms(:structure, spheres: spheres, rotation: rotation) unless spheres.empty?
        View.new(title: title(structure, marked), columns: %w[VARIANT CHAIN RESIDUE SHOWN],
                 rows: marked.map { |entry| row(entry) }, notes: notes(structure, marked),
                 figure: Frame.new(scene))
      end

      # :call-seq:
      #   locate(structure, variant) -> hash
      #
      # One variant with the residue it falls on, or +nil+ for the residue
      # where the model has none at that number.
      def locate(structure, variant)
        chain = (variant[:chain] || structure.chains.first).to_s
        number = variant[:residue].to_i
        found = structure.residues.find { |residue| residue.chain == chain && residue.number == number }
        { label: (variant[:label] || "residue #{number}").to_s, chain: chain,
          number: number, residue: found }
      end

      # :call-seq:
      #   shown(marked) -> Array<Hash>
      #
      # The variants the model can draw.
      def shown(marked) = Array(marked).reject { |entry| entry[:residue].nil? }

      # :call-seq:
      #   absent(marked) -> Array<Hash>
      #
      # The variants the model cannot draw, which are reported, not dropped.
      def absent(marked) = Array(marked).select { |entry| entry[:residue].nil? }

      # The spheres: the trace, with the varied residues brought forward.
      def draw(structure, marked, _rotation)
        numbers = shown(marked).map { |entry| [entry[:chain], entry[:number]] }
        structure.residues.filter_map do |residue|
          atom = residue.alpha_carbon || residue.atoms.first
          next if atom.nil?

          varied = numbers.include?([residue.chain, residue.number])
          [atom.x, atom.y, atom.z, varied ? 2.6 : Render::MolecularView::TRACE_RADIUS,
           varied ? VARIED : QUIET]
        end
      end

      # The heading, which counts what is on screen and what is not.
      def title(structure, marked)
        "#{shown(marked).length} of #{marked.length} variant(s) on " \
          "#{structure.id || "the model"}, #{structure.residues.length} residue(s) traced"
      end

      # One row per variant, saying plainly whether it is in the picture.
      def row(entry)
        [entry[:label], entry[:chain], entry[:number].to_s,
         entry[:residue].nil? ? "no: not in the model" : "yes"]
      end

      # The sentences that travel with the frame.
      def notes(structure, marked)
        sentences = [A_POSITION_IS_NOT_AN_EFFECT]
        sentences << ABSENT_FROM_THE_MODEL if absent(marked).any?
        sentences << A_PREDICTION_IS_NOT_A_STRUCTURE if predicted?(structure)
        sentences
      end

      # Whether the model is a prediction rather than an experimental structure.
      def predicted?(structure)
        structure.source.to_s.match?(/predict|alphafold/i) ||
          Array(structure.notes).any? { |note| note.to_s.match?(/predict/i) }
      end

      private_class_method :draw, :title, :row, :notes, :predicted?
    end
  end
end
