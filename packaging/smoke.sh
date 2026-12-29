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

# Hiding the build machine's own interpreter matters as much as the PATH. A
# Ruby built without --enable-load-relative looks for its standard library
# under the prefix it was built in, and on the build machine that prefix is
# still there: 1.0.2 passed this test and then failed on the user's desktop
# with "RubyGems were not loaded" and "cannot load such file -- json". Where
# the kernel allows a private mount namespace, the prefix is covered with an
# empty directory for the length of the test.
ruby_prefix="$(ruby -e 'require "rbconfig"; print RbConfig::TOPDIR' 2>/dev/null || true)"
hide=""
if [ -n "$ruby_prefix" ] && [ -d "$ruby_prefix" ] && \
   unshare -m true > /dev/null 2>&1; then
  mkdir -p "$work/empty"
  hide="mount --bind $work/empty $ruby_prefix && "
  echo "==> Hiding the build machine's interpreter at $ruby_prefix"
elif [ -n "$ruby_prefix" ]; then
  echo "==> WARNING: cannot hide the build machine's interpreter at $ruby_prefix;" >&2
  echo "    this run does not prove the image carries its own standard library." >&2
fi

run_image() {
  if [ -n "$hide" ]; then
    unshare -m bash -c "${hide}exec env -i PATH=\"$work/bin\" HOME=\"$work/home\" \
      ${display_environment[*]} \"$appdir/AppRun\" $1" 2>&1
  else
    env -i PATH="$work/bin" HOME="$work/home" "${display_environment[@]}" \
      "$appdir/AppRun" "$1" 2>&1
  fi
}

# The same, but it cannot outlast its seconds. Where there is a display, the
# GUI opens a window and runs its main loop until someone closes it, so the
# only way to ask "did the launcher load its own files" is to let it start and
# then stop it. A run that is still going when the clock runs out has got past
# loading, which is what is being checked.
run_image_bounded() {
  local seconds="$1" command="$2"
  if [ -n "$hide" ]; then
    timeout -s KILL "$seconds" \
      unshare -m bash -c "${hide}exec env -i PATH=\"$work/bin\" HOME=\"$work/home\" \
        ${display_environment[*]} \"$appdir/AppRun\" $command" 2>&1
  else
    timeout -s KILL "$seconds" \
      env -i PATH="$work/bin" HOME="$work/home" "${display_environment[@]}" \
      "$appdir/AppRun" "$command" 2>&1
  fi
}

echo "==> Running the staged application with no Ruby on PATH"
output="$(run_image capabilities)" || {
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

# `rbbiolab gui` is the one command whose own files nothing else loads, and a
# file of RbBioLab's own that did not get staged reads from the outside like a
# missing gem. Without a display the window cannot open, but the launcher has
# already loaded its own files by then, so the message tells the two apart.
echo "==> Checking that the GUI launcher finds its own files"
gui_output="$(run_image_bounded 60 gui || true)"
if printf '%s' "$gui_output" | grep -q "a file of RbBioLab's own is missing"; then
  printf '%s\n' "$gui_output" | sed 's/^/    /' >&2
  echo "==> The image is missing a file of the application itself." >&2
  exit 1
fi
if printf '%s' "$gui_output" | grep -qE "rbbiolab/(lib/)?rbbiolab/.*(cannot load|No such file)"; then
  printf '%s\n' "$gui_output" | sed 's/^/    /' >&2
  echo "==> The GUI launcher could not load a file of the application itself." >&2
  exit 1
fi
echo "    (the launcher loaded its own files; it was stopped after that)"

echo "==> The image runs on a host with no Ruby"
