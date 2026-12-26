# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

# Synthetic Sanger traces for the validation scenarios.
#
# A trace is built as a table rather than as an ABIF file, so that the
# scenarios describe what the decomposition does and not what one sequencer
# writes; the ABIF reader has its own specs.
SANGER_SEQUENCE = ("ACGTTGCAACCGGTTACGATCGATCGGATCCAATTGGCCATTACGG" \
                   "ACTTGCAATTGGCCAAGGTTCCAAGGTTACGT" * 2).freeze

# A clean trace of +sequence+.
def trace_of(sequence)
  table_trace(sequence) { |base, _| clean_column(base) }
end

# A trace where +fraction+ of the pool carries an indel of +size+ from base
# +from+ onwards.
def mixed_trace(size:, fraction:, from:)
  table_trace(SANGER_SEQUENCE) do |base, index|
    next clean_column(base) if index < from

    blended_column(base, SANGER_SEQUENCE[index - size] || "A", fraction)
  end
end

# The trace table itself.
def table_trace(sequence)
  rows = sequence.each_char.with_index.map { |base, index| ([0] + yield(base, index)).join(",") }
  RbBioLab::Assay::Sanger.parse_table((["scan,G,A,T,C"] + rows).join("\n"), "trace")
end

# One scan of a clean trace.
def clean_column(base)
  RbBioLab::Assay::Sanger::CHANNELS.map { |channel| channel.to_s == base ? 900 : 20 }
end

# One scan of a mixed trace.
def blended_column(base, other, fraction)
  RbBioLab::Assay::Sanger::CHANNELS.map do |channel|
    value = 10.0
    value += 900 * (1 - fraction) if channel.to_s == base
    value += 900 * fraction if channel.to_s == other
    value.round
  end
end
