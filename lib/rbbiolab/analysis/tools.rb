# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../errors"
require_relative "../analysis"

module RbBioLab
  module Analysis
    # The programs the pipelines call, with the licence position of each.
    #
    # Nothing here is bundled, vendored or installed by this application. The
    # list exists so that a licence is known before a workflow names a program:
    # two of the programs most used in the field cannot be put in a pipeline
    # that someone else will run without that person's own licence, and a
    # workflow that names them silently hands the problem to whoever runs it.
    module Tools
      # One program.
      Tool = Struct.new(:name, :label, :stage, :licence, :redistributable, :what, :note,
                        :home, keyword_init: true) do
        # Whether a workflow may name this program without a question first.
        def open? = redistributable

        # Hash form for reports, the command line and the windows.
        def to_h
          { name: name, label: label, stage: stage, licence: licence,
            redistributable: redistributable, what: what, note: note, home: home }.compact
        end
      end

      # The programs, by the stage they belong to.
      REGISTRY = {
        bismark: Tool.new(
          name: :bismark, label: "Bismark", stage: :methylation_alignment,
          licence: "GPL-3.0", redistributable: true,
          what: "aligns bisulfite reads and calls methylation per cytosine",
          note: "converts the reads and the genome in silico, so the index is built twice",
          home: "https://github.com/FelixKrueger/Bismark"
        ),
        bwa_meth: Tool.new(
          name: :bwa_meth, label: "BWA-meth", stage: :methylation_alignment,
          licence: "MIT", redistributable: true,
          what: "aligns bisulfite reads against a converted genome with BWA-MEM",
          note: "faster than Bismark on large genomes; the caller is separate",
          home: "https://github.com/brentp/bwa-meth"
        ),
        modkit: Tool.new(
          name: :modkit, label: "modkit", stage: :long_read_modifications,
          licence: "ONT Public License v1.0", redistributable: false,
          what: "reads the MM and ML tags of a long-read BAM into per-site modification calls",
          note: "Oxford Nanopore's own licence: the user installs it, and a workflow that " \
                "names it has to say so",
          home: "https://github.com/nanoporetech/modkit"
        ),
        macs3: Tool.new(
          name: :macs3, label: "MACS3", stage: :peaks,
          licence: "BSD-3-Clause", redistributable: true,
          what: "calls peaks from ATAC-seq, CUT&RUN, CUT&Tag and ChIP-seq",
          note: "the fragment model matters: ATAC and CUT&RUN are not ChIP and need their " \
                "own settings",
          home: "https://github.com/macs3-project/MACS"
        ),
        diffbind: Tool.new(
          name: :diffbind, label: "DiffBind", stage: :differential_binding,
          licence: "Artistic-2.0", redistributable: true,
          what: "compares peak occupancy between conditions",
          note: "its answer depends on the normalisation chosen, which is a decision rather " \
                "than a default",
          home: "https://bioconductor.org/packages/DiffBind"
        ),
        csaw: Tool.new(
          name: :csaw, label: "csaw", stage: :differential_binding,
          licence: "GPL-3.0", redistributable: true,
          what: "counts reads in windows rather than in called peaks",
          note: "avoids the peak caller's own decisions, at the cost of a harder result to " \
                "read",
          home: "https://bioconductor.org/packages/csaw"
        ),
        methylkit: Tool.new(
          name: :methylkit, label: "methylKit", stage: :differential_methylation,
          licence: "Artistic-2.0", redistributable: true,
          what: "finds differentially methylated bases and regions",
          note: "per-base tests need coverage per base, which is what the experiment is " \
                "usually short of",
          home: "https://bioconductor.org/packages/methylKit"
        ),
        dss: Tool.new(
          name: :dss, label: "DSS", stage: :differential_methylation,
          licence: "GPL-3.0", redistributable: true,
          what: "finds differentially methylated regions with a beta-binomial model",
          note: "models the dispersion between replicates, so it needs replicates",
          home: "https://bioconductor.org/packages/DSS"
        ),
        metilene: Tool.new(
          name: :metilene, label: "metilene", stage: :differential_methylation,
          licence: "GPL-2.0", redistributable: true,
          what: "segments the methylome into differentially methylated regions",
          note: "fast on whole genomes and does not need the regions named in advance",
          home: "https://www.bioinf.uni-leipzig.de/Software/metilene/"
        ),
        chromhmm: Tool.new(
          name: :chromhmm, label: "ChromHMM", stage: :chromatin_states,
          licence: "GPL-3.0", redistributable: true,
          what: "learns chromatin states from several mark tracks at once",
          note: "the state names are the user's own reading of the emission matrix, not the " \
                "program's",
          home: "https://ernstlab.biolchem.ucla.edu/ChromHMM/"
        ),
        chromvar: Tool.new(
          name: :chromvar, label: "chromVAR", stage: :motif_accessibility,
          licence: "MIT", redistributable: true,
          what: "scores motif accessibility per cell from sparse scATAC data",
          note: "built for exactly the sparsity that makes per-cell peak calling useless",
          home: "https://bioconductor.org/packages/chromVAR"
        ),
        tobias: Tool.new(
          name: :tobias, label: "TOBIAS", stage: :footprints,
          licence: "MIT", redistributable: true,
          what: "corrects Tn5 bias and scores footprints per motif",
          note: "a footprint is an inference about occupancy, and the correction is what " \
                "makes it one rather than a Tn5 artefact",
          home: "https://github.com/loosolab/TOBIAS"
        ),
        cooltools: Tool.new(
          name: :cooltools, label: "cooltools", stage: :contacts,
          licence: "MIT", redistributable: true,
          what: "balances contact matrices and calls compartments, insulation and dots",
          note: "works on .cool and .mcool files, which is the format the contact map wants " \
                "to be in",
          home: "https://github.com/open2c/cooltools"
        ),
        hicexplorer: Tool.new(
          name: :hicexplorer, label: "HiCExplorer", stage: :contacts,
          licence: "GPL-3.0", redistributable: true,
          what: "builds, corrects and plots contact matrices and calls domains",
          note: "a domain call depends on the resolution and the window, both of which belong " \
                "in the record",
          home: "https://github.com/deeptools/HiCExplorer"
        ),
        comet: Tool.new(
          name: :comet, label: "Comet", stage: :spectrum_search,
          licence: "Apache-2.0", redistributable: true,
          what: "searches MS/MS spectra against a sequence database",
          note: "the open route: it may be put in a workflow that anyone runs",
          home: "https://uwpr.github.io/Comet/"
        ),
        sage: Tool.new(
          name: :sage, label: "Sage", stage: :spectrum_search,
          licence: "MIT", redistributable: true,
          what: "searches MS/MS spectra, including open and chimeric searches",
          note: "the other open route, and fast enough to re-search a whole study when the " \
                "database changes — which is what adding a variant FASTA means",
          home: "https://github.com/lazear/sage"
        ),
        msfragger: Tool.new(
          name: :msfragger, label: "MSFragger", stage: :spectrum_search,
          licence: "academic use only", redistributable: false,
          what: "searches MS/MS spectra, with a fast open search",
          note: "academic-use-only: a commercial user needs their own licence, so this " \
                "application neither bundles it nor assumes it. The workflow names it only " \
                "where the user says they have it.",
          home: "https://msfragger.nesvilab.org/"
        ),
        diann: Tool.new(
          name: :diann, label: "DIA-NN", stage: :dia_quantification,
          licence: "paid licence since 1.9.2", redistributable: false,
          what: "analyses data-independent acquisition runs",
          note: "versions from 1.9.2 require a paid licence. Earlier versions carried other " \
                "terms; whichever is used, this application does not ship or install it.",
          home: "https://github.com/vdemichev/DiaNN"
        ),
        msstats: Tool.new(
          name: :msstats, label: "MSstats", stage: :differential_abundance,
          licence: "Artistic-2.0", redistributable: true,
          what: "tests differential protein abundance across conditions",
          note: "expects the experimental design declared, which is where most of the " \
                "mistakes are",
          home: "https://bioconductor.org/packages/MSstats"
        ),
        limma: Tool.new(
          name: :limma, label: "limma", stage: :differential_abundance,
          licence: "GPL-2.0", redistributable: true,
          what: "fits linear models with empirical Bayes moderation",
          note: "the moderation is what makes three replicates usable; it does not make one " \
                "usable",
          home: "https://bioconductor.org/packages/limma"
        ),
        gsea: Tool.new(
          name: :gsea, label: "GSEA", stage: :enrichment,
          licence: "BSD-3-Clause", redistributable: true,
          what: "tests whether a gene set is enriched towards one end of a ranked list",
          note: "the gene sets themselves carry their own terms: MSigDB's collections are " \
                "not all redistributable",
          home: "https://www.gsea-msigdb.org/"
        )
      }.freeze

      # Said wherever a program's licence is shown.
      NOTHING_IS_BUNDLED =
        "No program in this list ships with this application, and none is installed by it. " \
        "The list says what each one does and under which licence, so that the licence is " \
        "known before a workflow names the program."

      # Said wherever a non-redistributable program would be named.
      THE_PROBLEM_IS_HANDED_ON =
        "A workflow that names a program somebody else has to licence hands that problem to " \
        "whoever runs it. Where this application writes such a step it says so in the " \
        "workflow and in its README, and it offers the open route beside it."

      module_function

      # Every program this version knows.
      def all = REGISTRY.values

      # The stages the programs are grouped by.
      def stages = REGISTRY.each_value.map(&:stage).uniq

      # The programs of one stage.
      def stage(name) = REGISTRY.each_value.select { |tool| tool.stage == name.to_sym }

      # One program by name.
      def [](name)
        REGISTRY.fetch(name.to_s.tr("-", "_").to_sym) do
          raise UnknownComponentError,
                "unknown tool #{name.inspect}; known: #{REGISTRY.keys.join(", ")}"
        end
      end

      # The programs a workflow may name without the user's own licence.
      def open = all.select(&:open?)

      # The programs the user has to licence themselves.
      def licensed = all.reject(&:open?)

      # :call-seq:
      #   Tools.route(stage) -> Hash
      #
      # The open route for a stage and the licensed alternatives beside it.
      def route(stage_name)
        tools = stage(stage_name)
        if tools.empty?
          raise UnknownComponentError,
                "no tool of this application's list is at stage #{stage_name.inspect}; " \
                "known: #{stages.join(", ")}"
        end

        { stage: stage_name.to_sym, open: tools.select(&:open?).map(&:to_h),
          licensed: tools.reject(&:open?).map(&:to_h),
          notes: route_notes(tools) }
      end

      # What the user has to be told about a stage.
      def route_notes(tools)
        notes = [NOTHING_IS_BUNDLED]
        notes << THE_PROBLEM_IS_HANDED_ON if tools.any? { |tool| !tool.open? }
        if tools.none?(&:open?)
          notes << "Every program this application knows at this stage needs the user's own " \
                   "licence. There is no open route to offer here, and saying so is better " \
                   "than naming one of them as a default."
        end
        notes
      end

      private_class_method :route_notes
    end
  end
end
