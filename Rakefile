# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "rake/clean"

NATIVE_DIR = File.join(__dir__, "native", "rbbiolab_native")
CLEAN.include("artifacts", "doc")

desc "Build the Rust native extension in release mode"
task :native do
  sh("cargo build --release --manifest-path #{File.join(NATIVE_DIR, "Cargo.toml")}")
end

desc "Run the Ruby unit tests (RSpec)"
task :spec do
  sh("bundle exec rspec")
end

desc "Run the Rust unit tests"
task :spec_native do
  sh("cargo test --manifest-path #{File.join(NATIVE_DIR, "Cargo.toml")}")
end

desc "Run RuboCop"
task :rubocop do
  sh("bundle exec rubocop")
end

desc "Run rustfmt and Clippy"
task :clippy do
  manifest = File.join(NATIVE_DIR, "Cargo.toml")
  sh("cargo fmt --manifest-path #{manifest} --check")
  sh("cargo clippy --manifest-path #{manifest} --all-targets -- -D warnings")
end

desc "Run every linter"
task lint: %i[rubocop clippy]

desc "Run the behavioural tests (Cucumber)"
task :cucumber do
  sh("bundle exec cucumber")
end

desc "Run the visual scenarios (see VISUAL.md)"
task :visual do
  scenario = ENV.fetch("SCENARIO", nil)
  sh("ruby #{File.join(__dir__, "spec", "visual", "run.rb")} #{scenario}".strip)
end

desc "Generate the RDoc API reference into doc/"
task :rdoc do
  require_relative "lib/rbbiolab/version"
  sh("bundle exec rdoc --output doc --title 'RbBioLab AI #{RbBioLab::VERSION}' lib")
end

desc "Unit tests and linters — the check run once per function increment"
task test: %i[spec spec_native lint]

desc "Everything CI runs"
task ci: %i[native test cucumber visual]

desc "Build the Linux AppImage"
task appimage: :native do
  sh(File.join(__dir__, "packaging", "appimage", "build.sh"))
end

task default: :test
