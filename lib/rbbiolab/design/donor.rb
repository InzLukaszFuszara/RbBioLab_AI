# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../errors"
require_relative "../sequence"
require_relative "../codon_table"
require_relative "../design"
require_relative "nuclease"

module RbBioLab
  module Design
    # Repair-template (donor) design for homology-directed repair.
    #
    # Given the locus, the guide that cuts it and the edit to install, this
    # module picks a donor format, lays out homology arms, blocks the cut site
    # against re-cutting with changes that do not alter the protein, and says
    # what about the design still needs a human eye.
    #
    #   plan = RbBioLab::Design::Donor.design(
    #     locus, guide: guide, edit: RbBioLab::Design::Donor.substitution(position: 300, to: "A")
    #   )
    #   plan.format        # => :ssodn
    #   plan.sequence      # the donor as ordered
    #   plan.blocking      # the silent changes that stop re-cutting
    #
    # Coordinates follow the domain convention: 0-based and half-open.
    module Donor
      # A donor format: what it is made of and what it can carry.
      #
      # +max_insert+ is the largest insert the format carries comfortably,
      # +arm+ the homology arm length per side that the literature supports,
      # and +total+ the largest molecule the format can be ordered as, +nil+
      # when the format has no practical ceiling.
      Format = Struct.new(:name, :label, :chemistry, :max_insert, :arm, :total,
                          :delivery, :reference, :note, keyword_init: true)

      # The donor formats RbBioLab AI designs.
      #
      # Arm lengths are the ones the cited work used, not a house style: short
      # arms for single-stranded oligos, hundreds of bases for AAV.
      FORMATS = {
        ssodn: Format.new(
          name: :ssodn, label: "Single-stranded oligo (ssODN)", chemistry: :single_stranded,
          max_insert: 50, arm: 60, total: 200, delivery: :rnp_co_delivery,
          reference: "Richardson et al. 2016, Nat Biotechnol 34:339",
          note: "Cheapest and least toxic. Asymmetric arms on the non-target " \
                "strand raise HDR several-fold; past about 120 bases of insert " \
                "synthesis quality, not biology, is the limit."
        ),
        dsdna: Format.new(
          name: :dsdna, label: "Double-stranded DNA (PCR product)", chemistry: :double_stranded,
          max_insert: 2_000, arm: 300, total: 3_000, delivery: :nucleofection,
          reference: "Roth et al. 2018, Nature 559:405",
          note: "Carries a cassette, but free double-stranded ends are sensed " \
                "and are toxic at high amounts; keep the dose low and consider " \
                "5' modifications."
        ),
        plasmid: Format.new(
          name: :plasmid, label: "Plasmid donor", chemistry: :circular,
          max_insert: 8_000, arm: 800, total: nil, delivery: :nucleofection,
          reference: "Byrne et al. 2015, Nucleic Acids Res 43:e21",
          note: "Easy to propagate and to verify by sequencing, but backbone " \
                "integration has to be screened for."
        ),
        aav: Format.new(
          name: :aav, label: "AAV donor", chemistry: :single_stranded,
          max_insert: 3_300, arm: 600, total: 4_700, delivery: :aav,
          reference: "Wang et al. 2016, Nat Biotechnol 34:950",
          note: "The best template for primary cells and in vivo work. The " \
                "4.7 kb packaging limit counts both ITRs and both arms."
        )
      }.freeze

      # An edit to install: a substitution, an insertion or a deletion.
      #
      # +position+ is the 0-based start in the locus, +span+ how many bases of
      # the locus the edit replaces, and +replacement+ what goes in their
      # place.
      Edit = Struct.new(:kind, :position, :span, :replacement, :label, keyword_init: true) do
        # Length change the edit makes to the locus, negative for a deletion.
        def net = replacement.to_s.length - span

        # True when the edit changes the reading frame of a coding sequence.
        def frameshifting? = (net % 3) != 0
      end

      # A change that stops the nuclease cutting the repaired allele again.
      Block = Struct.new(:position, :from, :to, :target, :silent, :rationale, keyword_init: true)

      # A finished donor design.
      Plan = Struct.new(:format, :sequence, :strand, :left_arm, :right_arm, :edit,
                        :blocking, :insert_length, :warnings, :notes, :order,
                        keyword_init: true) do
        # Total length of the donor as ordered.
        def length = sequence.to_s.length

        # True when nothing stops the nuclease re-cutting the repaired allele.
        def recut_risk? = blocking.empty?
      end

      # One design request, so the pipeline passes a single object rather than
      # eight positional arguments.
      Request = Struct.new(:locus, :guide, :edit, :format, :blocking, :cds,
                           :splice_sites, :arm, keyword_init: true)

      # Arm split for an asymmetric ssODN: bases on the PAM-distal and the
      # PAM-proximal side of the cut (Richardson et al. 2016).
      ASYMMETRIC_ARMS = { distal: 36, proximal: 91 }.freeze

      # Bases either side of an exon boundary where a change can break splicing.
      SPLICE_MARGIN = 3

      module_function

      # A substitution of one or more bases at +position+.
      def substitution(position:, to:, label: nil)
        Edit.new(kind: :substitution, position: position, span: to.to_s.length,
                 replacement: to.to_s.upcase, label: label)
      end

      # An insertion of +sequence+ before +position+.
      def insertion(position:, sequence:, label: nil)
        Edit.new(kind: :insertion, position: position, span: 0,
                 replacement: sequence.to_s.upcase, label: label)
      end

      # A deletion of +span+ bases from +position+.
      def deletion(position:, span:, label: nil)
        Edit.new(kind: :deletion, position: position, span: span, replacement: "", label: label)
      end

      # :call-seq:
      #   design(locus, guide:, edit:, format: nil, cds: nil, splice_sites: [], arm: nil) -> plan
      #
      # Designs a donor that installs +edit+ at the site +guide+ cuts.
      #
      # +format+ picks a donor format; left out, the smallest format that
      # carries the edit is chosen. +cds+ is the half-open range of the coding
      # sequence, given so that frame is checked and blocking changes are kept
      # silent. +splice_sites+ are exon boundary positions, so a change that
      # lands on a splice junction is flagged rather than quietly made. +arm+
      # overrides the format's homology arm length.
      def design(locus, guide:, edit:, format: nil, cds: nil, splice_sites: [], arm: nil)
        sequence = locus.is_a?(Sequence) ? locus : Sequence.new(locus)
        chosen = FORMATS.fetch(format || format_for(edit)) do
          raise ArgumentError, "unknown donor format #{format.inspect}"
        end
        build(Request.new(locus: sequence, guide: guide, edit: edit, format: chosen,
                          blocking: blocking_changes(sequence, guide, edit, cds),
                          cds: cds, splice_sites: Array(splice_sites), arm: arm))
      end

      # The smallest format that carries +edit+.
      def format_for(edit)
        size = [edit.replacement.to_s.length, edit.span].max
        FORMATS.each_value { |entry| return entry.name if size <= entry.max_insert }
        :plasmid
      end

      # Builds the plan once the format and the blocking changes are settled.
      def build(request)
        edit = request.edit
        edited = apply(request.locus.to_s, edit, request.blocking)
        cut = request.guide.cut_site
        cut += edit.net if edit.position < cut
        region = region_for(cut, edit)
        left_len, right_len = arm_lengths(request.format, request.guide, cut, request.arm)
        bounds = [[region.first - left_len, 0].max, [region.last + right_len, edited.length].min]
        plan_for(request, edited: edited, region: region, bounds: bounds,
                          strand: donor_strand(request.format, request.guide))
      end

      # The locus with the edit and the blocking changes applied: the allele
      # the cell is being asked to produce.
      def apply(text, edit, blocking)
        edited = text.dup
        edited[edit.position, edit.span] = edit.replacement
        blocking.each do |block|
          position = mapped(block.position, edit)
          next if position.nil?

          edited[position] = block.to
        end
        edited
      end

      # A locus position in the edited allele's coordinates, or +nil+ when the
      # edit replaced that base itself.
      def mapped(position, edit)
        return position if position < edit.position
        return position + edit.net if position >= edit.position + edit.span

        nil
      end

      # The span of the edited allele that the homology arms must flank: the
      # edit and the cut both sit inside it.
      def region_for(cut, edit)
        stop = edit.position + edit.replacement.length
        [[cut, edit.position].min, [cut, stop].max]
      end

      # Arm lengths for each side of the region. A single-stranded oligo gets
      # the asymmetric arms of Richardson et al. 2016, every other format
      # symmetric arms.
      def arm_lengths(format, guide, cut, override)
        return [override, override] if override

        return [format.arm, format.arm] unless format.chemistry == :single_stranded &&
                                               format.total == 200

        proximal = guide.pam_range.first >= cut ? :right : :left
        if proximal == :right
          [ASYMMETRIC_ARMS[:distal], ASYMMETRIC_ARMS[:proximal]]
        else
          [ASYMMETRIC_ARMS[:proximal], ASYMMETRIC_ARMS[:distal]]
        end
      end

      # Which strand the donor is ordered as. A single-stranded oligo anneals
      # to the non-target strand, the one the guide RNA leaves free, so it is
      # ordered in the sense of the target strand.
      def donor_strand(format, guide)
        return :double if format.chemistry != :single_stranded

        guide.strand == :plus ? :minus : :plus
      end

      # Assembles the plan from the pieces build worked out.
      def plan_for(request, edited:, region:, bounds:, strand:)
        edit = request.edit
        format = request.format
        left_start, right_stop = bounds
        left = Sequence.new(edited[left_start...region.first].to_s, id: "#{donor_id(edit)}-left")
        right = Sequence.new(edited[region.last...right_stop].to_s, id: "#{donor_id(edit)}-right")
        body = edited[left_start...right_stop].to_s
        body = Sequence.new(body).reverse_complement.to_s if strand == :minus
        Plan.new(
          format: format, sequence: Sequence.new(body, id: donor_id(edit)), strand: strand,
          left_arm: left, right_arm: right, edit: edit, blocking: request.blocking,
          insert_length: edit.replacement.length,
          warnings: warnings_for(request, body.length, [left.length, right.length]),
          notes: notes_for(format, strand, request.blocking),
          order: order_for(format, body.length)
        )
      end

      # A readable identifier for the donor and its arms.
      def donor_id(edit) = "donor-#{edit.kind}-#{edit.position + 1}"

      # :call-seq:
      #   warnings_for(...) -> array
      #
      # Everything about the design that needs a human decision, worst first.
      # Frame and splicing come before synthesis practicalities, because a
      # frameshift makes the rest of the design pointless.
      def warnings_for(request, length, arms)
        coding_warnings(request.edit, request.cds, request.splice_sites) +
          blocking_warnings(request.guide, request.edit, request.blocking) +
          synthesis_warnings(request.locus, request.format, length, arms)
      end

      # Frame and splice-site problems with the edit itself.
      def coding_warnings(edit, cds, splice_sites)
        list = []
        if cds && edit.frameshifting? && cds.include?(edit.position)
          list << "the edit changes the length by #{edit.net} bases inside the coding " \
                  "sequence, which shifts the reading frame"
        end
        touched = splice_sites.select { |site| (site - edit.position).abs <= SPLICE_MARGIN }
        unless touched.empty?
          list << "the edit sits within #{SPLICE_MARGIN} bases of an exon boundary at " \
                  "#{touched.map { |site| site + 1 }.join(", ")}, so splicing may change"
        end
        list
      end

      # Whether the repaired allele can be cut again.
      def blocking_warnings(guide, edit, blocking)
        return [] if edit_breaks_site?(guide, edit)

        if blocking.empty?
          ["no silent change blocks the cut site, so #{guide.nuclease.name} can cut the " \
           "repaired allele again; consider a different guide"]
        elsif blocking.all? { |block| block.target == :seed }
          ["the PAM cannot be changed silently, so the block is a seed mismatch, which " \
           "slows re-cutting rather than preventing it"]
        else
          []
        end
      end

      # Whether the donor can actually be made.
      def synthesis_warnings(locus, format, length, arms)
        list = []
        if format.total && length > format.total
          list << "the donor is #{length} bases, past the #{format.total} this format carries"
        end
        if arms.any? { |width| width < format.arm / 2 }
          list << "the locus is too short for full homology arms (#{arms.join(" and ")} bases)"
        end
        gc = Sequence.new(locus.to_s).gc_content
        if gc > 0.65 || gc < 0.35
          list << "the locus is #{(gc * 100).round} % GC, so check the arms for secondary " \
                  "structure before ordering"
        end
        list
      end

      # The sentences that justify the format and the layout.
      def notes_for(format, strand, blocking)
        notes = [format.note, "Reference: #{format.reference}."]
        if strand != :double
          notes << "Ordered in the #{strand} sense: a single-stranded oligo anneals to the " \
                   "non-target strand, which the guide RNA leaves free."
        end
        notes.concat(blocking.map do |block|
          "Blocking change #{block.from}>#{block.to} at #{block.position + 1} in the " \
            "#{block.target}: #{block.rationale}."
        end)
        notes
      end

      # A one-line description of how to order the donor.
      def order_for(format, length)
        case format.chemistry
        when :single_stranded
          if format.total == 200
            finish = length > 60 ? "PAGE-purified" : "desalted"
            "#{length} nt single-stranded oligo, #{finish}"
          else
            "AAV transfer plasmid, #{length} bp between the ITRs"
          end
        when :double_stranded then "#{length} bp synthetic double-stranded fragment or PCR product"
        else "#{length} bp insert in a sequence-verified plasmid"
        end
      end

      # Changes that stop the nuclease cutting the repaired allele again.
      # See Blocking.changes_for.
      def blocking_changes(locus, guide, edit, cds = nil)
        Blocking.changes_for(locus, guide, edit, cds)
      end

      # True when +edit+ itself already changes the PAM or the seed.
      def edit_breaks_site?(guide, edit) = Blocking.breaks_site?(guide, edit)
    end
  end
end
