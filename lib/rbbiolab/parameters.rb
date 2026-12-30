# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "errors"
require_relative "parameters/not_stated"
require_relative "parameters/sequence"
require_relative "parameters/construct"
require_relative "parameters/laboratory"
require_relative "parameters/epigenome"
require_relative "parameters/engineering"
require_relative "parameters/consequence"
require_relative "parameters/immunity"
require_relative "parameters/multiomic"
require_relative "parameters/analysis"
require_relative "parameters/product"
require_relative "parameters/integration"
require_relative "parameters/browser"
require_relative "parameters/ensemble"
require_relative "parameters/crop"
require_relative "parameters/livestock"
require_relative "parameters/splicing"

module RbBioLab
  # Every input the application takes, declared once.
  #
  # The command line and the window ask for the same things, and until v1.1.1
  # they asked for them separately: the flags were declared one by one inside
  # +CLI::Options+, where a window could not read them. A flag declared in one
  # place and a field declared in another drift apart, and the collisions this
  # table turned up are what that drift looks like — +--sample+ named both a
  # Sanger trace and a VCF sample, +--cells+ named both a reaction size and a
  # cell population, and +--evidence+ named both a list and a file.
  #
  # A parameter declares its +key+ (what the command's own code reads), its
  # +flag+ and +arg+ (what the command line takes), its +kind+ (what a value
  # looks like, which the window turns into a field), its +help+, and where
  # useful a +default+ and the +choices+ it allows.
  #
  #   RbBioLab::Parameters.fetch(:nuclease)[:choices]  # => :nucleases
  #   RbBioLab::Parameters.convert(:max_mismatches, "3")  # => 3
  #
  module Parameters
    # The groups, in the order the help text lists them.
    GROUPS = {
      sequence: Sequence::SEQUENCE, design: Sequence::DESIGN, target: Sequence::TARGET,
      data: Sequence::DATA, editor: Construct::EDITOR, donor: Construct::DONOR,
      part: Construct::PART, delivery: Construct::DELIVERY, validation: Laboratory::VALIDATION,
      readout: Laboratory::READOUT, model: Laboratory::MODEL, lab: Laboratory::LAB,
      lab_item: Laboratory::LAB_ITEM, translational: Laboratory::TRANSLATIONAL,
      record: Laboratory::RECORD, output: Laboratory::OUTPUT,
      track: Epigenome::TRACK, methylation: Epigenome::METHYLATION,
      architecture: Epigenome::ARCHITECTURE, chromatin_design: Epigenome::DESIGN,
      epigenome_editing: Epigenome::EDITING, epigenome_marks: Epigenome::MARKS,
      proteome: Epigenome::PROTEOME, fusion: Engineering::FUSION,
      effector_split: Engineering::SPLIT, effector_sequences: Engineering::SEQUENCES,
      transcript: Consequence::TRANSCRIPT, bystanders: Consequence::BYSTANDERS,
      cassette_position: Consequence::CASSETTE, epitopes: Immunity::EPITOPES,
      novelty: Immunity::NOVELTY, validation_plan: Multiomic::PLAN,
      phasing: Multiomic::PHASING, peptides: Multiomic::PEPTIDES,
      tooling: Analysis::TOOLING, database: Analysis::DATABASE,
      recording: Analysis::RECORDING, batch: Product::BATCH,
      monitoring: Product::MONITORING, chain: Integration::CHAIN,
      alleles: Integration::ALLELES, response: Integration::RESPONSE,
      view_tracks: Browser::TRACKS, view_contacts: Browser::CONTACTS,
      view_features: Browser::FEATURES, opening: Ensemble::OPENING,
      modifications: Ensemble::MODIFICATIONS, crop_genome: Crop::GENOME,
      crop_copies: Crop::COPIES, crop_excision: Crop::EXCISION,
      crop_elements: Crop::ELEMENTS, livestock_segregating: Livestock::SEGREGATING,
      livestock_route: Livestock::ROUTE, livestock_survey: Livestock::SURVEY,
      splicing_allele: Splicing::ALLELE_SEQUENCE, splicing_exons: Splicing::EXONS
    }.freeze

    # Every parameter, in declaration order.
    ALL = GROUPS.values.flatten.map(&:freeze).freeze

    # The kinds a value can take. A kind says what the command line parses and
    # what field the window builds, and nothing else.
    KINDS = %i[text bases file save integer float choice list integer_list float_list
               pairs float_pairs flag].freeze

    module_function

    # :call-seq:
    #   Parameters.all -> array
    #
    # Every parameter, in declaration order.
    def all = ALL

    # The parameters of one group, e.g. +:delivery+.
    def group(name)
      GROUPS.fetch(name.to_sym) { raise UnknownComponentError, "unknown group #{name.inspect}" }
    end

    # The parameter a key names.
    def fetch(key)
      key = key.to_sym
      ALL.find { |parameter| parameter[:key] == key } ||
        raise(UnknownComponentError, "unknown parameter #{key.inspect}")
    end

    # Whether a key is declared at all.
    def key?(key) = ALL.any? { |parameter| parameter[:key] == key.to_sym }

    # The options hash a command starts from. Only a parameter marked +preset+
    # is in it: the others declare a +default+ so that the help text and the
    # window's field can show it, while the command's own code keeps deciding
    # what a missing value means.
    def defaults
      ALL.select { |parameter| parameter[:preset] }
         .to_h { |parameter| [parameter[:key], parameter[:default]] }
    end

    # :call-seq:
    #   Parameters.convert(key, text) -> value
    #
    # The value a key takes from the text the user typed, whether that text
    # came from a flag or from a field in a window.
    def convert(key, text)
      parameter = key.is_a?(Hash) ? key : fetch(key)
      case parameter[:kind]
      when :integer then integer(parameter, text)
      when :float then float(parameter, text)
      when :pairs then pairs(text)
      when :float_pairs then pairs(text).transform_values { |value| float(parameter, value) }
      when :flag then !text.nil? && text != false
      when :choice then choice(text)
      else convert_list(parameter, text)
      end
    end

    # The list kinds, and anything else, which is the text as it was typed.
    def convert_list(parameter, text)
      case parameter[:kind]
      when :list then list(text)
      when :integer_list then list(text).map { |value| integer(parameter, value) }
      when :float_list then list(text).map { |value| float(parameter, value) }
      else text
      end
    end

    # What a dropdown sends: the value chosen, or nothing where the field says
    # the user has not answered. See Parameters::NOT_STATED.
    def choice(text) = text.to_s == NOT_STATED ? nil : text

    # A whole number, or a refusal naming the flag it came from.
    def integer(parameter, text)
      Integer(text.to_s.strip, 10)
    rescue ArgumentError, TypeError
      raise ValidationError, "#{parameter[:flag]} takes a whole number, not #{text.inspect}"
    end

    # A decimal number, or a refusal naming the flag it came from.
    def float(parameter, text)
      Float(text.to_s.strip)
    rescue ArgumentError, TypeError
      raise ValidationError, "#{parameter[:flag]} takes a number, not #{text.inspect}"
    end

    # A comma-separated list, with the spaces around each entry removed.
    def list(text)
      return text if text.is_a?(Array)

      text.to_s.split(",").map(&:strip).reject(&:empty?)
    end

    # NAME=VALUE pairs, as a hash. The value may itself hold an "=", which is
    # why only the first one separates.
    def pairs(text)
      return text if text.is_a?(Hash)

      list(text).to_h { |pair| pair.split("=", 2) }
    end
  end
end
