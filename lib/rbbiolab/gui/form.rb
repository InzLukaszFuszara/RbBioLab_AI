# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../parameters"
require_relative "../design/nuclease"

module RbBioLab
  module Gui
    # The parameters a command window asks for, as a model the window builds
    # fields from.
    #
    # A form is declared as a list of +Parameters+ keys, and everything else —
    # the label, the kind of field, the choices it offers, the default it starts
    # with, how the text the user typed becomes a value — comes from the one
    # declaration of that parameter. A flag added to the command line therefore
    # appears in the window as a field, and a field cannot ask for something the
    # command line does not understand.
    #
    # The form holds no widgets, so a window's questions can be checked without
    # a display.
    #
    #   form = RbBioLab::Gui::Form.new(:guides, %i[fasta nuclease top])
    #   form.set(:top, "10")
    #   form.values    # => { nuclease: "SpCas9", top: 10 }
    #
    class Form
      # Where a kind's choices come from when the declaration names a list
      # rather than giving one.
      CHOICE_SOURCES = {
        nucleases: -> { Design::Nuclease.names },
        cell_types: -> { RbBioLab::Epigenome::CellType.names },
        clocks: -> { RbBioLab::Epigenome::Clocks.names },
        link_methods: -> { RbBioLab::Epigenome::Regulatory::LINK_METHODS.keys }
      }.freeze

      # [Symbol] the command the form belongs to.
      attr_reader :command
      # [Array<Hash>] the parameters asked for, in order.
      attr_reader :fields

      # :call-seq:
      #   Form.new(command, keys, required: []) -> form
      #
      # +keys+ are Parameters keys, in the order the window asks for them.
      # +required+ are the ones a command cannot run without.
      def initialize(command, keys, required: [])
        @command = command.to_sym
        @fields = keys.map { |key| Parameters.fetch(key) }
        @required = required.map(&:to_sym)
        @entered = {}
      end

      # :call-seq:
      #   set(key, text) -> value
      #
      # Records what the user typed or chose. An empty field means "not given",
      # not an empty string, so clearing a field puts the command back to where
      # it was before anything was typed.
      def set(key, text)
        key = key.to_sym
        field = Parameters.fetch(key)
        raise UnknownComponentError, "#{@command} does not ask for #{key}" unless asks?(key)

        return @entered.delete(key) if blank?(text) && field[:kind] != :flag

        @entered[key] = Parameters.convert(field, text)
      end

      # What the user has entered, or the value the parameter starts with.
      def value(key)
        key = key.to_sym
        return @entered[key] if @entered.key?(key)

        Parameters.fetch(key)[:default]
      end

      # Whether the form asks for +key+ at all.
      def asks?(key) = @fields.any? { |field| field[:key] == key.to_sym }

      # The choices a field offers, or nil where it is free text. A declaration
      # may name a list that the domain layer owns, so that a nuclease the
      # domain gained appears in the window without being written down twice.
      def choices(key)
        declared = Parameters.fetch(key)[:choices]
        return nil if declared.nil?
        return declared if declared.is_a?(Array)

        CHOICE_SOURCES.fetch(declared).call
      end

      # :call-seq:
      #   values -> hash
      #
      # The options hash the command is given: the same keys, and the same
      # values, a flag would have produced.
      def values
        @fields.each_with_object({}) do |field, options|
          value = value(field[:key])
          options[field[:key]] = value unless value.nil?
        end
      end

      # The required parameters still missing, by key.
      def missing = @required.reject { |key| @entered.key?(key) || !value(key).nil? }

      # Whether the command can be run with what has been entered.
      def complete? = missing.empty?

      # One line saying what is still needed, in the words the window shows.
      def needs
        return nil if complete?

        labels = missing.map { |key| Parameters.fetch(key)[:flag] }
        "still needed: #{labels.join(", ")}"
      end

      private

      # A field left alone, whatever the widget returned for "nothing".
      def blank?(text) = text.nil? || (text.respond_to?(:empty?) && text.empty?)
    end
  end
end
