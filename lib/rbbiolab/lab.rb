# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

module RbBioLab
  # The notebook side of the work: protocols, inventory, samples, pipelines,
  # the audit trail and the report that comes out of them.
  #
  # Everything a design produces is a claim about an experiment, and a claim is
  # only worth the record behind it. The modules here keep that record: which
  # version of a protocol was followed, which tube of which lot went in, how
  # many passages the cells had, which container digest the analysis ran in,
  # and what was concluded.
  #
  # Two rules run through all of it. A record is append-only: a correction is a
  # new entry that names the one it supersedes, never an edit of the old one.
  # And a pipeline description is not a run: RbBioLab AI writes the workflow
  # files and pins the containers, then says plainly that nothing was executed.
  module Lab
  end
end
