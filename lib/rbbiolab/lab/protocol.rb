# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "digest"
require "json"
require "time"
require_relative "../errors"
require_relative "../lab"

module RbBioLab
  module Lab
    # Versioned protocols.
    #
    #   steps = [{ text: "Thaw the RNP on ice", duration_min: 10 }]
    #   v1 = RbBioLab::Lab::Protocol.build(name: "RNP electroporation", steps: steps)
    #   v2 = RbBioLab::Lab::Protocol.revise(v1, steps: steps + [{ text: "Plate at 1e5/well" }])
    #   v2.version            # => 2
    #   v2.supersedes         # => the digest of v1
    #   Protocol.diff(v1, v2) # => what changed between them
    #
    # A protocol is frozen once built, and a change makes a new version that
    # names the digest of the one it replaces. That is the whole point: an
    # experiment records the digest it followed, so a later edit cannot
    # retroactively change what was done at the bench.
    module Protocol
      # One step of a protocol.
      Step = Struct.new(:number, :text, :duration_min, :temperature_c, :critical, :note,
                        keyword_init: true)

      # A material a protocol consumes, linked to the inventory by item name.
      Material = Struct.new(:item, :amount, :unit, :note, keyword_init: true)

      # A protocol version. +digest+ identifies the content, not the name.
      Version = Struct.new(:name, :version, :steps, :materials, :digest, :supersedes,
                           :created_at, :notes, keyword_init: true) do
        # The total hands-on time the steps declare, in minutes.
        def duration_min = steps.sum { |step| step.duration_min.to_i }

        # Steps marked critical, which a report prints in full.
        def critical_steps = steps.select(&:critical)

        # A one-line identity for a record: name, version and short digest.
        def label = "#{name} v#{version} (#{digest[0, 12]})"
      end

      module_function

      # :call-seq:
      #   Protocol.build(name:, steps:, materials: [], notes: nil) -> version
      #
      # The first version of a protocol. +steps+ are hashes with at least
      # +:text+; they are numbered in the order given. Raises Error when a step
      # has no text, because an unnamed step cannot be followed.
      def build(name:, steps:, materials: [], notes: nil, version: 1, supersedes: nil)
        built = build_steps(steps)
        raise Error, "a protocol needs at least one step" if built.empty?

        parts = {
          name: name, version: version, steps: built.map(&:to_h),
          materials: (built_materials = build_materials(materials)).map(&:to_h)
        }
        Version.new(
          name: name, version: version, steps: built, materials: built_materials,
          digest: digest_of(parts), supersedes: supersedes, notes: notes,
          created_at: Time.now.utc.iso8601
        ).freeze
      end

      # :call-seq:
      #   Protocol.revise(version, steps: nil, materials: nil, notes: nil) -> version
      #
      # The next version of a protocol. Anything not given is carried over.
      # The new version records the digest of the one it supersedes.
      def revise(previous, steps: nil, materials: nil, notes: nil)
        build(
          name: previous.name,
          steps: steps || previous.steps.map(&:to_h),
          materials: materials || previous.materials.map(&:to_h),
          notes: notes || previous.notes,
          version: previous.version + 1,
          supersedes: previous.digest
        )
      end

      # :call-seq:
      #   Protocol.diff(before, after) -> hash
      #
      # What changed between two versions: steps added, removed and reworded,
      # and the materials that came or went. Compared by step number, because a
      # protocol is followed in order.
      def diff(before, after)
        texts_before = before.steps.to_h { |step| [step.number, step.text] }
        texts_after = after.steps.to_h { |step| [step.number, step.text] }
        {
          added: texts_after.keys - texts_before.keys,
          removed: texts_before.keys - texts_after.keys,
          changed: (texts_before.keys & texts_after.keys).reject do |number|
            texts_before[number] == texts_after[number]
          end,
          materials_added: material_names(after) - material_names(before),
          materials_removed: material_names(before) - material_names(after)
        }
      end

      # :call-seq:
      #   Protocol.followed?(version, digest) -> true or false
      #
      # Whether a record that names +digest+ followed this exact version.
      def followed?(version, digest) = version.digest == digest

      # The material item names of a version.
      def material_names(version) = version.materials.map { |material| material.item.to_s }

      # Steps built and numbered from hashes.
      def build_steps(steps)
        steps.each_with_index.map do |step, index|
          attributes = step.respond_to?(:to_h) ? step.to_h : step
          text = attributes[:text] || attributes["text"]
          raise Error, "step #{index + 1} has no text" if text.to_s.strip.empty?

          Step.new(
            number: index + 1, text: text.to_s,
            duration_min: attributes[:duration_min], temperature_c: attributes[:temperature_c],
            critical: attributes[:critical] ? true : false, note: attributes[:note]
          ).freeze
        end
      end

      # Materials built from hashes.
      def build_materials(materials)
        materials.map do |material|
          attributes = material.respond_to?(:to_h) ? material.to_h : material
          Material.new(
            item: attributes[:item].to_s, amount: attributes[:amount],
            unit: attributes[:unit], note: attributes[:note]
          ).freeze
        end
      end

      # The SHA-256 of a canonical JSON form of the protocol's content.
      def digest_of(parts) = Digest::SHA256.hexdigest(JSON.generate(parts))
    end
  end
end
