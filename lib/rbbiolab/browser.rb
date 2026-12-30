# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

module RbBioLab
  # The genome browser, v3.0.0: the interface the data needs.
  #
  # Up to v2.12.0 the browser was one view among many. From v3.0.0 it is the
  # instrument the rest of the application is read through, because every
  # module above it answers about a position, a region or a residue, and those
  # answers are only comparable when they are drawn on one ruler.
  #
  # Six views: the multi-track browser over a locus in one biosample, amplicon
  # methylation at single-read resolution, contacts with their boundaries and
  # the genes within reach, a structure with the patient's variants on it, the
  # linear protein with its domains, PTMs, epitopes and peptide coverage, and a
  # spectrum with its ions annotated.
  #
  # Each answers with a Browser::View: a title, a table of what is drawn, the
  # sentences that travel with it, and the frame. The table is the answer and
  # the frame is a way of reading it, so a view cannot say one thing on screen
  # and another in a report. The frames are drawn by the deterministic CPU
  # rasteriser behind Render::Vulkan and say so.
  module Browser
  end
end
