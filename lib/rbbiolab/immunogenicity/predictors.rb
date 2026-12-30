# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../errors"
require_relative "../immunogenicity"

module RbBioLab
  module Immunogenicity
    # The registry of epitope predictors the user has installed.
    #
    # Nothing is bundled and nothing is reimplemented. A predictor is a callable
    # that takes a list of peptides and an HLA allele and answers with a measure
    # per peptide; what that measure means is the predictor's business, and its
    # name and version travel with every answer that used it, so a report can be
    # traced to the model that produced it.
    #
    # The two worth installing, with their terms as of this release:
    #
    # * **MHCflurry** — Apache-2.0, so it may be installed as a dependency and
    #   its predictions redistributed. Current release 2.5.45.
    # * **NetMHCpan** — a DTU academic licence: free for academic use, not
    #   redistributable, and commercial use needs a licence from DTU. It is
    #   registered here by the user, never shipped.
    module Predictors
      # What a predictor must do, stated once so that a plug-in author has
      # something to write against.
      CONTRACT =
        "A predictor is called with (peptides, allele:) and answers an Array of Hashes, one " \
        "per peptide, each holding at least :peptide and :measure. It must not raise for a " \
        "peptide it cannot score: it answers nil for that peptide's measure, because a missing " \
        "score and a low score are different statements."

      # The predictors this project knows about, with their terms. Knowing about
      # one is not shipping it.
      KNOWN = {
        mhcflurry: { label: "MHCflurry", licence: "Apache-2.0",
                     redistributable: true,
                     note: "installable as a dependency and its output may be passed on; " \
                           "class I only",
                     citation: "O'Donnell et al. 2020, Cell Syst 11:42" },
        netmhcpan: { label: "NetMHCpan", licence: "DTU academic licence",
                     redistributable: false,
                     note: "free for academic use, not redistributable, commercial use needs " \
                           "a licence from DTU; the user installs it themselves",
                     citation: "Reynisson et al. 2020, Nucleic Acids Res 48:W449" }
      }.freeze

      # One registered predictor.
      Entry = Struct.new(:name, :version, :description, :callable, keyword_init: true) do
        # Runs the predictor over a list of peptides.
        def run(peptides, allele: nil)
          answer = callable.call(peptides, allele: allele)
          raise Error, "predictor #{name} must answer an Array, one entry per peptide" unless
            answer.is_a?(Array)

          answer
        end

        # Hash form for reports and the windows.
        def to_h = { name: name, version: version, description: description }
      end

      class << self
        # Everything registered right now.
        def all = registry.values

        # The predictors this project knows about, shipped or not.
        def known = KNOWN

        # :call-seq:
        #   Predictors.register(name, version:, description: nil, callable: nil) { … } -> Entry
        #
        # Registers a predictor the user has installed.
        def register(name, version:, description: nil, callable: nil, &block)
          code = callable || block
          raise Error, "a predictor needs a callable. #{CONTRACT}" if code.nil?

          registry[name.to_sym] = Entry.new(name: name.to_sym, version: version,
                                            description: description, callable: code)
        end

        # One registered predictor.
        def [](name)
          registry.fetch(name.to_sym) do
            raise UnknownComponentError,
                  "no predictor #{name.inspect} is installed. #{known_note(name)}"
          end
        end

        # Whether a predictor is installed.
        def installed?(name) = registry.key?(name.to_sym)

        # :call-seq:
        #   Predictors.run(name, peptides, allele: nil) -> Hash
        #
        # Runs an installed predictor, with its name and version on the answer.
        def run(name, peptides, allele: nil)
          predictor = self[name]
          { predictor: predictor.name, version: predictor.version, allele: allele,
            results: predictor.run(peptides, allele: allele),
            note: "scored by #{predictor.name} #{predictor.version}; a binding measure is not " \
                  "an immune response, and this application does not turn one into the other" }
        end

        # Forgets every registered predictor, which a test wants.
        def clear = registry.clear

        private

        # The registry itself.
        def registry = @registry ||= {}

        # What to say about a predictor that is not installed.
        def known_note(name)
          entry = KNOWN[name.to_sym]
          return "Nothing is installed; #{CONTRACT}" if entry.nil?

          "#{entry[:label]} is #{entry[:licence]} and #{entry[:note]}. Nothing of it ships " \
            "with this application."
        end
      end
    end
  end
end
