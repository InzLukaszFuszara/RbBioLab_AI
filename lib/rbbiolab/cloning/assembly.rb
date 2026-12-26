# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../errors"
require_relative "../sequence"
require_relative "../cloning"
require_relative "enzyme"
require_relative "plasmid"
require_relative "primer"

module RbBioLab
  module Cloning
    # Virtual cloning: joins a vector and one or more inserts the way the bench
    # would, and says what would go wrong before anything is ordered.
    #
    #   plan = RbBioLab::Cloning::Assembly.restriction(vector, insert, enzymes: %i[EcoRI BamHI])
    #   plan.product.length    # the assembled construct
    #   plan.steps             # the bench protocol, in order
    #   plan.warnings          # what the design still gets wrong
    #
    # Three routes are supported, and each is checked on the real sequences
    # rather than assumed: restriction and ligation, Golden Gate with a Type
    # IIS enzyme, and Gibson assembly from overlaps. An assembly that cannot
    # work returns a plan whose product is +nil+ and whose warnings say why,
    # because a silent empty product is worse than a refusal.
    module Assembly
      # One step of a bench protocol.
      Step = Struct.new(:order, :action, :detail, keyword_init: true)

      # A finished assembly design.
      Plan = Struct.new(:route, :product, :junctions, :steps, :primers, :warnings,
                        keyword_init: true) do
        # True when the design produced a construct.
        def assembled? = !product.nil?

        # Length of the product in base pairs, 0 when nothing was assembled.
        def length = product&.length.to_i
      end

      # The overlap length Gibson assembly uses by default.
      GIBSON_OVERLAP = 25

      # The overlap lengths the exonuclease and polymerase work over.
      GIBSON_WINDOW = (15..40)

      # The overhang length a Type IIS enzyme leaves in a Golden Gate reaction.
      GOLDEN_GATE_OVERHANG = 4

      module_function

      # :call-seq:
      #   restriction(vector, insert, enzymes:) -> plan
      #
      # Cuts +vector+ and +insert+ with the same enzymes and ligates the
      # insert's largest fragment into the vector's backbone. The enzymes must
      # cut the vector exactly once each, or there is no single backbone to
      # ligate into.
      def restriction(vector, insert, enzymes:)
        cutters = enzymes.map { |entry| entry.is_a?(Enzyme) ? entry : Enzyme[entry] }
        problems = restriction_problems(vector, insert, cutters)
        return failed(:restriction, problems) unless problems.empty?

        backbone = largest(vector.digest(*cutters))
        fragment = largest(insert.digest(*cutters))
        join(:restriction, vector, [backbone, fragment], cutters)
      end

      # :call-seq:
      #   golden_gate(vector, inserts, enzyme: :BsaI) -> plan
      #
      # Assembles +inserts+ into +vector+ in one Type IIS reaction. The
      # fragments are ordered by their overhangs, so the order they are given
      # in does not matter; an overhang that appears twice, or one that cannot
      # be matched, is reported rather than guessed at.
      def golden_gate(vector, inserts, enzyme: :BsaI)
        cutter = enzyme.is_a?(Enzyme) ? enzyme : Enzyme[enzyme]
        unless cutter.type_iis?
          return failed(:golden_gate, ["#{cutter.name} does not cut outside its site, " \
                                       "so it cannot be used for Golden Gate"])
        end

        pieces = [vector, *inserts].map { |part| largest(part.digest(cutter)) }
        problems = golden_gate_problems(pieces, cutter)
        return failed(:golden_gate, problems) unless problems.empty?

        join(:golden_gate, vector, order_by_overhang(pieces), [cutter])
      end

      # :call-seq:
      #   gibson(vector, insert, overlap: GIBSON_OVERLAP, linearise: nil) -> plan
      #
      # Designs a Gibson assembly: the insert is amplified with tails that
      # match the vector's ends, and the two are joined. +linearise+ names the
      # enzyme that opens the vector; left out, the vector is taken to be
      # linear already.
      def gibson(vector, insert, overlap: GIBSON_OVERLAP, linearise: nil)
        problems = gibson_problems(vector, insert, overlap, linearise)
        return failed(:gibson, problems) unless problems.empty?

        opened = linearise ? largest(vector.digest(linearise)) : whole(vector)
        gibson_plan(opened, insert, overlap, linearise)
      end

      # What stops a restriction cloning working.
      def restriction_problems(vector, insert, cutters)
        problems = cutters.filter_map do |enzyme|
          count = vector.sites(enzyme).length
          next if count == 1

          "#{enzyme.name} cuts the vector #{count} times, so there is no single backbone"
        end
        problems << "the insert has no site for any of the enzymes" if cutters.flat_map do |enzyme|
          insert.sites(enzyme)
        end.empty?
        problems
      end

      # What stops a Golden Gate reaction working.
      def golden_gate_problems(pieces, cutter)
        overhangs = pieces.flat_map { |piece| [piece.left.sequence, piece.right.sequence] }
        problems = []
        if overhangs.any? { |text| text.length != GOLDEN_GATE_OVERHANG }
          problems << "#{cutter.name} did not leave a #{GOLDEN_GATE_OVERHANG}-base overhang on " \
                      "every fragment; check that each part carries the site in the right sense"
        end
        duplicated = overhangs.tally.select { |_, count| count > 2 }.keys
        unless duplicated.empty?
          problems << "the overhang(s) #{duplicated.join(", ")} appear more than twice, so the " \
                      "fragments can assemble in more than one order"
        end
        problems
      end

      # What stops a Gibson assembly working.
      def gibson_problems(vector, insert, overlap, linearise)
        problems = []
        unless GIBSON_WINDOW.cover?(overlap)
          problems << "an overlap of #{overlap} bases is outside the #{GIBSON_WINDOW} the " \
                      "polymerase and exonuclease work over"
        end
        if linearise && vector.sites(linearise).length != 1
          problems << "#{linearise} does not cut the vector exactly once"
        end
        problems << "the insert is shorter than two overlaps" if insert.length < overlap * 2
        problems
      end

      # Joins fragments end to end, checking each junction. An insert whose
      # ends only match the other way round is flipped, because that is the
      # orientation the bench would get.
      def join(method, vector, pieces, enzymes)
        pieces = orient(pieces, vector.circular?)
        junctions = junctions_for(pieces, vector.circular?)
        bad = junctions.reject { |junction| junction[:compatible] }
        return failed(method, incompatible_messages(bad)) unless bad.empty?

        product = Plasmid.new(pieces.map(&:sequence).join,
                              name: "#{vector.name || "vector"}-assembly",
                              circular: vector.circular?)
        Plan.new(route: method, product: product, junctions: junctions,
                 steps: steps_for(method, pieces, enzymes), primers: [],
                 warnings: product_warnings(product, pieces))
      end

      # Flips each fragment after the first where that is what makes its left
      # end match the fragment before it.
      def orient(pieces, circular)
        pieces.each_with_index.map do |piece, index|
          next piece if index.zero?

          previous = pieces[index - 1]
          previous.right.compatible_with?(piece.left) ? piece : try_flip(previous, piece, circular)
        end
      end

      # A fragment the other way round, when that is the orientation that
      # ligates; otherwise the fragment as it came.
      def try_flip(previous, piece, _circular)
        flipped = piece.flip
        previous.right.compatible_with?(flipped.left) ? flipped : piece
      end

      # Every junction between consecutive fragments, and whether its ends
      # match.
      def junctions_for(pieces, circular)
        pairs = pieces.each_cons(2).to_a
        pairs << [pieces.last, pieces.first] if circular && pieces.length > 1
        pairs.map do |left, right|
          { left: left.right, right: right.left,
            compatible: left.right.compatible_with?(right.left) }
        end
      end

      # The sentences that explain an incompatible junction.
      def incompatible_messages(bad)
        bad.map do |junction|
          "the ends #{junction[:left].sequence.inspect} and #{junction[:right].sequence.inspect} " \
            "do not ligate, so the fragments cannot be joined in this order"
        end
      end

      # The fragments in the order their overhangs dictate.
      def order_by_overhang(pieces)
        ordered = [pieces.first]
        remaining = pieces[1..].to_a
        until remaining.empty?
          nxt = remaining.find { |piece| ordered.last.right.compatible_with?(piece.left) }
          break if nxt.nil?

          ordered << nxt
          remaining.delete(nxt)
        end
        ordered + remaining
      end

      # The Gibson plan, primers included.
      def gibson_plan(opened, insert, overlap, linearise)
        text = insert.to_s
        left_tail = opened.sequence[-overlap..].to_s
        right_tail = Sequence.new(opened.sequence[0, overlap].to_s).reverse_complement.to_s
        primers = [
          Primer.design(text, start: 0, purpose: :pcr, tail: left_tail),
          Primer.design(text, start: text.length - 1, strand: :minus, purpose: :pcr,
                              tail: right_tail)
        ]
        product = Plasmid.new(opened.sequence + text, name: "gibson-assembly", circular: true)
        Plan.new(route: :gibson, product: product, junctions: [], primers: primers,
                 steps: gibson_steps(linearise, overlap, primers),
                 warnings: gibson_warnings(primers, product))
      end

      # The bench protocol for a cut-and-ligate or Golden Gate assembly.
      def steps_for(method, pieces, enzymes)
        names = enzymes.map(&:name).join(" and ")
        if method == :golden_gate
          [Step.new(order: 1, action: "Set up the reaction",
                    detail: "#{pieces.length} parts, #{names}, T4 ligase, equimolar at 40 fmol each"),
           Step.new(order: 2, action: "Cycle", detail: "30 × (37 °C 5 min, 16 °C 5 min), then 60 °C 5 min"),
           Step.new(order: 3, action: "Transform", detail: "2 µl into competent cells; screen 8 colonies")]
        else
          [Step.new(order: 1, action: "Digest", detail: "Vector and insert with #{names}, 1 h at 37 °C"),
           Step.new(order: 2, action: "Dephosphorylate the vector",
                    detail: "Skip when the two ends are different, so the vector cannot self-ligate"),
           Step.new(order: 3, action: "Gel-purify", detail: "Both fragments, to remove the stuffer"),
           Step.new(order: 4, action: "Ligate",
                    detail: "3:1 insert to vector, T4 ligase, 1 h at room temperature"),
           Step.new(order: 5, action: "Transform", detail: "2 µl into competent cells; screen 8 colonies")]
        end
      end

      # The bench protocol for a Gibson assembly.
      def gibson_steps(linearise, overlap, primers)
        opening = linearise ? "Cut the vector with #{linearise}" : "Use the linear vector as it is"
        [Step.new(order: 1, action: opening, detail: "Gel-purify the backbone"),
         Step.new(order: 2, action: "Amplify the insert",
                  detail: "With the tailed primers below, which add #{overlap} bases of overlap"),
         Step.new(order: 3, action: "Assemble",
                  detail: "50 °C for 60 min with exonuclease, polymerase and ligase"),
         Step.new(order: 4, action: "Transform",
                  detail: "2 µl into competent cells; check with the #{primers.length} primers")]
      end

      # What is still wrong with an assembled product.
      def product_warnings(product, pieces)
        list = []
        if pieces.any? { |piece| piece.length < 50 }
          list << "a fragment is under 50 bp, which gels and columns lose"
        end
        blunt = pieces.flat_map { |piece| [piece.left, piece.right] }.count(&:blunt?)
        list << "#{blunt} blunt end(s): a blunt ligation also joins the vector to itself" if blunt.positive?
        if product.length > 20_000
          list << "the product is #{product.length} bp, which is large for one transformation"
        end
        list
      end

      # What is still wrong with a Gibson design.
      def gibson_warnings(primers, product)
        list = primers.flat_map(&:warnings)
        if product.length > 20_000
          list << "the product is #{product.length} bp, which is large for one transformation"
        end
        list
      end

      # A plan that did not assemble, with the reasons.
      def failed(method, problems)
        Plan.new(route: method, product: nil, junctions: [], steps: [], primers: [],
                 warnings: problems)
      end

      # The largest fragment of a digest, which is the backbone or the insert.
      def largest(fragments) = fragments.max_by(&:length)

      # A linear construct as a single blunt fragment.
      def whole(construct)
        blunt = Plasmid::End.new(sequence: "", kind: :blunt, enzyme: nil)
        Plasmid::Fragment.new(sequence: construct.to_s, start: 0, stop: construct.length,
                              left: blunt, right: blunt)
      end
    end
  end
end
