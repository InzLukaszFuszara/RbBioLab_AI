// SPDX-License-Identifier: GPL-3.0-or-later
//
//! Bulge-tolerant off-target search.
//!
//! A guide can cut a site that carries an extra base, or that is missing one:
//! the duplex simply loops the odd base out. Those sites are invisible to a
//! mismatch-only scan, and they are real off-targets, so a genome-wide search
//! has to allow for them the way Cas-OFFinder does.
//!
//! Two kinds of bulge are searched for:
//!
//! * a **DNA bulge** — the genomic site has `b` bases the guide does not, so the
//!   window is `b` bases longer than the spacer;
//! * an **RNA bulge** — the guide has `b` bases the site does not, so the window
//!   is `b` bases shorter.
//!
//! A bulge at either end of the spacer is the same alignment as sliding the
//! window along, so only interior offsets are tried.

use crate::iupac;
use crate::scan::{self, Hit};

/// One hit, with the bulge it needed, if any.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct BulgeHit {
    /// 0-based start of the aligned window on the plus strand.
    pub position: usize,
    /// 0 for the plus strand, 1 for the minus strand.
    pub strand: u8,
    /// Mismatching bases outside the bulge.
    pub mismatches: u32,
    /// 0 none, 1 a DNA bulge, 2 an RNA bulge.
    pub kind: u8,
    /// Bases looped out; 0 when `kind` is 0.
    pub size: u8,
    /// Offset in the spacer where the bulge sits; 0 when `kind` is 0.
    pub offset: u8,
}

impl BulgeHit {
    /// Total edits the alignment needed: mismatches plus looped-out bases.
    pub fn edits(&self) -> u32 {
        self.mismatches + u32::from(self.size)
    }

    /// A plain, bulge-free hit.
    fn plain(hit: Hit) -> Self {
        BulgeHit {
            position: hit.position,
            strand: hit.strand,
            mismatches: hit.mismatches,
            kind: 0,
            size: 0,
            offset: 0,
        }
    }
}

/// Searches both strands of `reference` for sites within `max_mismatches`
/// mismatches of `spacer`, allowing up to `max_bulge` looped-out bases.
///
/// With `max_bulge` of 0 this is the mismatch-only scan, hit for hit. For each
/// start position and strand only the **best** alignment is kept — fewest total
/// edits, and among equals the one with fewer bulges — so a site is reported
/// once, as the alignment a reviewer would draw for it, rather than once per
/// way of writing the same loop.
pub fn offtarget_bulge(
    reference: &[u8],
    spacer: &[u8],
    max_mismatches: u32,
    max_bulge: u32,
) -> Vec<BulgeHit> {
    if max_bulge == 0 {
        return scan::offtarget(reference, spacer, max_mismatches)
            .into_iter()
            .map(BulgeHit::plain)
            .collect();
    }

    let width = spacer.len();
    if width == 0 || reference.len() < width {
        return Vec::new();
    }

    let reverse: Vec<u8> = spacer.iter().rev().map(|b| iupac::complement(*b)).collect();
    let mut hits = Vec::new();
    for position in 0..reference.len() {
        for (strand, query) in [(0u8, spacer), (1u8, reverse.as_slice())] {
            if let Some(hit) = best_at(
                reference,
                position,
                query,
                strand,
                max_mismatches,
                max_bulge,
            ) {
                hits.push(hit);
            }
        }
    }
    hits.sort_by_key(|hit| (hit.position, hit.strand));
    hits
}

/// The best alignment of `query` starting at `position`, or `None` when none is
/// within the budget.
fn best_at(
    reference: &[u8],
    position: usize,
    query: &[u8],
    strand: u8,
    max_mismatches: u32,
    max_bulge: u32,
) -> Option<BulgeHit> {
    let width = query.len();
    let mut best: Option<BulgeHit> = None;

    if position + width <= reference.len() {
        let window = &reference[position..position + width];
        if let Some(count) = scan::mismatches(window, query, max_mismatches) {
            best = Some(BulgeHit {
                position,
                strand,
                mismatches: count,
                kind: 0,
                size: 0,
                offset: 0,
            });
        }
    }

    for size in 1..=max_bulge.min(u32::from(u8::MAX)) {
        for offset in 1..width.saturating_sub(size as usize) {
            if let Some(candidate) = dna_bulge(reference, position, query, size, offset) {
                consider(&mut best, candidate, strand, position, max_mismatches);
            }
            if let Some(candidate) = rna_bulge(reference, position, query, size, offset) {
                consider(&mut best, candidate, strand, position, max_mismatches);
            }
        }
    }
    best
}

/// Keeps `candidate` when it is within budget and better than what is held.
fn consider(
    best: &mut Option<BulgeHit>,
    candidate: BulgeHit,
    strand: u8,
    position: usize,
    max_mismatches: u32,
) {
    if candidate.mismatches > max_mismatches {
        return;
    }
    let candidate = BulgeHit {
        position,
        strand,
        ..candidate
    };
    let better = match best {
        None => true,
        Some(current) => (candidate.edits(), candidate.size) < (current.edits(), current.size),
    };
    if better {
        *best = Some(candidate);
    }
}

/// Alignment with `size` extra genomic bases looped out at `offset`.
fn dna_bulge(
    reference: &[u8],
    position: usize,
    query: &[u8],
    size: u32,
    offset: usize,
) -> Option<BulgeHit> {
    let size = size as usize;
    let width = query.len();
    let stop = position.checked_add(width + size)?;
    if stop > reference.len() {
        return None;
    }
    let window = &reference[position..stop];

    let mut mismatches = 0u32;
    for index in 0..width {
        let base = if index < offset {
            window[index]
        } else {
            window[index + size]
        };
        if iupac::upper(base) != iupac::upper(query[index]) {
            mismatches += 1;
        }
    }
    Some(BulgeHit {
        position,
        strand: 0,
        mismatches,
        kind: 1,
        size: size as u8,
        offset: offset as u8,
    })
}

/// Alignment with `size` bases of the guide looped out at `offset`.
fn rna_bulge(
    reference: &[u8],
    position: usize,
    query: &[u8],
    size: u32,
    offset: usize,
) -> Option<BulgeHit> {
    let size = size as usize;
    let width = query.len();
    if width <= size {
        return None;
    }
    let stop = position.checked_add(width - size)?;
    if stop > reference.len() {
        return None;
    }
    let window = &reference[position..stop];

    let mut mismatches = 0u32;
    for index in 0..width {
        if index >= offset && index < offset + size {
            continue;
        }
        let base = if index < offset {
            window[index]
        } else {
            window[index - size]
        };
        if iupac::upper(base) != iupac::upper(query[index]) {
            mismatches += 1;
        }
    }
    Some(BulgeHit {
        position,
        strand: 0,
        mismatches,
        kind: 2,
        size: size as u8,
        offset: offset as u8,
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn without_a_bulge_budget_it_is_the_mismatch_scan() {
        let reference = b"AAAAACGTTGCAATCGAAAAA";
        let spacer = b"ACGTTGCAATCG";
        let plain = scan::offtarget(reference, spacer, 1);
        let bulged = offtarget_bulge(reference, spacer, 1, 0);
        assert_eq!(plain.len(), bulged.len());
        assert!(bulged.iter().all(|hit| hit.kind == 0));
        assert_eq!(plain[0].position, bulged[0].position);
    }

    #[test]
    fn finds_a_site_carrying_one_extra_base() {
        // ACGTTGCAATCG with a T inserted after position 5.
        let reference = b"TTTTTACGTTTGCAATCGTTTTT";
        let spacer = b"ACGTTGCAATCG";
        assert!(scan::offtarget(reference, spacer, 0).is_empty());

        let hits = offtarget_bulge(reference, spacer, 0, 1);
        let hit = hits
            .iter()
            .find(|hit| hit.kind == 1 && hit.mismatches == 0)
            .expect("a DNA bulge hit");
        assert_eq!(hit.position, 5);
        assert_eq!(hit.size, 1);
        assert_eq!(hit.edits(), 1);
    }

    #[test]
    fn finds_a_site_missing_one_base() {
        // ACGTTGCAATCG with the second T of TTG removed.
        let reference = b"TTTTTACGTGCAATCGTTTTT";
        let spacer = b"ACGTTGCAATCG";
        assert!(scan::offtarget(reference, spacer, 0).is_empty());

        let hits = offtarget_bulge(reference, spacer, 0, 1);
        let hit = hits
            .iter()
            .find(|hit| hit.kind == 2 && hit.mismatches == 0)
            .expect("an RNA bulge hit");
        assert_eq!(hit.position, 5);
        assert_eq!(hit.size, 1);
    }

    #[test]
    fn prefers_the_alignment_with_fewer_edits() {
        let reference = b"TTTTTACGTTGCAATCGTTTTT";
        let spacer = b"ACGTTGCAATCG";
        let hits = offtarget_bulge(reference, spacer, 2, 1);
        let hit = hits
            .iter()
            .find(|hit| hit.position == 5 && hit.strand == 0)
            .expect("the perfect site");
        assert_eq!(hit.kind, 0);
        assert_eq!(hit.edits(), 0);
    }

    #[test]
    fn reports_one_alignment_per_position_and_strand() {
        let reference = b"ACGTACGTACGTACGTACGTACGT";
        let spacer = b"ACGTACGT";
        let hits = offtarget_bulge(reference, spacer, 2, 2);
        let mut keys: Vec<(usize, u8)> =
            hits.iter().map(|hit| (hit.position, hit.strand)).collect();
        let total = keys.len();
        keys.sort_unstable();
        keys.dedup();
        assert_eq!(keys.len(), total);
    }

    #[test]
    fn a_short_reference_yields_nothing() {
        assert!(offtarget_bulge(b"ACGT", b"ACGTACGTACGT", 2, 1).is_empty());
    }
}
