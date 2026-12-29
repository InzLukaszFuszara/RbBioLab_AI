# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "digest"
require "json"
require "time"
require_relative "../errors"
require_relative "../lab"

module RbBioLab
  module Lab
    # The audit trail, sealed so that a change to it can be seen.
    #
    #   sealed = RbBioLab::Lab::Audit.seal(project.audit)
    #   RbBioLab::Lab::Audit.verify(sealed)   # => { ok: true, entries: 12 }
    #   sealed[4][:previous]                   # the digest of entry 3
    #
    # Project#audit is append-only in memory, which is enough while the file is
    # trusted. Sealing chains each entry to the digest of the one before it, so
    # an entry edited or removed later breaks the chain at that point and
    # #verify names the index. It proves nothing about who wrote the file —
    # that needs a signature, which RbBioLab AI does not pretend to provide.
    module Audit
      # The digest named as the predecessor of the first entry.
      GENESIS = ("0" * 64).freeze

      module_function

      # :call-seq:
      #   Audit.seal(entries) -> array
      #
      # The entries with +previous+ and +digest+ added, oldest first. The
      # original entries are not modified.
      def seal(entries)
        previous = GENESIS
        entries.map do |entry|
          content = normalise(entry).merge(previous: previous)
          digest = digest_of(content)
          previous = digest
          content.merge(digest: digest)
        end
      end

      # :call-seq:
      #   Audit.append(sealed, event:, **details) -> array
      #
      # A sealed trail with one more entry chained onto its end.
      def append(sealed, event:, **details)
        entry = { at: Time.now.utc.iso8601, event: event.to_sym, **details }
        previous = sealed.empty? ? GENESIS : sealed.last[:digest]
        content = normalise(entry).merge(previous: previous)
        sealed + [content.merge(digest: digest_of(content))]
      end

      # :call-seq:
      #   Audit.verify(sealed) -> hash
      #
      # Walks the chain. Returns <tt>{ ok: true, entries: n }</tt>, or
      # <tt>{ ok: false, broken_at: i, reason: ... }</tt> for the first entry
      # whose digest or predecessor does not match.
      def verify(sealed)
        previous = GENESIS
        sealed.each_with_index do |entry, index|
          reason = fault(entry, previous)
          return { ok: false, broken_at: index, reason: reason, entries: sealed.length } if reason

          previous = entry[:digest]
        end
        { ok: true, entries: sealed.length }
      end

      # :call-seq:
      #   Audit.write(sealed, path) -> path
      #
      # Writes a sealed trail as JSON and returns the path.
      def write(sealed, path)
        File.write(path, "#{JSON.pretty_generate(entries: sealed)}\n")
        path
      end

      # :call-seq:
      #   Audit.read(path) -> array
      #
      # Reads a sealed trail written by .write.
      def read(path)
        JSON.parse(File.read(path), symbolize_names: true).fetch(:entries)
      end

      # :call-seq:
      #   Audit.correction(sealed, supersedes:, reason:) -> array
      #
      # Appends a correction. A record is never edited: the correction names
      # the digest of the entry it supersedes, and both stay in the trail.
      def correction(sealed, supersedes:, reason:)
        unless sealed.any? { |entry| entry[:digest] == supersedes }
          raise Error, "no entry with digest #{supersedes.inspect} to supersede"
        end

        append(sealed, event: :correction, supersedes: supersedes, reason: reason)
      end

      # Why this entry does not follow +previous+, or nil when it does.
      def fault(entry, previous)
        return "entry has no digest" if entry[:digest].nil?
        return "predecessor is #{entry[:previous].inspect}, expected #{previous}" if
          entry[:previous] != previous

        content = entry.except(:digest)
        return "content does not match its digest" if digest_of(content) != entry[:digest]

        nil
      end

      # An entry with symbol keys and a timestamp, as the chain stores it.
      def normalise(entry)
        hash = entry.to_h.transform_keys(&:to_sym)
        hash[:at] ||= Time.now.utc.iso8601
        hash.except(:digest, :previous)
      end

      # The SHA-256 of an entry's canonical JSON form.
      def digest_of(content)
        Digest::SHA256.hexdigest(JSON.generate(content.sort.to_h))
      end
    end
  end
end
