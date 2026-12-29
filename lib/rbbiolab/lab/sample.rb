# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "date"
require "securerandom"
require "time"
require_relative "../errors"
require_relative "../lab"

module RbBioLab
  module Lab
    # Samples and the passages behind them.
    #
    #   lineage = RbBioLab::Lab::Sample::Lineage.new(name: "HEK293T-HBB", cell_type: :hek293t)
    #   p1 = lineage.thaw(passage: 8, vial: "wc-2026-04")
    #   p2 = lineage.split(from: p1[:id], ratio: 4)
    #   lineage.cumulative_doublings(p2[:id]) # => 2.0
    #   lineage.warnings(p2[:id])             # what the record cannot support
    #
    # A passage number on its own says little: a 1:2 split and a 1:10 split
    # both add one passage and differ by more than two population doublings. So
    # the lineage records the split ratio and derives the doublings from it,
    # and a report built on it says how the figure was obtained.
    module Sample
      # Population doublings a split of this ratio adds: log2 of the ratio.
      def self.doublings_for(ratio) = Math.log2(ratio.to_f)

      # How far a line can usually be taken before it has to be replaced.
      # The limits are the suppliers' own, and a line past its limit is not
      # refused — it is reported, because the decision belongs to the bench.
      LIMITS = {
        hek293t: { passages: 30, note: "ATCC advises replacing after about 30 passages." },
        hela: { passages: 40, note: "Drift is documented in long-held HeLa stocks." },
        ipsc: { passages: 50, note: "Karyotype is checked every 10 passages." },
        hspc: { passages: 2, note: "Primary HSPCs are not passaged; they are used fresh." },
        t_cell: { passages: 6, note: "Primary T cells exhaust in culture after about two weeks." },
        fibroblast: { passages: 20, note: "Primary fibroblasts senesce; Hayflick limit applies." }
      }.freeze

      # Authentication a line needs, and how long a result stands.
      AUTHENTICATION = {
        str: { label: "STR profile", valid_days: 365,
               note: "ICLAC asks for an STR profile at least once a year and on publication." },
        mycoplasma: { label: "Mycoplasma test", valid_days: 90,
                      note: "A monthly or quarterly test is the usual cadence." }
      }.freeze

      # One passage in a lineage.
      Passage = Struct.new(:id, :parent_id, :passage, :ratio, :doublings, :vial, :at, :note,
                           keyword_init: true)

      # A cell line's passage history.
      class Lineage
        # [String] the sample name the bench uses.
        attr_reader :name
        # [Symbol] the cell type, which chooses the limit.
        attr_reader :cell_type
        # [Array<Hash>] the passages, oldest first.
        attr_reader :passages
        # [Array<Hash>] authentication results.
        attr_reader :authentications

        # :call-seq:
        #   Lineage.new(name:, cell_type:) -> lineage
        #
        # An empty lineage. The cell type need not be one of LIMITS; an unknown
        # type simply has no limit to report.
        def initialize(name:, cell_type:)
          @name = name
          @cell_type = cell_type.to_sym
          @passages = []
          @authentications = []
        end

        # :call-seq:
        #   thaw(passage:, vial: nil, note: nil) -> hash
        #
        # Starts the lineage from a frozen vial at a known passage number.
        def thaw(passage:, vial: nil, note: nil)
          entry = Passage.new(
            id: SecureRandom.uuid, parent_id: nil, passage: passage.to_i, ratio: nil,
            doublings: 0.0, vial: vial, at: Time.now.utc.iso8601, note: note
          ).to_h
          @passages << entry
          entry
        end

        # :call-seq:
        #   split(from:, ratio:, note: nil) -> hash
        #
        # Splits a passage. +ratio+ is the denominator of a 1:n split and must
        # be greater than 1, because a 1:1 split is not a passage.
        def split(from:, ratio:, note: nil)
          parent = fetch(from)
          raise Error, "a split ratio must be greater than 1" unless ratio.to_f > 1

          entry = Passage.new(
            id: SecureRandom.uuid, parent_id: parent[:id], passage: parent[:passage] + 1,
            ratio: ratio.to_f, doublings: Sample.doublings_for(ratio),
            vial: nil, at: Time.now.utc.iso8601, note: note
          ).to_h
          @passages << entry
          entry
        end

        # :call-seq:
        #   authenticate(test:, result:, date: Date.today) -> hash
        #
        # Records an authentication result. Raises Error for an unknown test.
        def authenticate(test:, result:, date: Time.now.utc.to_date)
          test = test.to_sym
          raise Error, "unknown authentication #{test.inspect}" unless AUTHENTICATION.key?(test)

          entry = { test: test, result: result.to_sym, on: date.to_s,
                    recorded_at: Time.now.utc.iso8601 }
          @authentications << entry
          entry
        end

        # :call-seq:
        #   ancestry(id) -> array
        #
        # The chain from the thaw down to this passage, oldest first.
        def ancestry(id)
          chain = []
          current = fetch(id)
          while current
            chain.unshift(current)
            current = current[:parent_id] && fetch(current[:parent_id])
          end
          chain
        end

        # :call-seq:
        #   cumulative_doublings(id) -> float
        #
        # Population doublings accumulated from the thaw to this passage,
        # rounded to two decimals. Derived from the split ratios, not from the
        # passage count.
        def cumulative_doublings(id)
          ancestry(id).sum { |entry| entry[:doublings].to_f }.round(2)
        end

        # :call-seq:
        #   warnings(id) -> array
        #
        # What the record does not support at this passage: the supplier's
        # limit passed, an authentication missing or out of date, a split with
        # no ratio recorded.
        def warnings(id)
          entry = fetch(id)
          [limit_warning(entry), *authentication_warnings, *ratio_warnings(id)].compact
        end

        # :call-seq:
        #   summary(id) -> hash
        #
        # Passage number, doublings, the limit and the warnings, for a report.
        def summary(id)
          entry = fetch(id)
          { name: @name, cell_type: @cell_type, passage: entry[:passage],
            doublings: cumulative_doublings(id), limit: LIMITS[@cell_type],
            authentications: @authentications, warnings: warnings(id) }
        end

        # The passage with this id, or raises Error.
        def fetch(id)
          @passages.find { |entry| entry[:id] == id } or
            raise Error, "unknown passage #{id.inspect}"
        end

        private

        # The supplier's limit, when this passage is past it.
        def limit_warning(entry)
          limit = LIMITS[@cell_type]
          return nil if limit.nil? || entry[:passage] <= limit[:passages]

          "passage #{entry[:passage]} is past the #{limit[:passages]} this line is " \
            "usually taken to. #{limit[:note]}"
        end

        # Authentications missing or stale, by their own validity window.
        def authentication_warnings
          AUTHENTICATION.filter_map do |test, rules|
            last = @authentications.select { |entry| entry[:test] == test }.max_by { |e| e[:on] }
            next "no #{rules[:label].downcase} is on record. #{rules[:note]}" if last.nil?

            age = (Time.now.utc.to_date - Date.parse(last[:on])).to_i
            next unless age > rules[:valid_days]

            "the #{rules[:label].downcase} is #{age} days old, past #{rules[:valid_days]}."
          end
        end

        # Splits in this lineage whose ratio was not recorded.
        def ratio_warnings(id)
          unrecorded = ancestry(id).count { |entry| entry[:parent_id] && entry[:ratio].nil? }
          return [] if unrecorded.zero?

          ["#{unrecorded} passage(s) have no split ratio, so the doubling count is a floor, " \
           "not a measurement."]
        end
      end
    end
  end
end
