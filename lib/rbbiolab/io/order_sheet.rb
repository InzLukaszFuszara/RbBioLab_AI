# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../sequence"
require_relative "../io"

module RbBioLab
  module IO
    # Turns a design into the sheet a synthesis vendor is sent: one row per
    # molecule, with the scale and purification the molecule needs.
    #
    #   RbBioLab::IO::OrderSheet.write("order.csv", items)
    #
    # Nothing here reaches a vendor by itself. The sheet is written to the
    # local project store and the person sends it; genetic data stays on the
    # machine it was designed on.
    module OrderSheet
      # The columns of the sheet, in the order vendors expect them.
      COLUMNS = %w[name kind sequence length scale purification notes].freeze

      # One molecule to order.
      Item = Struct.new(:name, :kind, :sequence, :scale, :purification, :notes,
                        keyword_init: true) do
        # Length of the molecule in bases.
        def length = sequence.to_s.length
      end

      # What each kind of molecule is ordered as: the synthesis scale and the
      # purification, by length where length decides it.
      PRESETS = {
        primer: { scale: "25 nmol", purification: "desalted" },
        oligo: { scale: "100 nmol", purification: "desalted" },
        long_oligo: { scale: "4 nmol", purification: "PAGE" },
        gblock: { scale: "500 ng", purification: "standard" },
        gene: { scale: "clonal", purification: "sequence-verified" },
        pegrna: { scale: "2 nmol", purification: "HPLC" }
      }.freeze

      # Past this length an oligo is ordered at the smaller scale and purified,
      # because coupling yield makes a long oligo mostly truncations.
      LONG_OLIGO = 60

      # Past this length a fragment is ordered as a cloned gene rather than a
      # synthetic fragment.
      GBLOCK_LIMIT = 3_000

      module_function

      # :call-seq:
      #   OrderSheet.item(name:, sequence:, kind: nil, notes: nil) -> Item
      #
      # One row, with the scale and purification filled in from the molecule's
      # kind and length. Left without a +kind+, the length decides it.
      def item(name:, sequence:, kind: nil, notes: nil)
        text = sequence.to_s.upcase
        chosen = kind || kind_for(text)
        preset = PRESETS.fetch(chosen) { PRESETS.fetch(:oligo) }
        Item.new(name: name, kind: chosen, sequence: text, scale: preset[:scale],
                 purification: preset[:purification], notes: notes)
      end

      # The kind a molecule of this length is ordered as.
      def kind_for(text)
        return :gene if text.length > GBLOCK_LIMIT
        return :gblock if text.length > 200
        return :long_oligo if text.length > LONG_OLIGO

        :primer
      end

      # :call-seq:
      #   OrderSheet.for_donor(plan, name: nil) -> Item
      #
      # The row for a Design::Donor plan, carrying the donor's own order line
      # as its note.
      def for_donor(plan, name: nil)
        item(name: name || plan.sequence.id || "donor", sequence: plan.sequence.to_s,
             kind: donor_kind(plan), notes: plan.order)
      end

      # How a donor of this format is ordered.
      def donor_kind(plan)
        case plan.format.name
        when :ssodn then plan.length > LONG_OLIGO ? :long_oligo : :oligo
        when :dsdna then :gblock
        else :gene
        end
      end

      # :call-seq:
      #   OrderSheet.for_primers(pair, prefix: "primer") -> array
      #
      # The two rows for a Cloning::Primer pair, tails included.
      def for_primers(pair, prefix: "primer")
        [["F", pair.forward], ["R", pair.reverse]].map do |suffix, oligo|
          item(name: "#{prefix}-#{suffix}", sequence: oligo.to_s, kind: :primer,
               notes: "Tm #{oligo.tm.round(1)} °C, #{oligo.strand} strand")
        end
      end

      # :call-seq:
      #   OrderSheet.dump(items) -> string
      #
      # The sheet as comma-separated values, with the header row. A value that
      # holds a comma or a quotation mark is quoted, so the file opens cleanly
      # in a spreadsheet.
      def dump(items)
        rows = items.map do |entry|
          [entry.name, entry.kind, entry.sequence, entry.length, entry.scale,
           entry.purification, entry.notes].map { |value| field(value) }.join(",")
        end
        ([COLUMNS.join(",")] + rows + [""]).join("\n")
      end

      # :call-seq:
      #   OrderSheet.write(path, items) -> integer
      #
      # Writes the sheet to +path+ and returns the number of bytes written.
      def write(path, items)
        File.write(path, dump(items))
      end

      # One field, quoted when it needs to be.
      def field(value)
        text = value.to_s
        return text unless text.match?(/[",\n]/)

        "\"#{text.gsub('"', '""')}\""
      end
    end
  end
end
