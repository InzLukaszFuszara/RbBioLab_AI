# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

$LOAD_PATH.unshift(File.expand_path("../lib", __dir__))

require "rbbiolab"

# Directory holding the illustrative example sequences.
EXAMPLES = File.expand_path("../examples", __dir__)

RSpec.configure do |config|
  config.expect_with(:rspec) { |c| c.syntax = :expect }
  config.disable_monkey_patching!
  config.order = :random
  Kernel.srand(config.seed)

  # Native kernels and their pure-Ruby fallbacks must agree. Specs tagged
  # :both_implementations run twice, once with each.
  config.define_derived_metadata(:both_implementations) do |metadata|
    metadata[:aggregate_failures] = true
  end
end

# Whether the Rust library is loadable in this run; specs that compare the two
# implementations are skipped, with a reason, when it is not.
NATIVE_AVAILABLE = RbBioLab::Native.available?
