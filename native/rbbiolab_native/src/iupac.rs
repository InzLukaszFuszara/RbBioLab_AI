// SPDX-License-Identifier: GPL-3.0-or-later
//
//! The IUPAC nucleotide alphabet: complements and ambiguity grammars.
//!
//! Bases are handled as ASCII bytes and compared case-insensitively, because the
//! Ruby side upper-cases its sequences but a reference read straight from a
//! FASTA file may be soft-masked (lower case) to mark repeats.

/// Upper-cases an ASCII byte.
#[inline]
pub fn upper(base: u8) -> u8 {
    base.to_ascii_uppercase()
}

/// Complement of one IUPAC code. Unknown bytes complement to `N`, which is what
/// the Ruby fallback does, so a malformed reference never silently matches.
pub fn complement(base: u8) -> u8 {
    match upper(base) {
        b'A' => b'T',
        b'C' => b'G',
        b'G' => b'C',
        b'T' => b'A',
        b'U' => b'A',
        b'R' => b'Y',
        b'Y' => b'R',
        b'S' => b'S',
        b'W' => b'W',
        b'K' => b'M',
        b'M' => b'K',
        b'B' => b'V',
        b'V' => b'B',
        b'D' => b'H',
        b'H' => b'D',
        _ => b'N',
    }
}

/// Bit mask of the unambiguous bases an IUPAC code stands for: bit 0 is A,
/// bit 1 C, bit 2 G, bit 3 T. Returns `None` for a byte outside the alphabet.
pub fn mask(code: u8) -> Option<u8> {
    let bits = match upper(code) {
        b'A' => 0b0001,
        b'C' => 0b0010,
        b'G' => 0b0100,
        b'T' | b'U' => 0b1000,
        b'R' => 0b0101,
        b'Y' => 0b1010,
        b'S' => 0b0110,
        b'W' => 0b1001,
        b'K' => 0b1100,
        b'M' => 0b0011,
        b'B' => 0b1110,
        b'D' => 0b1101,
        b'H' => 0b1011,
        b'V' => 0b0111,
        b'N' => 0b1111,
        _ => return None,
    };
    Some(bits)
}

/// A parsed PAM grammar: one mask per position.
pub struct Grammar {
    masks: Vec<u8>,
}

impl Grammar {
    /// Parses an IUPAC pattern, or returns `None` when it holds a byte outside
    /// the alphabet.
    pub fn parse(pattern: &[u8]) -> Option<Grammar> {
        let mut masks = Vec::with_capacity(pattern.len());
        for code in pattern {
            masks.push(mask(*code)?);
        }
        Some(Grammar { masks })
    }

    /// Length of the pattern in bases.
    pub fn len(&self) -> usize {
        self.masks.len()
    }

    /// Whether the pattern is empty.
    pub fn is_empty(&self) -> bool {
        self.masks.is_empty()
    }

    /// Whether `window`, of the same length as the pattern, satisfies it.
    pub fn matches(&self, window: &[u8]) -> bool {
        if window.len() != self.masks.len() {
            return false;
        }
        // A window base must be one concrete base that the code allows. An
        // ambiguous base in the reference does not match, which is what the Ruby
        // fallback does: `IUPAC[code].include?(base)` lists only A, C, G and T.
        window
            .iter()
            .zip(self.masks.iter())
            .all(|(base, allowed)| match mask(*base) {
                Some(bits) => bits.count_ones() == 1 && (bits & allowed) == bits,
                None => false,
            })
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn complements_every_code() {
        assert_eq!(complement(b'A'), b'T');
        assert_eq!(complement(b'g'), b'C');
        assert_eq!(complement(b'R'), b'Y');
        assert_eq!(complement(b'?'), b'N');
    }

    #[test]
    fn ngg_matches_only_ngg() {
        let grammar = Grammar::parse(b"NGG").unwrap();
        assert!(grammar.matches(b"AGG"));
        assert!(grammar.matches(b"tgg"));
        assert!(!grammar.matches(b"AGA"));
        assert!(!grammar.matches(b"AG"));
    }

    #[test]
    fn rejects_bad_codes() {
        assert!(Grammar::parse(b"NXG").is_none());
    }
}
