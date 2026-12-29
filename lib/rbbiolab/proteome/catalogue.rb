# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../errors"
require_relative "../data/source"
require_relative "../proteome"

module RbBioLab
  module Proteome
    # Which source provides which kind of proteome data, and on what terms.
    #
    # The point of this table is the order of operations. A user who wants
    # modification sites is told, **before** they fetch anything, that
    # PhosphoSitePlus is research-use-only and not redistributable while dbPTM
    # is free for academic use, so they can decide which to use for the work
    # they are actually doing. A registry that says this afterwards has told
    # them nothing useful.
    #
    #   RbBioLab::Proteome::Catalogue.for(:modifications).map(&:title)
    #   # => ["PhosphoSitePlus", "dbPTM"]
    #   RbBioLab::Proteome::Catalogue.redistributable?(:phosphosite)  # => false
    #
    module Catalogue
      # What each kind of data is, in one line, and which registered sources
      # provide it. The keys are the questions a user actually asks.
      KINDS = {
        entries: { label: "protein entries, domains, isoforms and sequence variants",
                   sources: %i[uniprot interpro] },
        structures: { label: "experimental and predicted structures",
                      sources: %i[rcsb alphafold] },
        abundance: { label: "how much protein there is, and where in the cell it sits",
                     sources: %i[proteinatlas paxdb] },
        interactions: { label: "interactions, associations and characterised complexes",
                        sources: %i[string biogrid corum] },
        pathways: { label: "curated pathways and reactions", sources: %i[reactome] },
        modifications: { label: "post-translational modification sites",
                         sources: %i[phosphosite dbptm] },
        epitopes: { label: "B- and T-cell epitopes with their assay outcomes",
                    sources: %i[iedb] },
        spectra: { label: "mass-spectrometry datasets and spectral libraries",
                   sources: %i[pride peptideatlas massive] }
      }.freeze

      # Said whenever a restricted source is listed.
      RESTRICTED_FIRST =
        "A restricted source is listed here, with its terms, before anything is fetched. " \
        "Nothing is downloaded, cached or built into a report from it until you have read " \
        "those terms: the application cannot hold your licence for you, and a dataset whose " \
        "terms forbid redistribution must not leave your machine inside an export either."

      module_function

      # The kinds of data this catalogue answers for.
      def kinds = KINDS.keys

      # :call-seq:
      #   Catalogue.for(kind) -> array of Data::Source
      #
      # The sources that provide one kind of data, in the order they are worth
      # trying. Raises UnknownComponentError for a kind nobody registered.
      def for(kind)
        entry = KINDS.fetch(kind.to_sym) do
          raise UnknownComponentError,
                "unknown kind #{kind.inspect}; known: #{kinds.join(", ")}"
        end
        entry[:sources].map { |name| Data::Source[name] }
      end

      # What a kind of data is, in one line.
      def label(kind) = KINDS.fetch(kind.to_sym) { { label: kind.to_s } }[:label]

      # :call-seq:
      #   Catalogue.redistributable?(name) -> true or false
      #
      # Whether a source's terms allow the data to be passed on. A restricted
      # source is never redistributable through this application, whatever the
      # user's own licence allows them to do with it themselves.
      def redistributable?(name) = !Data::Source[name].restricted?

      # Every source this module uses, with the kinds it answers for.
      def all
        KINDS.each_with_object({}) do |(kind, entry), found|
          entry[:sources].each do |name|
            (found[name] ||= []) << kind
          end
        end
      end

      # The restricted sources among them, which is the list worth reading
      # first.
      def restricted
        all.keys.map { |name| Data::Source[name] }.select(&:restricted?)
      end

      # :call-seq:
      #   Catalogue.before_fetch(kind) -> array of String
      #
      # What to tell the user before they fetch anything of this kind: the
      # sources, their terms, and the sentence about restricted ones where one
      # of them is restricted.
      def before_fetch(kind)
        sources = self.for(kind)
        lines = sources.map do |source|
          "#{source.title}: #{source.licence}#{" — RESTRICTED" if source.restricted?}"
        end
        lines << RESTRICTED_FIRST if sources.any?(&:restricted?)
        lines << "No dataset ships with this application. Each of these is fetched by you, " \
                 "under its own licence, into your own cache."
        lines
      end
    end
  end
end
