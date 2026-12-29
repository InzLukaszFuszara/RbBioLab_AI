# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

module RbBioLab
  class CLI
    # The command list printed by +rbbiolab help+.
    #
    # It lives in a file of its own so that the class that runs the commands
    # stays within its length limit: by v2.6.0 there are ninety-three of them,
    # and a one-line description each is most of a screen.
    module Help
      private

      # The command list of +rbbiolab help+.
      def help_commands
        <<~TEXT
          Usage: rbbiolab <command> [options]

          Commands:
            strategy      classify the disease mechanism and rank editing strategies
            guides        design and rank guide candidates for a target sequence
            editors       base-editor designs for one substitution
            pegrna        prime-editing designs for a substitution, insertion or deletion
            modulate      CRISPRa, CRISPRi or epigenome guides against a TSS
            effectors     the repressor and activator domains, and what each was shown to do
            tss           a gene's transcription start sites, and whether one can be chosen
            repress       guides for a repressor, placed against the start site
            activate      guides for an activator, placed against the start site
            writers       the writers and erasers, and how durable each one was shown to be
            mark          a plan for writing or erasing a mark, with what else is in reach
            boundary      what targeting a domain boundary means: every gene in the domain
            binding       where a dead Cas protein binds, which is not where a nuclease cuts
            proteome      which source provides which proteome data, and on what terms
            protein       what a protein is made of, from your own UniProt download
            abundance     how much protein there is in one tissue, and where in the cell
            partners      what a protein associates with, and what complexes it sits in
            domains       the domains and linkers an editor is built from, with their terms
            fusion        a fusion laid out, with what it costs to deliver
            split         splitting an editor across two vectors with an intein
            switches      how to turn the editor off, and what to measure
            solubility    isoelectric point, charge and hydrophobic windows
            coding        the editor's coding sequence, optimised and scanned
          transcript    what an allele translates to, and whether decay reaches it
          truncation    what survives a shortened product, and what that risks
          bystanders    a base editor's window read as changes to the protein
          regulation    what the edit disturbs besides the protein
          silencing     what a cassette's integration site and promoter risk
          alleles       repair products ranked by what they leave behind
          epitopes      the peptides a protein could present, and the characterised ones
          neoantigens   peptides the edit created that are in no reference proteome
          deimmunise    substitutions inside an epitope, with what each costs the protein
          immunity      what the population already carries, study by study
          ligandome     the immunopeptidomics experiment that tests the prediction
          assays        what each validation assay settles, and what it cannot
          phasing       the long-read run that phases an edit with its methylation
          peptides      whether a targeted assay can see the edited region at all
          mosaic        what a bulk mean is consistent with, cell by cell
          tools         the analysis programs, with the licence of each
          database      the search database with the patient's alleles and edit products
          methylome     one epigenetics workflow, written out and run by nobody here
          spectra       the search and quantification route for an acquisition mode
          provenance    what a run has to record to be repeatable
          attributes    the quality attributes of a product, with no limit set here
          impurities    what else is in the vial, with each assay's blind spot
          stability     where the protein is liable to change on the shelf
          biomarkers    what the patient's blood is asked, and what each answer is worth
          durability    whether an epigenetic effect holds, over the interval measured
          chain         the causal chain with your own measurements on its levels
          disagree      where the levels disagree, and what each disagreement points at
          allelic       expression or methylation read per allele rather than per locus
          verify        durability measured at three levels in parallel
          threshold     how much protein the phenotype needed, in the system measured
            insert        a large insertion through a serine integrase
            outcomes      predicted repair products at a cut site
            offtargets    scan a reference, or a whole genome, for one protospacer
            gold          a CRISPR-Gold particle for a tissue, with its published dose
            legal         the regulatory path for a somatic design in a jurisdiction
            protocol      build or revise a versioned protocol
            inventory     add to, take from or list the freezer
            passages      a lineage's passages, in population doublings
            register      the project's graph and where it is incomplete
            pipeline      write a Nextflow or Snakemake workflow
            trail         seal an audit trail, or verify a sealed one
            report        export the record behind an experiment, as HTML or PDF
            synthesis     what makes a sequence hard to order from a vendor
            gmo           whether the work makes a modified organism, and what follows
            consent       what a consent record carries, and what is missing
            privacy       where the project's genetic data sits, and on what ground
            committee     which committee decides, and what it is owed
            programme     what a development programme has to produce
            packet        assemble the committee submission packet
            safety        run the safety gate on a design
            cache         report what the local reference-data cache holds
            capabilities  report native, render and GUI capabilities
            gui           start the GTK4 application
            version       print the version
        TEXT
      end
    end
  end
end
