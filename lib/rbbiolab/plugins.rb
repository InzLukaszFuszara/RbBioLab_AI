# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "errors"
require_relative "version"

module RbBioLab
  # The extension points, and the promise this project makes about them.
  #
  #   RbBioLab::Plugins.points.map(&:name)
  #   RbBioLab::Plugins.describe(:scoring).contract
  #   RbBioLab::Plugins.check!("1.0")      # raises on an incompatible plug-in
  #   RbBioLab::Plugins.installed          # what is registered right now
  #
  # A plug-in is how a licensed model, a locally trained one or a laboratory's
  # own parameters get into RbBioLab AI without this project shipping them.
  # That only works if the interface holds still, so at v1.0.0 the interfaces
  # below are frozen:
  #
  # * the arguments of each +register+ call,
  # * what the registered callable receives,
  # * what it must return, and what happens when it returns something else.
  #
  # Inside API_VERSION 1 those may gain optional arguments and nothing else. A
  # change that would break a plug-in written against this page needs a new
  # major API version, and both versions then work for a release, so nobody
  # finds out by having their model stop loading.
  #
  # What is deliberately *not* promised: the scores a built-in model returns,
  # the wording of any note or warning, and the private methods of the modules
  # that host these registries. A plug-in that reads those is reading
  # implementation, not interface.
  module Plugins
    # The frozen plug-in API version. Frozen at RbBioLab AI v1.0.0.
    API_VERSION = "1.0"

    # The release that froze it.
    FROZEN_IN = "1.0.0"

    # One extension point.
    Point = Struct.new(:name, :registry, :registers, :receives, :returns, :on_error,
                       :contract, :frozen_in, keyword_init: true) do
      # The module that holds the registry, resolved when it is asked for.
      def registry_module = Object.const_get(registry)

      # What is registered at this point right now.
      def installed
        module_with_names = registry_module
        module_with_names.respond_to?(:all) ? module_with_names.all : []
      end
    end

    # Every extension point, with its contract.
    POINTS = [
      { name: :scoring, registry: "RbBioLab::Design::Scoring::Models",
        registers: "register(name, version:, description: nil, callable: nil, &block)",
        receives: "a Design::Guide", returns: "a number between 0 and 1",
        on_error: "a value that is not a number raises Error, naming the model",
        contract: "On-target efficiency. A model's name and version go into every " \
                  "report that used it, so a result can be traced to the model that " \
                  "produced it.",
        frozen_in: "1.0.0" },
      { name: :repair_outcome, registry: "RbBioLab::Design::RepairOutcome::Models",
        registers: "register(name, version:, description: nil, callable: nil, &block)",
        receives: "the sequence context of a cut",
        returns: "a spectrum of outcomes with their fractions",
        on_error: "a spectrum whose fractions do not sum to one is reported, not " \
                  "silently normalised",
        contract: "Repair outcome prediction, so inDelphi or FORECasT can be used " \
                  "locally without this project reimplementing or shipping them.",
        frozen_in: "1.0.0" },
      { name: :reference_data, registry: "RbBioLab::Data::Source",
        registers: "the source registry, each entry carrying its licence and attribution",
        receives: "a fetch request for an identifier",
        returns: "the record, cached under the project's own cache",
        on_error: "a restricted source refuses to be bundled into an export unless " \
                  "the user confirms they hold a licence",
        contract: "Reference data. A source carries its licence, its attribution " \
                  "line and its rate limit, and the attribution follows the data " \
                  "into every report.",
        frozen_in: "1.0.0" },
      { name: :folding_parameters, registry: "RbBioLab::Model::Folding",
        registers: "Folding.mfe(sequence, stacks: your_table)",
        receives: "nothing: it is a table, keyed as Model::Energetics::RNA_RNA is",
        returns: "free energies in kcal/mol",
        on_error: "a key the table does not hold is treated as zero, and the fold " \
                  "says which parameter set it used",
        contract: "Nearest-neighbour parameters. A complete licensed or measured " \
                  "table is used without this project shipping one.",
        frozen_in: "1.0.0" },
      { name: :epitope_prediction,
        registry: "RbBioLab::Immunogenicity::Predictors",
        registers: "register(name, version:, description: nil, callable: nil, &block)",
        receives: "a list of peptides and an HLA allele",
        returns: "one entry per peptide, each with :peptide and :measure",
        on_error: "a peptide the model cannot score answers a nil measure, because a " \
                  "missing score and a low score are different statements",
        contract: "Peptide-MHC binding prediction, so that MHCflurry (Apache-2.0) or " \
                  "NetMHCpan (DTU academic, not redistributable) can be used locally " \
                  "without this project shipping or reimplementing either. No binding " \
                  "score of this project's own exists to fall back on.",
        frozen_in: "2.8.0" }
    ].freeze

    # What the freeze does and does not cover.
    PROMISE = [
      "Within API version #{API_VERSION}, an extension point may gain optional " \
      "arguments and nothing else.",
      "A change that would break a plug-in written against this page needs a new " \
      "major API version, and both work for one release.",
      "The scores a built-in model returns, the wording of notes and warnings, and " \
      "the private methods behind a registry are not part of the interface."
    ].freeze

    module_function

    # :call-seq:
    #   Plugins.points -> array
    #
    # Every extension point.
    def points
      @points ||= POINTS.map { |entry| Point.new(**entry).freeze }.freeze
    end

    # :call-seq:
    #   Plugins.describe(name) -> point
    #
    # One extension point by name. Raises Error for a name there is no point for.
    def describe(name)
      points.find { |point| point.name == name.to_s.to_sym } or
        raise Error, "no plug-in point #{name.inspect}: #{points.map(&:name).join(", ")}"
    end

    # :call-seq:
    #   Plugins.installed -> hash
    #
    # What is registered at each point right now, by point name.
    def installed
      points.to_h { |point| [point.name, point.installed.map { |entry| describe_entry(entry) }] }
    end

    # :call-seq:
    #   Plugins.compatible?(declared) -> boolean
    #
    # True when a plug-in declaring +declared+ works with this release. The
    # major version must match; a plug-in written against an earlier minor
    # version of the same major still works, because a minor version only ever
    # added something optional.
    def compatible?(declared)
      wanted = parse(declared)
      current = parse(API_VERSION)
      wanted[0] == current[0] && wanted[1] <= current[1]
    end

    # :call-seq:
    #   Plugins.check!(declared) -> true
    #
    # Raises Error unless the plug-in's declared API version works here, with
    # a message that says which side is behind.
    def check!(declared)
      return true if compatible?(declared)

      wanted = parse(declared)
      raise Error, incompatibility(declared, wanted)
    end

    # :call-seq:
    #   Plugins.manifest -> hash
    #
    # The whole frozen surface in one hash, for a report or a release note.
    def manifest
      { api_version: API_VERSION, frozen_in: FROZEN_IN, release: RbBioLab::VERSION,
        promise: PROMISE,
        points: points.map do |point|
          { name: point.name, registry: point.registry, registers: point.registers,
            receives: point.receives, returns: point.returns, on_error: point.on_error,
            contract: point.contract, frozen_in: point.frozen_in }
        end }
    end

    # The message for a plug-in this release cannot load.
    def incompatibility(declared, wanted)
      current = parse(API_VERSION)
      if wanted[0] == current[0]
        "this plug-in declares API version #{declared}, which is newer than this " \
          "release's #{API_VERSION}: it expects something added after this release"
      else
        "this plug-in declares API version #{declared} and this release speaks " \
          "#{API_VERSION}: a major version differs, so the interface it was written " \
          "against is not the one here"
      end
    end

    # A declared version as [major, minor]. Raises Error for one that is not a
    # version at all, rather than loading a plug-in on a guess.
    def parse(declared)
      major, minor = declared.to_s.split(".", 3)
      raise Error, "#{declared.inspect} is not a plug-in API version" if major.nil?

      [Integer(major), Integer(minor || 0)]
    rescue ArgumentError
      raise Error, "#{declared.inspect} is not a plug-in API version"
    end

    # One registered entry, in the shape a report wants.
    def describe_entry(entry)
      return entry.to_h if entry.respond_to?(:to_h)

      { name: entry.to_s }
    end
  end
end
