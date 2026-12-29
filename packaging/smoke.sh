#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Runs a staged AppDir on a machine that has no Ruby, which is what the release
# promises and what it did not do: "AppRun: exec: ruby: not found" was the first
# thing a user of 1.0.1 saw on Fedora Silverblue.
#
# The test builds a PATH containing only the handful of programs the launcher
# itself needs — and no interpreter — then runs the application through it. A
# host Ruby cannot be what answers, because there is none to find.
#
# Usage: packaging/smoke.sh [appdir]

set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
appdir="${1:-$root/pkg/RbBioLabAI.AppDir}"

if [ ! -x "$appdir/AppRun" ]; then
  echo "no AppRun at $appdir; build it first with packaging/appimage/build.sh" >&2
  exit 1
fi

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/bin" "$work/home"

# Only what AppRun uses, and nothing that could stand in for the interpreter.
for program in bash dirname readlink; do
  path="$(command -v "$program")"
  ln -s "$path" "$work/bin/$program"
done

if PATH="$work/bin" command -v ruby > /dev/null 2>&1; then
  echo "the test environment still has a Ruby on PATH; the test would prove nothing" >&2
  exit 1
fi

# A display, where there is one, is the host's: the GUI cannot be exercised
# without it, and it brings no interpreter with it.
display_environment=()
[ -n "${DISPLAY:-}" ] && display_environment+=("DISPLAY=$DISPLAY")
[ -n "${XAUTHORITY:-}" ] && display_environment+=("XAUTHORITY=$XAUTHORITY")

echo "==> Running the staged application with no Ruby on PATH"
output="$(env -i PATH="$work/bin" HOME="$work/home" "${display_environment[@]}" \
  "$appdir/AppRun" capabilities 2>&1)" || {
  echo "$output" >&2
  echo "==> The image does not run without a host Ruby." >&2
  exit 1
}

printf '%s\n' "$output" | sed 's/^/    /'

for expected in "rbbiolab" "native:" "render:"; do
  if ! printf '%s' "$output" | grep -q "$expected"; then
    echo "==> Ran, but printed no \"$expected\" line; the runtime is incomplete." >&2
    exit 1
  fi
done

# The GUI needs a display, so this only checks that the bindings and their
# libraries are inside the image: "gtk4 not installed" here means the gems or
# the GTK libraries did not get staged.
if printf '%s' "$output" | grep -q "gui:     gtk4 not installed"; then
  if [ -n "${DISPLAY:-}" ]; then
    echo "==> The GUI bindings are missing from the image." >&2
    exit 1
  fi
  echo "    (no display here, so the GUI bindings were not exercised)"
fi

echo "==> The image runs on a host with no Ruby"
