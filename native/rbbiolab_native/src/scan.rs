// SPDX-License-Identifier: GPL-3.0-or-later
//
//! Sequence scans: sliding windows, and the mismatch-tolerant off-target search
//! that the guide designer runs for every candidate.

use crate::iupac;
use std::thread;

/// One off-target hit.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct Hit {
    /// 0-based start of the matching window on the plus strand.
    pub position: usize,
    /// 0 for the plus strand, 1 for the minus strand.
    pub strand: u8,
    /// Number of mismatching bases.
    pub mismatches: u32,
}

/// Smallest slice a worker thread is given. Below this the scan is serial,
/// because thread set-up would cost more than the work.
const MIN_CHUNK: usize = 64 * 1024;

/// Number of threads the off-target scan uses: the machine's parallelism, or 1
/// when it cannot be determined.
pub fn thread_count() -> usize {
    thread::available_parallelism()
        .map(|n| n.get())
        .unwrap_or(1)
}

/// Every window of `width` bases in `sequence`, with its 0-based offset.
pub fn windows(sequence: &[u8], width: usize) -> impl Iterator<Item = (usize, &[u8])> {
    sequence.windows(width.max(1)).enumerate()
}

/// Mismatches between two equal-length windows, stopping once `limit` is
/// exceeded. Returns `None` when the window is further away than `limit`.
#[inline]
pub fn mismatches(window: &[u8], query: &[u8], limit: u32) -> Option<u32> {
    let mut count = 0u32;
    for (a, b) in window.iter().zip(query.iter()) {
        if iupac::upper(*a) != iupac::upper(*b) {
            count += 1;
            if count > limit {
                return None;
            }
        }
    }
    Some(count)
}

/// Searches both strands of `reference` for windows that differ from `spacer` by
/// at most `max_mismatches` bases.
///
/// Hits are returned ordered by position, then plus strand before minus, which
/// is the order the Ruby fallback produces, so the two implementations can be
/// compared element by element.
pub fn offtarget(reference: &[u8], spacer: &[u8], max_mismatches: u32) -> Vec<Hit> {
    let width = spacer.len();
    if width == 0 || reference.len() < width {
        return Vec::new();
    }

    let reverse: Vec<u8> = spacer.iter().rev().map(|b| iupac::complement(*b)).collect();
    let starts = reference.len() - width + 1;
    let threads = thread_count().min(starts / MIN_CHUNK.max(1) + 1).max(1);

    if threads == 1 {
        return scan_range(reference, spacer, &reverse, max_mismatches, 0, starts);
    }

    let chunk = starts.div_ceil(threads);
    let mut parts: Vec<Vec<Hit>> =
        thread::scope(|scope| {
            let mut handles = Vec::with_capacity(threads);
            for index in 0..threads {
                let from = index * chunk;
                if from >= starts {
                    break;
                }
                let to = ((index + 1) * chunk).min(starts);
                let reverse = &reverse;
                handles.push(scope.spawn(move || {
                    scan_range(reference, spacer, reverse, max_mismatches, from, to)
                }));
            }
            handles.into_iter().filter_map(|h| h.join().ok()).collect()
        });

    let mut hits: Vec<Hit> = Vec::with_capacity(parts.iter().map(|p| p.len()).sum());
    for part in parts.drain(..) {
        hits.extend(part);
    }
    hits
}

/// Scans the start positions `from..to` of `reference`.
fn scan_range(
    reference: &[u8],
    spacer: &[u8],
    reverse: &[u8],
    max_mismatches: u32,
    from: usize,
    to: usize,
) -> Vec<Hit> {
    let width = spacer.len();
    let mut hits = Vec::new();
    for position in from..to {
        let window = &reference[position..position + width];
        if let Some(count) = mismatches(window, spacer, max_mismatches) {
            hits.push(Hit {
                position,
                strand: 0,
                mismatches: count,
            });
        }
        if let Some(count) = mismatches(window, reverse, max_mismatches) {
            hits.push(Hit {
                position,
                strand: 1,
                mismatches: count,
            });
        }
    }
    hits
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn finds_the_exact_site_once_per_strand() {
        // The spacer is deliberately not self-complementary, so its site is a
        // hit on the plus strand only.
        let reference = b"AAAAACGTTGCAATCGAAAAA";
        let spacer = b"ACGTTGCAATCG";
        let hits = offtarget(reference, spacer, 0);
        assert_eq!(hits.len(), 1);
        assert_eq!(
            hits[0],
            Hit {
                position: 4,
                strand: 0,
                mismatches: 0
            }
        );
    }

    #[test]
    fn a_self_complementary_spacer_hits_both_strands() {
        let reference = b"AAAAACGTACGTACGTAAAAA";
        let spacer = b"ACGTACGTACGT";
        let hits = offtarget(reference, spacer, 0);
        assert_eq!(hits.len(), 2);
        assert_eq!(hits[0].strand, 0);
        assert_eq!(hits[1].strand, 1);
        assert_eq!(hits[0].position, hits[1].position);
    }

    #[test]
    fn finds_the_reverse_complement() {
        let reference = b"TTTTACGTACGTACGTTTTT";
        let spacer = b"ACGTACGTACGT";
        let reverse: Vec<u8> = spacer.iter().rev().map(|b| iupac::complement(*b)).collect();
        let hits = offtarget(reference, &reverse, 0);
        assert!(hits.iter().any(|h| h.strand == 1 && h.position == 4));
    }

    #[test]
    fn respects_the_mismatch_budget() {
        let reference = b"GGGGACGTTGCAATCAGGGGG";
        let spacer = b"ACGTTGCAATCG";
        assert!(offtarget(reference, spacer, 0).is_empty());
        assert_eq!(offtarget(reference, spacer, 1).len(), 1);
    }

    #[test]
    fn handles_a_reference_shorter_than_the_spacer() {
        assert!(offtarget(b"ACGT", b"ACGTACGTACGT", 3).is_empty());
    }

    #[test]
    fn parallel_and_serial_agree() {
        let reference: Vec<u8> = std::iter::repeat(b"ACGTTGCAATCG".iter().copied())
            .take(40_000)
            .flatten()
            .collect();
        let spacer = b"ACGTTGCAATCGACGTTGCA";
        let parallel = offtarget(&reference, spacer, 2);
        let serial = scan_range(
            &reference,
            spacer,
            &spacer
                .iter()
                .rev()
                .map(|b| iupac::complement(*b))
                .collect::<Vec<u8>>(),
            2,
            0,
            reference.len() - spacer.len() + 1,
        );
        assert_eq!(parallel, serial);
    }
}
