# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "optparse"
require_relative "../parameters"

module RbBioLab
  class CLI
    # The command line's flags, built from +RbBioLab::Parameters+.
    #
    # Until v1.1.1 each flag was declared here with its own +parser.on+ call,
    # which meant the window could not read them and had to declare its fields
    # again. The declarations now live in +Parameters+, where both front ends
    # read them, and this module is only the part that turns a declaration into
    # an +OptionParser+ switch.
    module Options
      private

      # Parses the options shared by every command. A flag means the same thing
      # whichever command is given, because there is one declaration of it.
      def parse(argv)
        options = Parameters.defaults
        OptionParser.new do |parser|
          parser.banner = "Usage: rbbiolab <command> [options]"
          Parameters.all.each { |parameter| declare(parser, parameter, options) }
        end.parse(argv)
        options
      end

      # One flag. A flag without an argument sets the value it declares, which
      # is +true+ for all but +--not-cell-autonomous+, where the flag says that
      # something is not so.
      def declare(parser, parameter, options)
        key = parameter[:key]
        if parameter[:kind] == :flag
          value = parameter.fetch(:value, true)
          parser.on(parameter[:flag], parameter[:help]) { options[key] = value }
        else
          switch = "#{parameter[:flag]} #{parameter[:arg]}"
          parser.on(switch, parameter[:help]) do |text|
            options[key] = Parameters.convert(parameter, text)
          end
        end
      end

      # The flag summary of +rbbiolab help+, built from the same declarations,
      # so a flag cannot be added without appearing there. One group of flags
      # per paragraph, wrapped to a terminal's width.
      def option_lines
        Parameters::GROUPS.flat_map do |_group, parameters|
          wrap(parameters.map { |parameter| switch_text(parameter) })
        end
      end

      # The switches of one group, wrapped into lines that fit a terminal.
      def wrap(switches, width: 94)
        switches.each_with_object([]) do |switch, lines|
          if lines.empty? || "#{lines.last} #{switch}".length > width
            lines << "  #{switch}"
          else
            lines[-1] = "#{lines.last} #{switch}"
          end
        end
      end

      # How one flag is written in the summary.
      def switch_text(parameter)
        parameter[:kind] == :flag ? parameter[:flag] : "#{parameter[:flag]} #{parameter[:arg]}"
      end
    end
  end
end
