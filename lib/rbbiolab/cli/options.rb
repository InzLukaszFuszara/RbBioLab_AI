# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "optparse"

module RbBioLab
  class CLI
    # The command line's flags, grouped by the part of the workflow they belong
    # to. They live apart from the commands because every command shares them:
    # a flag is declared once and means the same thing wherever it is given.
    module Options
      private

      # Parses the options shared by every command. The flags are grouped by the
      # part of the workflow they belong to, one declaration per flag.
      def parse(argv)
        options = { nuclease: "SpCas9", max_mismatches: 3, json: false }
        OptionParser.new do |parser|
          parser.banner = "Usage: rbbiolab <command> [options]"
          sequence_options(parser, options)
          design_options(parser, options)
          target_options(parser, options)
          editor_options(parser, options)
          data_options(parser, options)
          cloning_options(parser, options)
          delivery_options(parser, options)
          validation_options(parser, options)
          readout_options(parser, options)
          model_options(parser, options)
          lab_options(parser, options)
          lab_item_options(parser, options)
          translational_options(parser, options)
          parser.on("--json", "emit JSON") { options[:json] = true }
        end.parse(argv)
        options
      end

      # Where the target sequence comes from.
      def sequence_options(parser, options)
        parser.on("--fasta PATH", "FASTA file with the target sequence") { |v| options[:fasta] = v }
        parser.on("--genbank PATH", "GenBank file with the target sequence") { |v| options[:genbank] = v }
        parser.on("--reference PATH", "FASTA to scan for off-targets") { |v| options[:reference] = v }
      end

      # Nuclease, spacer and off-target flags.
      def design_options(parser, options)
        parser.on("--nuclease NAME", "nuclease, default SpCas9") { |v| options[:nuclease] = v }
        parser.on("--spacer BASES", "protospacer for an off-target scan") { |v| options[:spacer] = v }
        parser.on("--max-mismatches N", Integer, "off-target mismatch budget") do |v|
          options[:max_mismatches] = v
        end
        parser.on("--top N", Integer, "report only the N best candidates") { |v| options[:top] = v }
        parser.on("--max-bulge N", Integer, "looped-out bases allowed in an off-target") do |v|
          options[:max_bulge] = v
        end
        parser.on("--genome PATH", "FASTA genome to scan record by record") do |v|
          options[:genome] = v
        end
      end

      # What is being treated, in which cells, and how.
      def target_options(parser, options)
        parser.on("--gene SYMBOL", "target gene symbol") { |v| options[:gene] = v }
        parser.on("--context NAME", "target cell type or context") { |v| options[:context] = v }
        parser.on("--delivery NAME", "delivery format") { |v| options[:delivery] = v }
        parser.on("--intent TEXT", "what the design is for") { |v| options[:intent] = v }
        parser.on("--consequence NAME", "variant consequence, e.g. missense") do |v|
          options[:consequence] = v
        end
        parser.on("--inheritance NAME", "inheritance pattern, e.g. recessive") do |v|
          options[:inheritance] = v
        end
        parser.on("--zygosity NAME", "heterozygous, homozygous or compound_heterozygous") do |v|
          options[:zygosity] = v
        end
        parser.on("--cell-type NAME", "target cell type for the strategy") { |v| options[:cell_type] = v }
        parser.on("--evidence LIST", Array, "functional evidence, comma separated") do |v|
          options[:evidence] = v
        end
        parser.on("--last-exon", "the variant escapes nonsense-mediated decay") do
          options[:last_exon] = true
        end
        parser.on("--not-cell-autonomous", "the gene product acts outside the edited cell") do
          options[:cell_autonomous] = false
        end
      end

      # Editors: what to write, where, and with which system.
      def editor_options(parser, options)
        parser.on("--position N", Integer, "0-based position of the edit") { |v| options[:position] = v }
        parser.on("--from BASE", "base now at that position") { |v| options[:from] = v }
        parser.on("--to BASES", "base or bases to write") { |v| options[:to] = v }
        parser.on("--delete N", Integer, "delete N bases at --position") { |v| options[:delete] = v }
        parser.on("--editor NAME", "base editor to use, default every one that fits") do |v|
          options[:editor] = v
        end
        parser.on("--cut-site N", Integer, "cut site for a repair-outcome prediction") do |v|
          options[:cut_site] = v
        end
        parser.on("--tss N", Integer, "transcription start site, 0-based") { |v| options[:tss] = v }
        parser.on("--effector NAME", "dCas9 effector, e.g. KRAB or VPR") { |v| options[:effector] = v }
        parser.on("--orientation NAME", "strand the gene is transcribed from") do |v|
          options[:orientation] = v
        end
        parser.on("--cargo N", Integer, "cargo length in base pairs") { |v| options[:cargo] = v }
        parser.on("--system NAME", "integrase system, default Bxb1") { |v| options[:system] = v }
        parser.on("--model NAME", "on-target scoring model") { |v| options[:model] = v }
      end

      # Donors, plasmids and cloning.
      def cloning_options(parser, options)
        donor_options(parser, options)
        part_options(parser, options)
      end

      # Donor design, digests and assembly.
      def donor_options(parser, options)
        parser.on("--format NAME", "donor or export format") { |v| options[:format] = v }
        parser.on("--cds FROM-TO", "coding sequence range, 0-based half-open") { |v| options[:cds] = v }
        parser.on("--splice-sites LIST", Array, "exon boundary positions") do |v|
          options[:splice_sites] = v.map { |value| Integer(value) }
        end
        parser.on("--insert PATH", "FASTA with the insert") { |v| options[:insert] = v }
        parser.on("--insert-sequence BASES", "bases to insert") { |v| options[:insert_sequence] = v }
        parser.on("--enzymes LIST", Array, "restriction enzymes") { |v| options[:enzymes] = v }
        parser.on("--route NAME", "restriction, golden_gate or gibson") { |v| options[:route] = v }
        parser.on("--purpose NAME", "pcr, qpcr, sanger or ngs") { |v| options[:purpose] = v }
        parser.on("--keep LIST", Array, "codon indices to leave alone") { |v| options[:keep] = v }
        parser.on("--min-codons N", Integer, "shortest reading frame to report") do |v|
          options[:min_codons] = v
        end
        parser.on("--name TEXT", "name for the construct") { |v| options[:name] = v }
        parser.on("--linear", "the construct is linear, not circular") { options[:linear] = true }
        parser.on("--output PATH", "file to write") { |v| options[:output] = v }
      end

      # The parts catalogue and the cassette builder.
      def part_options(parser, options)
        parser.on("--marker NAME", "selection marker, e.g. PuroR") { |v| options[:marker] = v }
        parser.on("--part NAME", "catalogued part to express") { |v| options[:part] = v }
        parser.on("--promoter NAME", "promoter part, default EFS") { |v| options[:promoter] = v }
        parser.on("--terminator NAME", "polyA part, default SV40_polyA") do |v|
          options[:terminator] = v
        end
        parser.on("--linker NAME", "linker part between a gene and a marker") do |v|
          options[:linker] = v
        end
        parser.on("--excisable", "flank the cassette with loxP") { options[:excisable] = true }
      end

      # Payloads, vectors and ex-vivo reactions.
      def delivery_options(parser, options)
        parser.on("--payload NAME", "rnp, mrna or plasmid") { |v| options[:payload] = v }
        parser.on("--tissue NAME", "tissue the vector must reach") { |v| options[:tissue] = v }
        parser.on("--serotype NAME", "AAV serotype, e.g. AAV9") { |v| options[:serotype] = v }
        parser.on("--vector NAME", "integrating vector to assess") { |v| options[:vector] = v }
        parser.on("--copies N", Integer, "vector copies per cell") { |v| options[:copies] = v }
        parser.on("--cells N", Integer, "cells in one reaction") { |v| options[:cells] = v }
        parser.on("--species NAME", "animal species for a vector dose") { |v| options[:species] = v }
        parser.on("--tissues LIST", Array, "TISSUE=VALUE pairs you measured") do |v|
          options[:tissues] = v.to_h { |pair| pair.split("=", 2) }
        end
        parser.on("--weight KG", Float, "one animal's weight") { |v| options[:weight] = v }
        parser.on("--level NAME", "low, mid or high in the published range") { |v| options[:level] = v }
        parser.on("--jurisdiction CODE", "pl or eu, for the regulatory path") do |v|
          options[:jurisdiction] = v
        end
      end

      # Measured data read back from the bench.
      def validation_options(parser, options)
        parser.on("--fastq PATH", "reads of an edited amplicon") { |v| options[:fastq] = v }
        parser.on("--amplicon SEQ", "the amplicon's bases") { |v| options[:amplicon] = v }
        parser.on("--window N", Integer, "quantification half-window") { |v| options[:window] = v }
        parser.on("--control PATH", "control Sanger trace") { |v| options[:control] = v }
        parser.on("--sample PATH", "edited Sanger trace") { |v| options[:sample] = v }
        parser.on("--bands A,B,C", Array, "band intensities, parent first") do |v|
          options[:bands] = v.map(&:to_f)
        end
        parser.on("--enzyme NAME", "t7e1 or surveyor") { |v| options[:enzyme] = v }
        parser.on("--assay NAME", "off-target assay the table came from") { |v| options[:assay] = v }
        parser.on("--table PATH", "assay table to import") { |v| options[:table] = v }
      end

      # The groups and readouts of a functional measurement.
      def readout_options(parser, options)
        parser.on("--expression LIST", "GENE=FOLD pairs") do |v|
          options[:expression] = v.split(",").to_h { |pair| pair.split("=") }
                                  .transform_values(&:to_f)
        end
        parser.on("--viability F", Float, "surviving fraction") { |v| options[:viability] = v }
        parser.on("--edited LIST", Array, "edited group values") do |v|
          options[:edited] = v.map(&:to_f)
        end
        parser.on("--control-values LIST", Array, "control group values") do |v|
          options[:control_values] = v.map(&:to_f)
        end
        parser.on("--readout NAME", "expression, protein, phenotype or single_cell") do |v|
          options[:readout] = v
        end
      end

      # Structures, energetics and kinetics.
      def model_options(parser, options)
        parser.on("--file PATH", "a PDB or mmCIF file") { |v| options[:file] = v }
        parser.on("--pdb ID", "fetch this PDB entry") { |v| options[:pdb] = v }
        parser.on("--uniprot ID", "fetch this AlphaFold model") { |v| options[:uniprot] = v }
        parser.on("--engine NAME", "gromacs or openmm") { |v| options[:engine] = v }
        parser.on("--length NS", Integer, "simulation length in ns") { |v| options[:length] = v }
        parser.on("--mode NAME", "chains, element or confidence") { |v| options[:mode] = v }
      end

      # The notebook: protocols, inventory, samples, pipelines and reports.
      def lab_options(parser, options)
        parser.on("--project PATH", "a project file") { |v| options[:project] = v }
        parser.on("--experiment ID", "an experiment in the project") { |v| options[:experiment] = v }
        parser.on("--protocol PATH", "a protocol file, as JSON") { |v| options[:protocol] = v }
        parser.on("--revise PATH", "a protocol file the new version replaces") do |v|
          options[:revise] = v
        end
        parser.on("--inventory PATH", "an inventory file, as JSON") { |v| options[:inventory] = v }
        parser.on("--consent PATH", "a consent record, as JSON") { |v| options[:consent] = v }
        parser.on("--study NAME", "laboratory, human_material or clinical_trial") do |v|
          options[:study] = v
        end
        parser.on("--documents LIST", Array, "documents already written") do |v|
          options[:documents] = v
        end
        parser.on("--host NAME", "the host the work is done in") { |v| options[:host] = v }
        parser.on("--release", "the organism leaves the laboratory") { options[:release] = true }
        parser.on("--audit PATH", "a sealed audit trail") { |v| options[:audit] = v }
        parser.on("--seal", "seal the trail instead of verifying one") { options[:seal] = true }
      end

      # The translational path: milestones, gates, models, studies and money.
      def translational_options(parser, options)
        parser.on("--milestone NAME", "a milestone of the translational path") do |v|
          options[:milestone] = v
        end
        parser.on("--evidence PATH", "evidence for a gate, as JSON") { |v| options[:evidence] = v }
        parser.on("--models LIST", Array, "animal models in the programme") do |v|
          options[:models] = v
        end
        parser.on("--question NAME", "engraftment, phenotype, immunity or anatomy") do |v|
          options[:question] = v
        end
        parser.on("--cells NAME", "the cells that are edited") { |v| options[:cells] = v }
        parser.on("--expanded", "the cells are expanded in culture") { options[:expanded] = true }
        parser.on("--local", "the product is given locally, not systemically") do
          options[:local] = true
        end
        parser.on("--quotes PATH", "quoted costs per milestone, as JSON") do |v|
          options[:quotes] = v
        end
        parser.on("--held LIST", Array, "dossier documents already written") do |v|
          options[:held] = v
        end
        parser.on("--serial", "run the milestones one after another") { options[:serial] = true }
      end

      # The inventory item, the passages and the containers a run was in.
      def lab_item_options(parser, options)
        parser.on("--item NAME", "an inventory item") { |v| options[:item] = v }
        parser.on("--kind NAME", "the item's kind, or a pipeline's name") { |v| options[:kind] = v }
        parser.on("--amount N", Float, "an amount to add or consume") { |v| options[:amount] = v }
        parser.on("--unit NAME", "the amount's unit") { |v| options[:unit] = v }
        parser.on("--location TEXT", "where the item is kept") { |v| options[:location] = v }
        parser.on("--lot TEXT", "the item's lot") { |v| options[:lot] = v }
        parser.on("--expires DATE", "a reagent's expiry date") { |v| options[:expires_on] = v }
        parser.on("--consume", "take the amount out instead of adding") { options[:consume] = true }
        parser.on("--passages LIST", "split ratios, after the starting passage") do |v|
          options[:passages] = v.split(",").map(&:to_f)
        end
        parser.on("--passage N", Integer, "the passage a vial was thawed at") do |v|
          options[:passage] = v
        end
        parser.on("--containers LIST", "TOOL=IMAGE@sha256:... pairs") do |v|
          options[:containers] = v.split(",").to_h { |pair| pair.split("=", 2) }
        end
      end

      # Patient data, assemblies and the cache.
      def data_options(parser, options)
        parser.on("--variants PATH", "patient VCF to overlay on the candidates") do |v|
          options[:variants] = v
        end
        parser.on("--chromosome NAME", "chromosome the target sits on") { |v| options[:chromosome] = v }
        parser.on("--sample NAME", "sample in a multi-sample VCF") { |v| options[:sample] = v }
        parser.on("--assembly NAME", "reference assembly, default GRCh38") { |v| options[:assembly] = v }
        parser.on("--offline", "never go to the network") { options[:offline] = true }
      end
    end
  end
end
