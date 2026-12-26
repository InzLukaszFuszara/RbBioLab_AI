# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

source "https://rubygems.org"

gemspec

group :development, :test do
  gem "cucumber", "~> 12.0"
  gem "rake", "~> 13.0"
  gem "rdoc", ">= 6.6"
  # Used by the exporter specs to check that the SBOL document parses. REXML is
  # a Ruby standard library gem under the BSD-2-Clause licence, which GPL-3
  # permits; nothing in the library itself depends on it.
  gem "rexml", "~> 3.3"
  gem "rspec", "~> 3.13"
  gem "rubocop", "~> 1.69"
end

# The GTK4 bindings need the GTK 4 development packages. They are in their own
# group so that a machine without them can leave them out:
#
#   bundle config set --local without gui
#
# The core, the CLI and the unit tests run either way; the GUI visual scenarios
# report themselves as skipped when the bindings are absent.
group :gui do
  gem "gtk4", ">= 4.2", require: false
end
