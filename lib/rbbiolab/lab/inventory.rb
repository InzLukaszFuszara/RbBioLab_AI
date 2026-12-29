# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "date"
require "securerandom"
require "time"
require_relative "../errors"
require_relative "../lab"

module RbBioLab
  module Lab
    # What is in the freezer: plasmids, cell lines, oligos, strains and reagents.
    #
    #   inventory = RbBioLab::Lab::Inventory.new
    #   inventory.add(kind: :plasmid, name: "pX458-HBB-g3", amount: 40, unit: "ug",
    #                 location: "-20 box 3 A1", lot: "mp-2026-11")
    #   inventory.consume(name: "pX458-HBB-g3", amount: 5, used_for: "exp-12")
    #   inventory.stock("pX458-HBB-g3") # => 35.0
    #
    # Every movement is an entry, never an overwrite, so the amount on hand is
    # the sum of what came in and what went out. Taking out more than is there
    # raises instead of going negative: a freezer cannot owe you plasmid, and a
    # negative stock in a notebook always means a tube was used unrecorded.
    class Inventory
      # The kinds of item the inventory tracks, with the fields each needs.
      KINDS = {
        plasmid: %i[name amount unit location],
        cell_line: %i[name location passage],
        oligo: %i[name sequence_length amount unit location],
        strain: %i[name location],
        reagent: %i[name amount unit location lot expires_on]
      }.freeze

      # An item takes its amount in these units; anything else is kept verbatim.
      UNITS = %w[ug ng ul ml mg nmol pmol vial plate tube].freeze

      # Stock at or below this fraction of the amount first recorded is low.
      LOW_FRACTION = 0.2

      # [Array<Hash>] the items, each with its own movement log.
      attr_reader :items

      # :call-seq:
      #   Inventory.new -> inventory
      #
      # An empty inventory.
      def initialize
        @items = []
      end

      # :call-seq:
      #   add(kind:, name:, **fields) -> hash
      #
      # Records an item and its opening amount. Raises Error for an unknown
      # kind, a duplicate name, or a missing field the kind requires.
      def add(kind:, name:, **fields)
        kind = kind.to_sym
        required = KINDS[kind] or raise Error, "unknown inventory kind #{kind.inspect}"
        raise Error, "#{name.inspect} is already in the inventory" if find(name)

        missing = required - (fields.keys + [:name])
        raise Error, "#{kind} #{name.inspect} needs #{missing.join(", ")}" unless missing.empty?

        item = { id: SecureRandom.uuid, kind: kind, name: name.to_s, opening: fields[:amount].to_f,
                 movements: [], added_at: Time.now.utc.iso8601 }.merge(fields)
        @items << item
        movement(item, :received, fields[:amount].to_f, note: "opening amount")
        item
      end

      # :call-seq:
      #   consume(name:, amount:, used_for: nil) -> hash
      #
      # Takes +amount+ out of an item. Raises Error when the item is unknown or
      # when the freezer does not hold that much.
      def consume(name:, amount:, used_for: nil)
        item = fetch(name)
        available = stock(name)
        if amount.to_f > available
          raise Error, "#{name} has #{format("%g", available)} #{item[:unit]} left, " \
                       "not #{format("%g", amount.to_f)}"
        end

        movement(item, :consumed, -amount.to_f, note: used_for)
      end

      # :call-seq:
      #   restock(name:, amount:, lot: nil) -> hash
      #
      # Adds more of an item. A new lot is recorded on the movement, because a
      # result that changes with the lot has to be traceable to it.
      def restock(name:, amount:, lot: nil)
        item = fetch(name)
        movement(item, :received, amount.to_f, note: lot && "lot #{lot}")
      end

      # :call-seq:
      #   stock(name) -> float
      #
      # What is on hand: the sum of the item's movements.
      def stock(name) = fetch(name)[:movements].sum { |entry| entry[:amount] }

      # :call-seq:
      #   low_stock -> array
      #
      # Items down to LOW_FRACTION of their opening amount or less, each with
      # what is left. Items with no amount (a strain, a cell line) are skipped.
      def low_stock
        @items.select { |item| item[:opening].positive? }.filter_map do |item|
          left = stock(item[:name])
          next if left > item[:opening] * LOW_FRACTION

          { name: item[:name], kind: item[:kind], left: left, unit: item[:unit],
            opening: item[:opening] }
        end
      end

      # :call-seq:
      #   expired(today: Date.today) -> array
      #
      # Reagents whose expiry date has passed, with how long ago. A reagent
      # without a date is not reported as fine: it is reported as undated.
      def expired(today: Time.now.utc.to_date)
        @items.select { |item| item[:kind] == :reagent }.filter_map do |item|
          date = item[:expires_on]
          next { name: item[:name], status: :undated } if date.nil?

          date = Date.parse(date.to_s)
          next if date >= today

          { name: item[:name], status: :expired, expired_on: date.to_s,
            days: (today - date).to_i }
        end
      end

      # :call-seq:
      #   find(name) -> hash or nil
      #
      # The item with this name, or nil.
      def find(name) = @items.find { |item| item[:name] == name.to_s }

      # :call-seq:
      #   fetch(name) -> hash
      #
      # The item with this name, or raises Error.
      def fetch(name) = find(name) || raise(Error, "unknown inventory item #{name.inspect}")

      # :call-seq:
      #   history(name) -> array
      #
      # Every movement of an item, oldest first.
      def history(name) = fetch(name)[:movements]

      # Hash form, for a project file or a report.
      def to_h = { items: @items }

      private

      # Appends a movement to an item's log.
      def movement(item, event, amount, note: nil)
        entry = { at: Time.now.utc.iso8601, event: event, amount: amount, note: note }
        item[:movements] << entry
        entry
      end
    end
  end
end
