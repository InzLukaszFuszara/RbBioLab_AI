#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Checks that the Linux build is reproducible: builds the staged tree twice
# into two directories and compares the manifests.
#
# A difference is printed file by file, because the useful output of a
# reproducibility check is not "yes" or "no" but which file moved.
#
# Usage: packaging/verify.sh [work-directory]

set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
work="${1:-$(mktemp -d)}"
mkdir -p "$work"
first="$work/build-1"
second="$work/build-2"

echo "==> Building twice under $work"
"$root/packaging/appimage/build.sh" "$first" > "$work/build-1.log" 2>&1
"$root/packaging/appimage/build.sh" "$second" > "$work/build-2.log" 2>&1

one="$first/RbBioLabAI.AppDir/SHA256SUMS"
two="$second/RbBioLabAI.AppDir/SHA256SUMS"

for manifest in "$one" "$two"; do
  if [ ! -f "$manifest" ]; then
    echo "no manifest at $manifest; see the build logs in $work" >&2
    exit 1
  fi
done

if diff -u "$one" "$two" > "$work/manifest.diff"; then
  echo "==> Reproducible: $(wc -l < "$one") file(s), identical digests"
  exit 0
fi

echo "==> NOT reproducible. Files that differ between the two builds:" >&2
grep -E '^[+-][^+-]' "$work/manifest.diff" | sed 's/^/    /' >&2
echo "    full diff: $work/manifest.diff" >&2
exit 1
