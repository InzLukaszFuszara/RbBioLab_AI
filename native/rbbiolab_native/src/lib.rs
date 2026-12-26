// SPDX-License-Identifier: GPL-3.0-or-later
//
//! Compute kernels for RbBioLab AI.
//!
//! The crate is built as a `cdylib` with a flat C ABI and loaded from Ruby
//! through `Fiddle` (see `lib/rbbiolab/native.rb`). Every kernel here has a
//! pure-Ruby counterpart with identical semantics, and the Ruby test suite runs
//! both over the same cases.
//!
//! The crate has **no dependencies**: the scans need nothing but the standard
//! library, which keeps the licence surface of the released binaries small and
//! makes the AppImage and MSVC builds reproducible.

pub mod bulge;
pub mod iupac;
pub mod scan;

use std::os::raw::{c_char, c_int};

/// Version string reported to `RbBioLab::Native.version`.
const VERSION: &[u8] = concat!("rbbiolab_native ", env!("CARGO_PKG_VERSION"), "\0").as_bytes();

/// Returns the crate version as a NUL-terminated C string.
///
/// # Safety
/// The returned pointer is static and must not be freed.
#[no_mangle]
pub extern "C" fn rbbio_version() -> *const c_char {
    VERSION.as_ptr() as *const c_char
}

/// Number of threads the off-target scan will use.
#[no_mangle]
pub extern "C" fn rbbio_threads() -> c_int {
    scan::thread_count() as c_int
}

/// Writes the reverse complement of `input` into `output`.
///
/// Returns the number of bytes written, or a negative value on error.
///
/// # Safety
/// `input` must point to `len` readable bytes and `output` to `len` writable
/// bytes; the two regions must not overlap.
#[no_mangle]
pub unsafe extern "C" fn rbbio_revcomp(input: *const u8, len: usize, output: *mut u8) -> i64 {
    if input.is_null() || output.is_null() {
        return -1;
    }
    let source = std::slice::from_raw_parts(input, len);
    let target = std::slice::from_raw_parts_mut(output, len);
    for (i, base) in source.iter().rev().enumerate() {
        target[i] = iupac::complement(*base);
    }
    len as i64
}

/// Scans `sequence` for matches of the IUPAC `pam` grammar.
///
/// Writes the 0-based match offsets as `u32` values into `out`, which holds
/// `out_capacity` of them, and returns the total number of matches found. A
/// return value greater than `out_capacity` means the buffer was too small and
/// only the first `out_capacity` offsets were written.
///
/// # Safety
/// The pointers must be valid for the lengths given.
#[no_mangle]
pub unsafe extern "C" fn rbbio_pam_scan(
    sequence: *const u8,
    sequence_len: usize,
    pam: *const u8,
    pam_len: usize,
    out: *mut u32,
    out_capacity: usize,
) -> i64 {
    if sequence.is_null() || pam.is_null() || out.is_null() || pam_len == 0 {
        return -1;
    }
    let sequence = std::slice::from_raw_parts(sequence, sequence_len);
    let pam = std::slice::from_raw_parts(pam, pam_len);
    let out = std::slice::from_raw_parts_mut(out, out_capacity);

    let grammar = match iupac::Grammar::parse(pam) {
        Some(grammar) => grammar,
        None => return -2,
    };

    let mut found = 0usize;
    for (position, window) in scan::windows(sequence, pam_len) {
        if grammar.matches(window) {
            if found < out_capacity {
                out[found] = position as u32;
            }
            found += 1;
        }
    }
    found as i64
}

/// Mismatch-tolerant search of `spacer` in both strands of `reference`.
///
/// Writes one hit as two `u32` values — the 0-based plus-strand position and a
/// metadata word of `(mismatches << 8) | strand`, where strand is 0 for plus and
/// 1 for minus — into `out`, which holds `out_capacity` hits. Returns the total
/// number of hits found, which may exceed `out_capacity`.
///
/// # Safety
/// The pointers must be valid for the lengths given.
#[no_mangle]
pub unsafe extern "C" fn rbbio_offtarget_scan(
    reference: *const u8,
    reference_len: usize,
    spacer: *const u8,
    spacer_len: usize,
    max_mismatches: c_int,
    out: *mut u32,
    out_capacity: usize,
) -> i64 {
    if reference.is_null() || spacer.is_null() || out.is_null() || max_mismatches < 0 {
        return -1;
    }
    let reference = std::slice::from_raw_parts(reference, reference_len);
    let spacer = std::slice::from_raw_parts(spacer, spacer_len);
    let out = std::slice::from_raw_parts_mut(out, out_capacity * 2);

    let hits = scan::offtarget(reference, spacer, max_mismatches as u32);
    for (i, hit) in hits.iter().enumerate() {
        if i >= out_capacity {
            break;
        }
        out[i * 2] = hit.position as u32;
        out[(i * 2) + 1] = (hit.mismatches << 8) | u32::from(hit.strand);
    }
    hits.len() as i64
}

/// Bulge-tolerant off-target scan.
///
/// Writes three `u32` per hit into `out`: the position, then
/// `(mismatches << 8) | strand`, then `(kind << 16) | (size << 8) | offset`,
/// where kind is 0 for no bulge, 1 for a DNA bulge and 2 for an RNA bulge.
/// Returns the number of hits found, which may exceed `out_capacity`; the
/// caller grows the buffer and asks again. Returns -1 on a bad argument.
///
/// # Safety
///
/// `reference`, `spacer` and `out` must be valid for their stated lengths, and
/// `out` must have room for `out_capacity * 3` `u32` values.
#[no_mangle]
pub unsafe extern "C" fn rbbio_offtarget_scan_bulge(
    reference: *const u8,
    reference_len: usize,
    spacer: *const u8,
    spacer_len: usize,
    max_mismatches: c_int,
    max_bulge: c_int,
    out: *mut u32,
    out_capacity: usize,
) -> i64 {
    if reference.is_null()
        || spacer.is_null()
        || out.is_null()
        || max_mismatches < 0
        || max_bulge < 0
    {
        return -1;
    }
    let reference = std::slice::from_raw_parts(reference, reference_len);
    let spacer = std::slice::from_raw_parts(spacer, spacer_len);
    let out = std::slice::from_raw_parts_mut(out, out_capacity * 3);

    let hits = bulge::offtarget_bulge(reference, spacer, max_mismatches as u32, max_bulge as u32);
    for (i, hit) in hits.iter().enumerate() {
        if i >= out_capacity {
            break;
        }
        out[i * 3] = hit.position as u32;
        out[(i * 3) + 1] = (hit.mismatches << 8) | u32::from(hit.strand);
        out[(i * 3) + 2] =
            (u32::from(hit.kind) << 16) | (u32::from(hit.size) << 8) | u32::from(hit.offset);
    }
    hits.len() as i64
}
