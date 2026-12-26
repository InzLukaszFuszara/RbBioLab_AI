# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "rbbiolab/version"
require_relative "rbbiolab/errors"
require_relative "rbbiolab/sequence"
require_relative "rbbiolab/native"
require_relative "rbbiolab/io"
require_relative "rbbiolab/io/fasta"
require_relative "rbbiolab/io/genbank"
require_relative "rbbiolab/design"
require_relative "rbbiolab/design/nuclease"
require_relative "rbbiolab/design/guide"
require_relative "rbbiolab/design/guide_finder"
require_relative "rbbiolab/design/scoring"
require_relative "rbbiolab/design/off_target"
require_relative "rbbiolab/safety/gate"
require_relative "rbbiolab/project"
require_relative "rbbiolab/render/png"
require_relative "rbbiolab/render/vulkan"
require_relative "rbbiolab/visual/reporter"
require_relative "rbbiolab/visual/diff"

# RbBioLab AI — a desktop workbench for in-silico genome-editing design.
#
# The main program is Ruby; the compute kernels are Rust loaded through
# +Fiddle+; the GUI is GTK4 and is required lazily, so the library, the CLI and
# the test suite run headless. See KNOWLEDGE.md for the project rules and
# ROADMAP.md for what each version covers.
#
#   require "rbbiolab"
#
#   sequence = RbBioLab::IO::Fasta.read("examples/HBB_exon1.fa").first
#   guides   = RbBioLab.design_guides(sequence, nuclease: :SpCas9, top: 5)
#   guides.first[:guide].label
#
# Every design passes RbBioLab::Safety::Gate before it may advance; germline
# editing is refused and the refusal cannot be overridden.
module RbBioLab
  # The research-use-only statement, re-exported for convenience.
  RESEARCH_USE_ONLY = Safety::RESEARCH_USE_ONLY

  module_function

  # :call-seq:
  #   RbBioLab.capabilities -> hash
  #
  # What this installation can do: the native kernels, the render backend and
  # whether the GTK4 bindings are installed.
  def capabilities
    {
      version: VERSION,
      ruby: RUBY_DESCRIPTION,
      native: Native.capabilities,
      render: Render::Vulkan.new.device,
      gui: gui_available?
    }
  end

  # True when the GTK4 bindings can be loaded.
  def gui_available?
    require "gtk4"
    true
  rescue LoadError
    false
  end

  # :call-seq:
  #   RbBioLab.design_guides(sequence, nuclease: :SpCas9, top: nil, reference: nil,
  #                          max_mismatches: 3, design: {}) -> array of hash
  #
  # The v0.1 end-to-end design step: find candidates, score them on-target,
  # optionally scan +reference+ for off-targets and derive a specificity, then
  # return the candidates ranked by <tt>on_target * specificity</tt>.
  #
  # Each entry is
  # <tt>{ guide:, on_target:, specificity:, rank_score:, off_targets: }</tt>.
  # When +design+ is given it is passed through the safety gate first, so a
  # refused design produces no guides at all.
  def design_guides(sequence, nuclease: :SpCas9, top: nil, reference: nil,
                    max_mismatches: 3, design: nil)
    Safety::Gate.enforce!(design) if design

    finder = Design::GuideFinder.new
    ranked = finder.candidates(sequence, nuclease: nuclease).map do |guide|
      hits = reference ? Design::OffTarget.scan(guide, reference, max_mismatches: max_mismatches) : []
      on_target = Design::Scoring.on_target(guide)
      specificity = reference ? Design::OffTarget.specificity(guide, hits) : 1.0
      {
        guide: guide, on_target: on_target, specificity: specificity,
        rank_score: on_target * specificity,
        off_targets: hits.reject(&:on_target?)
      }
    end

    ranked.sort_by! { |entry| [-entry[:rank_score], entry[:guide].start] }
    top ? ranked.first(top) : ranked
  end
end
