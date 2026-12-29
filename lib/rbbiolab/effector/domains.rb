# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../errors"
require_relative "../evidence"
require_relative "../effector"

module RbBioLab
  module Effector
    # The parts an editor is built from: the enzyme itself, the effector it
    # carries, the linkers between them, the localisation signals and the tags.
    #
    # Each entry holds a **length, a source and a licence** — never a sequence.
    # The same rule as the cloning parts catalogue, for the same reason: a
    # protein sequence written from memory looks right and is wrong, and some of
    # these are distributed under terms that forbid redistribution anyway.
    #
    #   RbBioLab::Effector::Domains[:SpCas9].residues     # => 1368
    #   RbBioLab::Effector::Domains[:SpCas9].sequence     # raises until loaded
    #
    module Domains
      # Said whenever a domain is listed.
      NO_SEQUENCE =
        "No protein sequence ships with this application. Each domain here carries its " \
        "length, where to obtain it and the terms it comes under; supply the sequence from " \
        "your own file with Domains.load before anything is assembled."

      # One domain of a fusion.
      Domain = Struct.new(:name, :role, :label, :residues, :source, :licence, :note,
                          keyword_init: true) do
        # True when a sequence has been supplied for this domain.
        def loaded? = Domains.store.key?(name)

        # The domain's residues. Raises UnknownComponentError until they are
        # loaded, which is deliberate: the alternative is inventing them.
        def sequence
          Domains.store.fetch(name) do
            raise UnknownComponentError,
                  "no sequence loaded for #{name}: supply it with " \
                  "Domains.load(#{name.inspect}, path: …). #{NO_SEQUENCE}"
          end
        end

        # The attribution that travels with any construct holding this domain.
        def attribution = "#{label}: #{source}, #{licence}"

        # Hash form for reports, the command line and the windows.
        def to_h
          { name: name, role: role, label: label, residues: residues, source: source,
            licence: licence, note: note, loaded: loaded? }.compact
        end
      end

      # The domains this version designs with.
      CATALOGUE = {
        SpCas9: Domain.new(
          name: :SpCas9, role: :enzyme, label: "Streptococcus pyogenes Cas9", residues: 1_368,
          source: "Addgene #42230 and many others",
          licence: "Addgene material transfer terms apply to the plasmid",
          note: "4.1 kb of coding sequence, which is what forces the split for an AAV."
        ),
        dCas9: Domain.new(
          name: :dCas9, role: :enzyme, label: "Catalytically dead SpCas9 (D10A, H840A)",
          residues: 1_368, source: "Addgene #47106 and others",
          licence: "Addgene material transfer terms apply to the plasmid",
          note: "Same size as SpCas9: a dCas9 fusion is no easier to package."
        ),
        SaCas9: Domain.new(
          name: :SaCas9, role: :enzyme, label: "Staphylococcus aureus Cas9", residues: 1_053,
          source: "Addgene #61591", licence: "Addgene material transfer terms",
          note: "Small enough that a single-AAV editor is possible, at a longer PAM."
        ),
        ABE8e: Domain.new(
          name: :ABE8e, role: :enzyme, label: "Adenine base editor 8e (TadA-8e–nCas9)",
          residues: 1_532, source: "Addgene #138489",
          licence: "Addgene material transfer terms; commercial use needs the depositor's licence",
          note: "The deaminase adds about 165 residues to the nickase."
        ),
        KRAB: Domain.new(
          name: :KRAB, role: :effector, label: "KRAB repressor domain (KOX1)", residues: 75,
          source: "Addgene #110820 and others", licence: "Addgene material transfer terms",
          note: "Small; the usual first choice where cargo is tight."
        ),
        VPR: Domain.new(
          name: :VPR, role: :effector, label: "VP64–p65–Rta activator", residues: 573,
          source: "Addgene #63798", licence: "Addgene material transfer terms",
          note: "Strong activation at a cost of about 1.7 kb of coding sequence."
        ),
        "DNMT3A-3L": Domain.new(
          name: :"DNMT3A-3L", role: :effector, label: "DNMT3A catalytic domain with DNMT3L",
          residues: 580, source: "Addgene #71666 and others",
          licence: "Addgene material transfer terms",
          note: "Writes methylation; pair with KRAB for the CRISPRoff arrangement."
        ),
        bpNLS: Domain.new(
          name: :bpNLS, role: :localisation, label: "Bipartite SV40 nuclear-localisation signal",
          residues: 16, source: "Published peptide; see the construct it came from",
          licence: "No restriction on a 16-residue signal peptide",
          note: "Two of them, one at each terminus, is the usual arrangement and measurably " \
                "better than one."
        ),
        NES: Domain.new(
          name: :NES, role: :localisation, label: "Nuclear export signal (HIV-1 Rev)",
          residues: 12, source: "Published peptide",
          licence: "No restriction on a 12-residue signal peptide",
          note: "For keeping an editor out of the nucleus until it is wanted."
        ),
        HA: Domain.new(
          name: :HA, role: :tag, label: "HA epitope tag", residues: 9,
          source: "Published peptide", licence: "No restriction",
          note: "For detection; adds nothing to function and little to cargo."
        ),
        FLAG: Domain.new(
          name: :FLAG, role: :tag, label: "3×FLAG epitope tag", residues: 22,
          source: "Published peptide",
          licence: "FLAG is a Sigma-Aldrich trademark; the peptide itself is unencumbered",
          note: "Useful for pull-down; check your own licence for commercial use of the " \
                "antibody, not the peptide."
        ),
        dTAG: Domain.new(
          name: :dTAG, role: :control, label: "FKBP12 F36V degron", residues: 107,
          source: "Addgene #91792 and others", licence: "Addgene material transfer terms",
          note: "Degrades the whole fusion within hours of adding the ligand: the cleanest " \
                "way to end an exposure."
        ),
        AID: Domain.new(
          name: :AID, role: :control, label: "Auxin-inducible degron (mAID)", residues: 68,
          source: "Addgene #72825 and others", licence: "Addgene material transfer terms",
          note: "Needs the TIR1 component as well; two constructs to deliver."
        )
      }.freeze

      # The linkers between domains, which is a real decision and not padding.
      LINKERS = {
        GS: { residues: 4, sequence_pattern: "GGGGS repeats", rigidity: :flexible,
              note: "The default flexible linker. Repeats of GGGGS; more repeats give more " \
                    "freedom and more protease-accessible backbone.",
              citation: "Chen et al. 2013, Adv Drug Deliv Rev 65:1357" },
        XTEN: { residues: 16, sequence_pattern: "XTEN 16-mer", rigidity: :flexible,
                note: "The linker the base editors use between the deaminase and the " \
                      "nickase; longer reach than a short GS.",
                citation: "Komor et al. 2016, Nature 533:420" },
        EAAAK: { residues: 5, sequence_pattern: "EAAAK repeats", rigidity: :rigid,
                 note: "A helical, rigid linker: use it to hold two domains apart at a " \
                       "fixed distance rather than to let them find each other.",
                 citation: "Arai et al. 2001, Protein Eng 14:529" }
      }.freeze

      class << self
        # The store of sequences the user has supplied, by domain name.
        def store = @store ||= {}

        # Every catalogued domain name.
        def names = CATALOGUE.keys

        # :call-seq:
        #   Domains[name] -> Domain
        #
        # Looks up a catalogued domain. Raises UnknownComponentError otherwise.
        def [](name)
          CATALOGUE.fetch(name.to_sym) do
            raise UnknownComponentError,
                  "unknown domain #{name.inspect}; known: #{names.join(", ")}"
          end
        end

        # The domains of one role: +:enzyme+, +:effector+, +:localisation+,
        # +:tag+ or +:control+.
        def of_role(role) = CATALOGUE.each_value.select { |domain| domain.role == role.to_sym }

        # Every catalogued domain.
        def all = CATALOGUE.values

        # :call-seq:
        #   Domains.load(name, path: nil, sequence: nil) -> Domain
        #
        # Supplies the residues of a domain from the user's own file. The length
        # is checked against the catalogue and a sequence far off it is refused,
        # because a silently wrong domain is worse than a missing one.
        def load(name, path: nil, sequence: nil)
          domain = self[name]
          residues = (sequence || File.read(path.to_s)).to_s.gsub(/\s+|^>.*$/, "")
          check_length(domain, residues)
          store[domain.name] = residues
          domain
        end

        # Forgets every loaded sequence, which a test or a new project wants.
        def unload_all = store.clear

        # The linkers this version designs with.
        def linkers = LINKERS.keys

        # One linker, with what it is for.
        def linker(name)
          LINKERS.fetch(name.to_sym) do
            raise UnknownComponentError,
                  "unknown linker #{name.inspect}; known: #{linkers.join(", ")}"
          end
        end

        # What can be said about a loaded domain, with its level. A sequence the
        # user supplied is measured here only in the sense that they have it;
        # the catalogue entry itself is published.
        def claim(name)
          domain = self[name]
          Evidence.claim("#{domain.label}: #{domain.residues} residues", :published_once,
                         source: domain.source, note: domain.licence)
        end

        private

        # Refuses a sequence whose length is far from the catalogued one.
        def check_length(domain, residues)
          return if domain.residues.nil? || residues.empty?

          allowed = [(domain.residues * 0.2).ceil, 10].max
          return if (residues.length - domain.residues).abs <= allowed

          raise ValidationError,
                "#{domain.name} is #{domain.residues} residues in the catalogue and the " \
                "sequence given is #{residues.length}: check that this is the right domain."
        end
      end
    end
  end
end
