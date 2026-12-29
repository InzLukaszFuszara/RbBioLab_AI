# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../errors"
require_relative "../evidence"

module RbBioLab
  # Chromatin, DNA methylation, genome architecture and the regulatory
  # annotation they carry: the reference layer the epigenome modules read.
  #
  # Nothing here scores a guide or edits anything. It reads data the user
  # fetched into their own cache, attaches to every interval the biosample it
  # was measured in, and refuses to answer a question that does not say which
  # cell type it is about.
  module Epigenome
    # The biosample an epigenetic measurement came from.
    #
    # In the earlier modules the cell type was a setting: +--cell-type hspc+
    # told the strategy planner whether homology-directed repair was on offer.
    # From v2.1.0 it is the axis of the answer itself. A chromatin state read in
    # HEK293 says almost nothing about an HSPC or a hepatocyte: the locus can be
    # open in one and in constitutive heterochromatin in the other, and the
    # answer from the wrong cell type looks exactly like the answer from the
    # right one. There is no way to tell them apart afterwards, which is why a
    # query without a cell type is refused by name here rather than defaulted.
    #
    #   RbBioLab::Epigenome::CellType.find(:hepatocyte).label
    #   # => "Primary hepatocyte"
    #
    class CellType
      # [Symbol] registry key.
      attr_reader :name
      # [String] the name shown to the reader.
      attr_reader :label
      # [Symbol] +:line+, +:primary+, +:derived+ or +:tissue+.
      attr_reader :kind
      # [String] Cell Ontology or EFO identifier of the biosample.
      attr_reader :ontology
      # [String] tissue or lineage the sample belongs to.
      attr_reader :lineage
      # [Symbol, nil] the matching Design::Target context, where there is one.
      attr_reader :context
      # [String] what this biosample does and does not stand in for.
      attr_reader :caveat

      # :call-seq:
      #   CellType.new(name:, label:, kind:, ontology:, lineage:, caveat:,
      #                context: nil) -> cell type
      #
      # Builds one immutable biosample. Prefer CellType.find.
      def initialize(name:, label:, kind:, ontology:, lineage:, caveat:, context: nil)
        @name = name.to_sym
        @label = label.freeze
        @kind = kind.to_sym
        @ontology = ontology.freeze
        @lineage = lineage.freeze
        @context = context&.to_sym
        @caveat = caveat.freeze
        freeze
      end

      # True for an immortalised line, whose epigenome is its own.
      def line? = @kind == :line

      # True for cells taken from a donor rather than grown as a line.
      def primary? = @kind == :primary

      # The one line a report prints to say where a measurement came from.
      def provenance = "#{@label} (#{@ontology}, #{@kind})"
    end

    # The biosamples this version knows, chosen because they are the ones the
    # therapeutic modules already design for, plus the lines most public
    # chromatin data was measured in. A deployment can register its own.
    #
    # The caveat is part of the record, not decoration: a line's chromatin is
    # a fact about that line, and every report that leans on one says so.
    CELL_TYPES = {
      hek293: CellType.new(
        name: :hek293, label: "HEK293", kind: :line, ontology: "EFO:0001182",
        lineage: "embryonic kidney, adenovirus-transformed",
        caveat: "A transformed line with an aneuploid, rearranged genome. Convenient to " \
                "transfect and unlike any therapeutic target cell."
      ),
      k562: CellType.new(
        name: :k562, label: "K562", kind: :line, ontology: "EFO:0002067",
        lineage: "chronic myeloid leukaemia, erythroid-like",
        caveat: "The ENCODE tier-1 line, so most tracks exist here first. It is a " \
                "leukaemia line: its erythroid programme is not an HSPC's."
      ),
      hepg2: CellType.new(
        name: :hepg2, label: "HepG2", kind: :line, ontology: "EFO:0001187",
        lineage: "hepatoblastoma",
        caveat: "Stands in for the liver in most public data and under-represents " \
                "a primary hepatocyte's drug-metabolising programme."
      ),
      gm12878: CellType.new(
        name: :gm12878, label: "GM12878", kind: :line, ontology: "EFO:0002784",
        lineage: "lymphoblastoid, EBV-transformed B cell",
        caveat: "EBV transformation reshapes the B-cell epigenome; the karyotype is " \
                "normal, which is why so much reference data sits here."
      ),
      hspc: CellType.new(
        name: :hspc, label: "CD34+ haematopoietic stem and progenitor cell", kind: :primary,
        ontology: "CL:0000037", lineage: "bone marrow or mobilised peripheral blood",
        context: :hspc,
        caveat: "A mixed population: a track is the average of stem cells and " \
                "progenitors at several stages, not one cell's chromatin."
      ),
      t_cell: CellType.new(
        name: :t_cell, label: "Primary CD4+ T lymphocyte", kind: :primary,
        ontology: "CL:0000624", lineage: "peripheral blood", context: :t_cell,
        caveat: "Activation changes accessibility across the genome within hours, so " \
                "the stimulation state of the sample is part of the measurement."
      ),
      hepatocyte: CellType.new(
        name: :hepatocyte, label: "Primary hepatocyte", kind: :primary,
        ontology: "CL:0000182", lineage: "liver", context: :hepatocyte,
        caveat: "De-differentiates in culture within days: a track from cultured " \
                "hepatocytes drifts away from the liver it came from."
      ),
      ipsc: CellType.new(
        name: :ipsc, label: "Induced pluripotent stem cell", kind: :line,
        ontology: "EFO:0004905", lineage: "reprogrammed somatic cell", context: :ipsc,
        caveat: "Carries residual methylation from the cell it was reprogrammed from, " \
                "and lines from the same donor can differ from each other."
      ),
      neuron: CellType.new(
        name: :neuron, label: "iPSC-derived neuron", kind: :derived,
        ontology: "CL:0000540", lineage: "central nervous system", context: :neuron,
        caveat: "A differentiation protocol's product, which is not an adult neuron; " \
                "the protocol belongs in the record beside the track."
      ),
      muscle: CellType.new(
        name: :muscle, label: "Skeletal muscle myotube", kind: :derived,
        ontology: "CL:0002372", lineage: "skeletal muscle", context: :muscle,
        caveat: "Myotubes are multinucleated and post-mitotic; a per-cell figure read " \
                "off a myotube track has no single nucleus behind it."
      ),
      rpe: CellType.new(
        name: :rpe, label: "Retinal pigment epithelium", kind: :primary,
        ontology: "CL:0002586", lineage: "retina", context: :rpe,
        caveat: "The ARPE-19 line and primary RPE differ in pigmentation and in " \
                "chromatin; which one a track came from matters."
      ),
      airway: CellType.new(
        name: :airway, label: "Airway basal epithelial cell", kind: :primary,
        ontology: "CL:0002633", lineage: "respiratory epithelium", context: :airway,
        caveat: "Air-liquid interface culture changes the programme substantially " \
                "compared with submerged culture."
      )
    }.freeze

    # What is said when a query arrives without a cell type. It names the
    # refusal rather than choosing a default, because a default would be
    # indistinguishable from an answer.
    NO_CELL_TYPE = "give a cell type: an epigenetic state is a property of a cell type, " \
                   "not of a locus. An answer read in the wrong cell type looks exactly " \
                   "like the answer from the right one, so this query is refused rather " \
                   "than defaulted."

    # The registry's lookups, on the class the biosamples are instances of.
    class CellType
      class << self
        # :call-seq:
        #   CellType.find(name) -> cell type
        #
        # The biosample +name+ names. Raises UnknownComponentError for anything
        # else, and refuses a blank name with NO_CELL_TYPE.
        def find(name)
          return name if name.is_a?(CellType)
          raise Error, NO_CELL_TYPE if name.nil? || name.to_s.strip.empty?

          key = name.to_s.strip.downcase.gsub(/[^a-z0-9]+/, "_").sub(/_\z/, "").to_sym
          CELL_TYPES[key] ||
            CELL_TYPES.values.find { |cell| cell.label.downcase == name.to_s.strip.downcase } ||
            raise(UnknownComponentError,
                  "unknown cell type #{name.inspect}; known: #{names.join(", ")}")
        end

        # Every biosample, in registration order.
        def all = CELL_TYPES.values

        # The names of every biosample.
        def names = CELL_TYPES.keys

        # Biosamples taken from a donor rather than grown as a line.
        def primary = all.select(&:primary?)

        # :call-seq:
        #   CellType.require!(name) -> cell type
        #
        # The biosample +name+ names, refusing a missing one. Every reader and
        # every query in this module goes through here.
        def require!(name) = find(name)

        # :call-seq:
        #   CellType.agree!(measured, asked) -> cell type
        #
        # Checks that a track measured in +measured+ answers a question asked
        # about +asked+, and refuses when it does not. Silently answering from
        # the wrong biosample is the failure this whole module exists to avoid.
        def agree!(measured, asked)
          want = require!(asked)
          got = require!(measured)
          return want if want.name == got.name

          raise Error,
                "the track was measured in #{got.label} and the question is about " \
                "#{want.label}. These are different epigenomes; no answer is given for " \
                "a cell type nobody measured."
        end
      end
    end
  end
end
