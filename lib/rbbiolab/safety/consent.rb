# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "date"
require_relative "../errors"
require_relative "gate"

module RbBioLab
  module Safety
    # The consent behind a sample, and what is missing from it.
    #
    #   record = { purpose: "HBB correction", withdrawal: true, findings: :on_request,
    #              secondary_use: :none, retention_years: 20, signed_on: "2026-11-02" }
    #   review = RbBioLab::Safety::Consent.review(record)
    #   review.complete?   # => false, when an element is missing
    #   review.missing     # which element, and why it matters
    #
    # Consent is not a signature on a form: it is a set of things the person
    # was told and agreed to, each of which can be absent. The module checks
    # for them one by one and says what each is for, because "consent on file"
    # is the sentence under which the elements quietly go missing.
    #
    # Nothing here decides that a study may proceed. A committee does that
    # (Safety::Ethics); this says only what the record does and does not show.
    module Consent
      # The elements a consent record has to carry, and why.
      ELEMENTS = {
        purpose: "what the sample is used for, in the words the donor agreed to",
        withdrawal: "that consent can be withdrawn, and what happens to the data then",
        findings: "what happens with an incidental finding about the donor's health",
        secondary_use: "whether the sample may be used for a later, different study",
        retention_years: "how long the data is kept before it is deleted",
        signed_on: "when it was given, which is what makes it current or stale"
      }.freeze

      # Answers the secondary-use element accepts.
      SECONDARY_USE = {
        none: "this study only; a later study needs new consent",
        related: "studies in the same disease area, subject to committee approval",
        broad: "broad consent; the committee decides what falls within it"
      }.freeze

      # Answers the incidental-findings element accepts.
      FINDINGS = {
        none: "no findings are returned",
        on_request: "findings are returned if the donor asks",
        actionable: "medically actionable findings are returned",
        all: "all findings are returned"
      }.freeze

      # Consent older than this is reported as stale for a new protocol.
      STALE_YEARS = 5

      # The review of one record.
      Review = Struct.new(:missing, :warnings, :notes, :age_years, keyword_init: true) do
        # True when every element is present.
        def complete? = missing.empty?

        # True when the record is complete and raises no warning.
        def clean? = complete? && warnings.empty?
      end

      module_function

      # :call-seq:
      #   Consent.review(record, protocol: nil) -> review
      #
      # What the record carries and what it does not. +protocol+ is the
      # protocol the sample is about to be used under, so that a use outside
      # the consented purpose is reported rather than assumed.
      def review(record, protocol: nil)
        record = record.to_h.transform_keys { |key| key.to_s.to_sym }
        missing = ELEMENTS.reject { |key, _| present?(record[key]) }
                          .map { |key, why| { element: key, why: why } }
        Review.new(missing: missing, warnings: warnings_for(record, protocol),
                   notes: notes_for(record), age_years: age_years(record)).freeze
      end

      # :call-seq:
      #   Consent.covers?(record, purpose) -> true or false
      #
      # Whether the record's consented purpose covers this use. A record with
      # no purpose covers nothing, which is the honest answer rather than the
      # convenient one.
      def covers?(record, purpose)
        record = record.to_h.transform_keys { |key| key.to_s.to_sym }
        consented = record[:purpose].to_s.downcase
        return false if consented.empty?
        return true if record[:secondary_use].to_s == "broad"

        consented.include?(purpose.to_s.downcase)
      end

      # Whether an element has an answer.
      def present?(value)
        return false if value.nil?
        return value unless value.is_a?(String) || value.is_a?(Symbol)

        !value.to_s.strip.empty?
      end

      # Age of the consent in years, or nil when it is undated.
      def age_years(record)
        return nil unless present?(record[:signed_on])

        ((Date.today - Date.parse(record[:signed_on].to_s)) / 365.25).round(1)
      end

      # What the record says that needs saying out loud.
      def warnings_for(record, protocol)
        warnings = []
        age = age_years(record)
        if age && age > STALE_YEARS
          warnings << "the consent is #{age} years old; a new protocol on a sample consented " \
                      "more than #{STALE_YEARS} years ago is usually re-consented"
        end
        warnings << stale_purpose(record, protocol) if protocol && !covers?(record, protocol)
        if record[:retention_years].to_s == "indefinite"
          warnings << "retention is open-ended: a record kept indefinitely is a record " \
                      "nobody decided to keep"
        end
        warnings.compact
      end

      # The warning for a use outside the consented purpose.
      def stale_purpose(record, protocol)
        "the consented purpose is #{record[:purpose].inspect}, which does not cover " \
          "#{protocol.inspect}: this needs new consent or a committee decision"
      end

      # The sentences the record implies, each naming its element.
      def notes_for(record)
        notes = []
        if (use = SECONDARY_USE[record[:secondary_use].to_s.to_sym])
          notes << "Secondary use: #{use}."
        end
        if (findings = FINDINGS[record[:findings].to_s.to_sym])
          notes << "Incidental findings: #{findings}."
        end
        if record[:retention_years].to_s.match?(/\A\d+\z/)
          notes << "Data is deleted after #{record[:retention_years]} years."
        end
        notes
      end
    end
  end
end
