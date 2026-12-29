# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "vulkan"
require_relative "../model/structure"

module RbBioLab
  module Render
    # A structure drawn as a molecular view.
    #
    #   view = RbBioLab::Render::MolecularView.new(structure)
    #   File.binwrite("complex.png", view.png(mode: :chains))
    #
    # Three ways of looking at the same coordinates: +:chains+ colours each
    # chain, so a Cas9–guide–DNA complex reads at a glance; +:confidence+
    # colours each residue by its pLDDT, which is the only honest way to show a
    # predicted model; and +:element+ colours by atom, for a close look at a
    # site. The alpha-carbon trace is the default because drawing every atom of
    # a 1,400-residue protein tells a reader nothing.
    #
    # The frame is drawn by the CPU rasteriser behind Render::Vulkan. The
    # renderer's +device[:drawn_by]+ says so, and no part of this claims to be
    # a ray-traced or GPU-rendered image.
    module MolecularView
      # Colours for the chain view, in the order chains appear.
      CHAIN_COLOURS = [[80, 140, 220, 255], [220, 140, 80, 255], [120, 200, 120, 255],
                       [200, 110, 180, 255], [200, 200, 110, 255], [140, 140, 150, 255]].freeze

      # Colours by element, for the atom view.
      ELEMENT_COLOURS = { "C" => [160, 160, 170, 255], "N" => [70, 110, 220, 255],
                          "O" => [220, 80, 80, 255], "P" => [230, 170, 60, 255],
                          "S" => [230, 210, 70, 255] }.freeze

      # Confidence bands of a predicted model, as AlphaFold colours them.
      CONFIDENCE_BANDS = [[90, [0, 83, 214, 255]], [70, [101, 203, 243, 255]],
                          [50, [255, 219, 19, 255]], [0, [255, 125, 69, 255]]].freeze

      # Radius drawn for a traced residue, in ångströms.
      TRACE_RADIUS = 1.6

      # Radius drawn for a single atom, in ångströms.
      ATOM_RADIUS = 0.8

      module_function

      # :call-seq:
      #   spheres(structure, mode: :chains, atoms: false) -> array
      #
      # The spheres for a scene: one per residue's alpha carbon, or one per atom
      # when +atoms+ is true. Raises when nothing in the structure can be drawn.
      def spheres(structure, mode: :chains, atoms: false)
        list = atoms ? atom_spheres(structure, mode) : trace_spheres(structure, mode)
        raise SequenceError, "nothing to draw: no alpha carbons and no atoms" if list.empty?

        list
      end

      # One sphere per residue, at its alpha carbon or its first atom.
      def trace_spheres(structure, mode)
        chains = structure.chains
        structure.residues.filter_map do |residue|
          atom = residue.alpha_carbon || residue.atoms.first
          next if atom.nil?

          [atom.x, atom.y, atom.z, TRACE_RADIUS, colour_for(mode, residue, atom, chains)]
        end
      end

      # One sphere per atom, which is for a close look and not a whole complex.
      def atom_spheres(structure, mode)
        chains = structure.chains
        structure.atoms.map do |atom|
          [atom.x, atom.y, atom.z, ATOM_RADIUS,
           colour_for(mode, nil, atom, chains)]
        end
      end

      # The colour of one residue or atom in this mode.
      def colour_for(mode, residue, atom, chains)
        case mode.to_sym
        when :chains then CHAIN_COLOURS[chains.index(atom.chain).to_i % CHAIN_COLOURS.length]
        when :element then ELEMENT_COLOURS.fetch(atom.element.to_s.upcase, [150, 150, 150, 255])
        when :confidence then confidence_colour(residue&.confidence || atom.temperature)
        else raise UnknownComponentError, "unknown view mode #{mode.inspect}; " \
                                          "use chains, element or confidence"
        end
      end

      # The AlphaFold colour band a confidence falls in.
      def confidence_colour(value)
        CONFIDENCE_BANDS.find { |floor, _| value.to_f >= floor }.last
      end

      # :call-seq:
      #   scene(structure, width:, height:, mode: :chains, rotation: 0.0, atoms: false) -> scene
      #
      # A scene holding the structure, ready to render.
      def scene(structure, width: 900, height: 900, mode: :chains, rotation: 0.0, atoms: false)
        built = Vulkan::Scene.new(width: width, height: height, view: 0...1)
        built.atoms(mode, spheres: spheres(structure, mode: mode, atoms: atoms), rotation: rotation)
        built
      end

      # :call-seq:
      #   png(structure, renderer: nil, **options) -> string
      #
      # The structure drawn as a PNG.
      def png(structure, renderer: nil, **options)
        (renderer || Vulkan.new).frame_png(scene(structure, **options))
      end

      # :call-seq:
      #   legend(structure, mode:) -> array of string
      #
      # What the colours mean, as lines a report or a panel can print.
      def legend(structure, mode:)
        case mode.to_sym
        when :chains
          structure.chains.each_with_index.map do |id, index|
            kind = structure.nucleic_chains.include?(id) ? "nucleic acid" : "protein"
            "chain #{id}: #{kind}, #{structure.chain(id).length} residue(s), colour #{index + 1}"
          end
        when :confidence
          CONFIDENCE_BANDS.map { |floor, _| "confidence #{floor} and above" }
        else
          ELEMENT_COLOURS.keys.map { |element| "element #{element}" }
        end
      end
    end
  end
end
