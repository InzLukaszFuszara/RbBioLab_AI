# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../sequence"
require_relative "../io"

module RbBioLab
  module IO
    # Writes a construct as SBOL 3, the exchange format synthetic-biology tools
    # read, in its RDF/XML serialisation.
    #
    #   RbBioLab::IO::Sbol.write("construct.xml", plasmid)
    #
    # Only the part of SBOL a designed construct needs is written: one
    # +Component+ with its sequence, and a +SubComponent+ with a +Range+ for
    # each annotated feature. Interactions, models and provenance are not
    # invented here, because an empty field is more honest than a guessed one.
    #
    # Feature kinds are mapped to Sequence Ontology terms where the mapping is
    # unambiguous; anything else is written as +SO:0000110+, "sequence
    # feature", rather than given a term that would mislead a tool reading it.
    module Sbol
      # The SBOL 3 namespace.
      NAMESPACE = "http://sbols.org/v3#"

      # Sequence Ontology terms for the feature kinds RbBioLab AI annotates.
      ROLES = {
        "promoter" => "SO:0000167", "terminator" => "SO:0000141",
        "CDS" => "SO:0000316", "gene" => "SO:0000704",
        "polyA_signal" => "SO:0000551", "regulatory" => "SO:0005836",
        "protein_bind" => "SO:0000410", "primer_bind" => "SO:0005850",
        "misc_RNA" => "SO:0000655", "rep_origin" => "SO:0000296",
        "source" => "SO:0000110"
      }.freeze

      # The term used for a feature whose kind has no unambiguous mapping.
      GENERIC_ROLE = "SO:0000110"

      # Topology terms for a circular and a linear molecule.
      TOPOLOGY = { circular: "SO:0000988", linear: "SO:0000987" }.freeze

      module_function

      # :call-seq:
      #   Sbol.write(path, construct, namespace: "https://rbbiolab.example/") -> integer
      #
      # Writes +construct+, a Cloning::Plasmid, to +path+ as SBOL 3.
      def write(path, construct, namespace: "https://rbbiolab.example/")
        File.write(path, dump(construct, namespace: namespace))
      end

      # :call-seq:
      #   Sbol.dump(construct, namespace: "https://rbbiolab.example/") -> string
      #
      # The construct as an SBOL 3 document.
      def dump(construct, namespace: "https://rbbiolab.example/")
        name = construct.name || "construct"
        base = "#{namespace.chomp("/")}/#{slug(name)}"
        [header, component(base, name, construct), sequence_entry(base, construct),
         *Array(construct.features).each_with_index.map do |feature, index|
           feature_entry(base, feature, index)
         end, "</rdf:RDF>", ""].join("\n")
      end

      # The document header and its namespace declarations.
      def header
        ["<?xml version=\"1.0\" encoding=\"UTF-8\"?>",
         "<rdf:RDF xmlns:rdf=\"http://www.w3.org/1999/02/22-rdf-syntax-ns#\"",
         "         xmlns:sbol=\"#{NAMESPACE}\"",
         "         xmlns:dcterms=\"http://purl.org/dc/terms/\">"].join("\n")
      end

      # The top-level Component: the construct itself.
      def component(base, name, construct)
        topology = TOPOLOGY[construct.circular? ? :circular : :linear]
        features = Array(construct.features).each_index.map do |index|
          "    <sbol:hasFeature rdf:resource=\"#{base}/feature/#{index + 1}\"/>"
        end
        ["  <sbol:Component rdf:about=\"#{base}\">",
         "    <sbol:displayId>#{slug(name)}</sbol:displayId>",
         "    <dcterms:title>#{escape(name)}</dcterms:title>",
         "    <sbol:type rdf:resource=\"https://identifiers.org/SBO:0000251\"/>",
         "    <sbol:role rdf:resource=\"https://identifiers.org/#{topology}\"/>",
         "    <sbol:hasSequence rdf:resource=\"#{base}/sequence\"/>",
         *features,
         "  </sbol:Component>"].join("\n")
      end

      # The Sequence object holding the bases.
      def sequence_entry(base, construct)
        ["  <sbol:Sequence rdf:about=\"#{base}/sequence\">",
         "    <sbol:displayId>sequence</sbol:displayId>",
         "    <sbol:encoding rdf:resource=\"https://identifiers.org/edam:format_1207\"/>",
         "    <sbol:elements>#{construct.to_s.downcase}</sbol:elements>",
         "  </sbol:Sequence>"].join("\n")
      end

      # One feature as a SubComponent with a Range location.
      def feature_entry(base, feature, index)
        uri = "#{base}/feature/#{index + 1}"
        label = feature.respond_to?(:name) && feature.name ? feature.name : feature.kind
        ["  <sbol:SubComponent rdf:about=\"#{uri}\">",
         "    <sbol:displayId>feature#{index + 1}</sbol:displayId>",
         "    <dcterms:title>#{escape(label)}</dcterms:title>",
         "    <sbol:role rdf:resource=\"https://identifiers.org/#{role_for(feature.kind)}\"/>",
         "    <sbol:hasLocation>",
         "      <sbol:Range rdf:about=\"#{uri}/range\">",
         "        <sbol:start>#{feature.start + 1}</sbol:start>",
         "        <sbol:end>#{feature.stop}</sbol:end>",
         "        <sbol:orientation rdf:resource=\"#{NAMESPACE}#{orientation(feature)}\"/>",
         "      </sbol:Range>",
         "    </sbol:hasLocation>",
         "  </sbol:SubComponent>"].join("\n")
      end

      # The Sequence Ontology term for a feature kind.
      def role_for(kind) = ROLES.fetch(kind.to_s, GENERIC_ROLE)

      # SBOL's orientation term for a feature's strand.
      def orientation(feature) = feature.strand == :minus ? "reverseComplement" : "inline"

      # A display identifier: letters, digits and underscores only, as SBOL
      # requires.
      def slug(name) = name.to_s.gsub(/[^A-Za-z0-9]+/, "_").gsub(/\A_|_\z/, "")

      # XML-escapes a value that came from a feature or a construct name.
      def escape(value)
        value.to_s.gsub("&", "&amp;").gsub("<", "&lt;").gsub(">", "&gt;").gsub('"', "&quot;")
      end
    end
  end
end
