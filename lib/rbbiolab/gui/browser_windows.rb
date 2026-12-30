# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "form"
require_relative "result"

module RbBioLab
  module Gui
    # The windows of the genome browser, added in v3.0.0: the multi-track view,
    # the methylation map, the contacts, the structure with variants on it, the
    # linear protein and the spectrum.
    #
    # What these windows hold to:
    #
    # * **The table is the answer.** Each window shows what the frame draws, row
    #   by row, so what is on screen can be read, quoted and put in a report
    #   without anyone having to interpret a picture.
    # * **One biosample per frame.** Tracks from two biosamples are refused
    #   rather than averaged, because the average is a picture of neither.
    # * **An uncovered position is not a zero.** A CpG no read covered and a
    #   residue no peptide covered are drawn as background and named as
    #   unmeasured.
    # * **A position is not an effect.** A variant on a structure, a guide over
    #   a track and an annotated ion are all positions; whether anything
    #   happened there is a measurement the window does not hold.
    # * **No frame claims a GPU drew it.** The CPU rasteriser draws every frame
    #   and the window says so beside the file it wrote.
    module BrowserWindows
      # What each command asks for, and whether it can run without it.
      ASKS = {
        browse: { keys: %i[cell_type locus layers output], required: %i[cell_type locus] },
        heatmap: { keys: %i[reads positions phased output], required: %i[reads] },
        contacts: { keys: %i[matrix bins bin_size boundaries arcs reach_genes position output],
                    required: %i[matrix] },
        residues: { keys: %i[structure_file variant_residues output],
                    required: %i[structure_file] },
        linear: { keys: %i[residue_count ruler_domains ptms epitopes coverage edit_region
                           output],
                  required: %i[residue_count] },
        ions: { keys: %i[peaks peptide charge mass_tolerance output], required: %i[peptide] }
      }.freeze

      # Where leaving a field empty would otherwise answer for the user.
      DEFAULTS = { contacts: { bin_size: 10_000 },
                   ions: { charge: 1, mass_tolerance: Browser::Spectrum::TOLERANCE } }.freeze

      module_function

      # Whether this module runs a command.
      def runs?(id) = ASKS.key?(id.to_sym)

      # What the window says is running while a command runs.
      def label(id)
        { browse: "The tracks over this locus", heatmap: "Methylation read by read",
          contacts: "Contacts, boundaries and what is in reach",
          residues: "The variants on the structure",
          linear: "The protein on one ruler", ions: "The spectrum, annotated" }
          .fetch(id.to_sym, id.to_s.capitalize)
      end

      # None of these views is long: the frames are small and the CPU
      # rasteriser draws them in the window.
      def long?(_id, _document) = false

      # The form a command's window shows, prefilled from what is open.
      def form(id, document)
        asks = ASKS.fetch(id.to_sym)
        form = Form.new(id.to_sym, asks[:keys], required: asks[:required])
        asks[:keys].each do |key|
          value = document[key] || DEFAULTS.dig(id.to_sym, key)
          form.set(key, value) unless value.nil?
        end
        form
      end

      # Carries out a command with what the form holds.
      def run(id, document, values, _token = nil)
        send("run_#{id}", document, values)
      rescue SafetyRefusal => e
        Result.refusal("Refused: #{label(id)}", e.reasons)
      end

      # +browse+: the tracks over one locus in one biosample.
      def run_browse(_document, values)
        view = Browser::Tracks.view(
          cell_type: values[:cell_type].to_s,
          locus: Browser::Input.locus(values[:locus] || "0-1000"),
          layers: Browser::Input.layers(values[:layers] || {})
        )
        shown(view, values)
      end

      # +heatmap+: one row per read, uncovered positions left as background.
      def run_heatmap(_document, values)
        reads = Array(values[:reads])
        positions = Array(values[:positions])
        positions = (1..reads.map { |read| read.to_s.length }.max.to_i).to_a if positions.empty?
        view = Browser::MethylationMap.view(reads: reads, positions: positions,
                                            phased: values[:phased] ? true : false)
        shown(view, values)
      end

      # +contacts+: the matrix, its boundaries, its loops and the reach panel.
      def run_contacts(_document, values)
        view = Browser::Contacts.view(
          matrix: Browser::Input.matrix(values[:matrix] || []), bins: Array(values[:bins]),
          bin_size: values[:bin_size] || 10_000, boundaries: Array(values[:boundaries]),
          loops: Browser::Input.spans(values[:arcs] || []),
          genes: named_spans(values[:reach_genes]),
          target: values[:position]
        )
        shown(view, values)
      end

      # +residues+: the patient's variants drawn on the structure.
      def run_residues(_document, values)
        structure = Model::Structure.read(values[:structure_file].to_s)
        view = Browser::StructureView.view(
          structure: structure,
          variants: Browser::Input.variants(values[:variant_residues] || [])
        )
        shown(view, values)
      end

      # +linear+: the protein's four tracks on one ruler.
      def run_linear(_document, values)
        view = Browser::ProteinView.view(
          length: values[:residue_count], domains: named_spans(values[:ruler_domains]),
          ptms: Array(values[:ptms]).map { |site| { site: site } },
          epitopes: Browser::Input.spans(values[:epitopes] || [])
                                  .map { |start, stop| { start: start, stop: stop } },
          coverage: Browser::Input.spans(values[:coverage] || []),
          edit_region: region(values[:edit_region])
        )
        shown(view, values)
      end

      # +ions+: the spectrum with its b and y ions annotated.
      def run_ions(_document, values)
        view = Browser::Spectrum.view(
          peaks: Browser::Input.peaks(values[:peaks] || []), peptide: values[:peptide].to_s,
          charge: values[:charge] || 1,
          tolerance: values[:mass_tolerance] || Browser::Spectrum::TOLERANCE
        )
        shown(view, values)
      end

      # The view as a window result, with the frame written where the user gave
      # a path. The note about the file says which rasteriser drew it.
      def shown(view, values)
        notes = view.notes.dup
        notes << written(view, values[:output]) unless values[:output].to_s.strip.empty?
        Result.table(view.title, view.columns, view.rows, notes: notes)
      end

      # Writes the frame and says where it went, in the sentence the window
      # shows, because a file nobody can find was not delivered.
      def written(view, path)
        bytes = view.write(path.to_s)
        "Frame written to #{path} (#{bytes} bytes), drawn by this application's own CPU " \
          "rasteriser rather than by a GPU."
      end

      # name=start-stop pairs, as the genes and domains fields take them.
      def named_spans(pairs)
        (pairs || {}).map do |name, span|
          start, stop = Browser::Input.spans([span.to_s]).first
          { name: name, start: start, stop: stop }
        end
      end

      # A residue range typed as start-stop, or nothing.
      def region(text)
        return nil if text.to_s.strip.empty?

        start, stop = Browser::Input.spans([text]).first
        (start..stop)
      end
    end
  end
end
