# Examples

Short, illustrative sequence extracts used by the test suite, the Cucumber
features and the quick-start commands in the README. They are extracts of public
reference sequences and are here for testing only; real work loads sequences
through the reference-data layer (v0.2), which fetches and caches them from
Ensembl, RefSeq and the other sources listed in THIRD_PARTY_LICENSES.md.

`1A8O.pdb` is the deposited HIV-1 capsid C-terminal domain, used by the test
suite to check `Model::SecondaryStructure` against the helix records its own
depositor wrote. wwPDB distributes PDB entries under CC0, as recorded in
THIRD_PARTY_LICENSES.md.

`HBB_methylation.sam` is five alignment records written by hand from the
SAMtags specification's description of the `MM` and `ML` tags, to exercise
`Validation::ModifiedBases`: a forward read, a read with one base left
uncertain, a reverse-strand read, a read with a deletion, and an unmapped read.
No basecaller output is redistributed here, and nothing in it is measured data.

Documentation licensed CC BY-SA 4.0.
