# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

$LOAD_PATH.unshift(File.expand_path("../../lib", __dir__))

require "rbbiolab"
require "rbbiolab/cli"
require "stringio"
require "tmpdir"

# The illustrative example sequences the features load.
EXAMPLES = File.expand_path("../../examples", __dir__)

# One scenario's state: the project, the sequence, the candidates and whatever
# the CLI printed. Scenarios talk about the application, never about a class.
class DesignWorld
  attr_accessor :sequence, :guides, :verdict, :project, :cli_output, :cli_errors, :status, :refusal

  def run_cli(*argv)
    out = StringIO.new
    err = StringIO.new
    @status = RbBioLab::CLI.new(out: out, err: err).run(argv)
    @cli_output = out.string
    @cli_errors = err.string
  end
end

World { DesignWorld.new }
