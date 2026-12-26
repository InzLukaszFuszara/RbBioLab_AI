# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "lib/rbbiolab/version"

Gem::Specification.new do |spec|
  spec.name        = "rbbiolab"
  spec.version     = RbBioLab::VERSION
  spec.authors     = ["RbBioLab AI contributors"]
  spec.summary     = "Desktop workbench for in-silico genome-editing design"
  spec.description = <<~TEXT
    RbBioLab AI designs and analyses genome-editing experiments in silico:
    reference data, target selection, nuclease and guide design, repair donors,
    in-silico cloning, delivery planning, validation pipelines, modelling, an
    electronic lab notebook, and a safety gate that refuses germline editing.
    Research use only; not approved for use in humans.
  TEXT
  spec.homepage = "https://github.com/InzLukaszFuszara/RbBioLab_AI"
  spec.license  = "GPL-3.0-or-later"

  spec.required_ruby_version = ">= 3.1"

  spec.files = Dir[
    "lib/**/*.rb",
    "bin/*",
    "native/**/*.{rs,toml}",
    "*.md",
    "LICENSE",
    "LICENSES/*"
  ]
  spec.bindir      = "bin"
  spec.executables = ["rbbiolab"]
  spec.require_paths = ["lib"]

  spec.metadata = {
    "rubygems_mfa_required" => "true",
    "source_code_uri" => spec.homepage,
    "changelog_uri" => "#{spec.homepage}/blob/main/CHANGELOG.md"
  }
end
