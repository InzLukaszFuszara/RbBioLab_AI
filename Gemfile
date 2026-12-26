# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

source "https://rubygems.org"

gemspec

group :development, :test do
  gem "cucumber", "~> 12.0"
  gem "rake", "~> 13.0"
  gem "rdoc", ">= 6.6"
  gem "rspec", "~> 3.13"
  gem "rubocop", "~> 1.69"
end

# GTK4 bindings are optional: the core, the CLI and the test suite run without
# them, and building them needs the GTK 4 development packages. Install with:
#
#   RBBIOLAB_WITH_GUI=1 bundle install
#
install_if -> { ENV["RBBIOLAB_WITH_GUI"] == "1" } do
  gem "gtk4", ">= 4.2", require: false
end
