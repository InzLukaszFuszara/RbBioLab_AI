# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../errors"
require_relative "../io"

module RbBioLab
  module IO
    # Reader for VCF files: the patient's own variants.
    #
    #   variants = RbBioLab::IO::Vcf.read("patient.vcf")
    #   variants.in_range("11", 5_225_000, 5_230_000)
    #
    # KNOWLEDGE.md §5 treats these as GDPR special-category data: they stay in
    # the local project store, are never sent to a network service, and are kept
    # out of reports unless the user asks for them.
    #
    # Coordinates in the file are 1-based; every variant this reader produces is
    # **0-based**, like the rest of the domain layer.
    module Vcf
      # One variant record.
      Variant = Struct.new(:chrom, :position, :id, :reference, :alternates, :quality,
                           :filter, :info, :genotypes, keyword_init: true) do # rubocop:disable Lint/StructNewOverride
        # 0-based half-open end of the reference allele.
        def stop = position + reference.length

        # True when the record is a single-base substitution.
        def snv? = reference.length == 1 && alternates.all? { |a| a.length == 1 }

        # True when the record changes the length of the sequence.
        def indel? = alternates.any? { |a| a.length != reference.length }

        # True when the record passed every filter.
        def pass? = filter.nil? || filter.empty? || filter == "PASS" || filter == "."

        # The first alternate allele, which is the one a haploid overlay applies.
        def alternate = alternates.first

        # :call-seq:
        #   zygosity(sample = nil) -> :homozygous, :heterozygous, :reference or :unknown
        #
        # Zygosity of a sample's genotype, from the GT field.
        def zygosity(sample = nil)
          call = sample ? genotypes[sample] : genotypes.values.first
          genotype = call && call["GT"]
          return :unknown if genotype.nil?

          alleles = genotype.split(%r{[/|]})
          return :unknown if alleles.include?(".")
          return :reference if alleles.all? { |a| a == "0" }

          alleles.uniq.length == 1 ? :homozygous : :heterozygous
        end

        # Allele frequency from the INFO field, when the file carries one.
        def allele_frequency
          value = info["AF"]
          return nil if value.nil? || value == true

          value.split(",").first.to_f
        end

        # Hash form for reports and the project store.
        def to_h
          { chrom: chrom, position: position, id: id, ref: reference,
            alt: alternates, filter: filter, zygosity: zygosity }
        end
      end

      # Every variant of one file, with its header.
      Variants = Struct.new(:records, :samples, :headers, keyword_init: true) do
        include Enumerable

        # Iterates over the records.
        def each(&) = records.each(&)

        # Number of records.
        def length = records.length

        # :call-seq:
        #   in_range(chrom, from, to) -> array of Variant
        #
        # Records overlapping the half-open range <tt>[from, to)</tt>. The
        # chromosome is matched with and without a +chr+ prefix, because a VCF
        # and a reference rarely agree on the spelling.
        def in_range(chrom, from, to)
          wanted = chrom.to_s.sub(/\Achr/i, "")
          records.select do |variant|
            variant.chrom.sub(/\Achr/i, "") == wanted && variant.position < to && variant.stop > from
          end
        end

        # The reference genome named in the header, when the file names one.
        def reference_assembly
          line = headers.find { |h| h.start_with?("##reference=") }
          line&.delete_prefix("##reference=")
        end
      end

      module_function

      # :call-seq:
      #   Vcf.read(path) -> Variants
      #
      # Reads a VCF file, gzipped or plain.
      def read(path)
        text = if path.to_s.end_with?(".gz")
                 require "zlib"
                 Zlib::GzipReader.open(path, &:read)
               else
                 File.read(path)
               end
        parse(text)
      end

      # :call-seq:
      #   Vcf.parse(text) -> Variants
      #
      # Parses VCF +text+. Raises FormatError when the column header line is
      # missing, because without it the sample columns cannot be named.
      def parse(text)
        lines = text.to_s.each_line.map(&:chomp).reject(&:empty?)
        headers = lines.select { |line| line.start_with?("##") }
        column_line = lines.find { |line| line.start_with?("#CHROM") }
        raise FormatError, "not VCF: no #CHROM header line" if column_line.nil?

        columns = column_line.delete_prefix("#").split("\t")
        samples = columns.length > 9 ? columns[9..] : []
        records = lines.reject { |line| line.start_with?("#") }
                       .map { |line| record_for(line, samples) }

        Variants.new(records: records, samples: samples, headers: headers)
      end

      # One Variant from a data line.
      def record_for(line, samples)
        fields = line.split("\t")
        raise FormatError, "VCF line has #{fields.length} columns, expected at least 8" if fields.length < 8

        Variant.new(
          chrom: fields[0], position: fields[1].to_i - 1,
          id: fields[2] == "." ? nil : fields[2],
          reference: fields[3].upcase, alternates: fields[4].upcase.split(","),
          quality: fields[5] == "." ? nil : fields[5].to_f,
          filter: fields[6], info: parse_info(fields[7]),
          genotypes: parse_genotypes(fields, samples)
        )
      end

      # The INFO column as a Hash; flags map to +true+.
      def parse_info(column)
        column.to_s.split(";").each_with_object({}) do |pair, info|
          key, value = pair.split("=", 2)
          info[key] = value.nil? || value
        end
      end

      # The per-sample genotype fields as <tt>{ sample => { key => value } }</tt>.
      def parse_genotypes(fields, samples)
        return {} if samples.empty? || fields.length < 10

        keys = fields[8].split(":")
        samples.each_with_index.to_h do |sample, index|
          values = fields[9 + index].to_s.split(":")
          [sample, keys.zip(values).to_h]
        end
      end

      private_class_method :record_for, :parse_info, :parse_genotypes
    end
  end
end
