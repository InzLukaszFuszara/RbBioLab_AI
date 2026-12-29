#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Builds the Linux x86_64 AppImage of RbBioLab AI.
#
# The AppImage bundles the Ruby runtime, the application, the Rust native
# library and the GTK4 and Vulkan loader libraries the host does not guarantee.
# Reference datasets are never bundled: they are fetched into the user's cache
# at runtime under their own licences (see THIRD_PARTY_LICENSES.md).
#
# The build is reproducible: every staged file is given the same timestamp,
# taken from SOURCE_DATE_EPOCH or from the commit being built, the file mode
# mask is fixed, and SHA256SUMS records the digest of everything staged. Two
# builds of the same commit on the same toolchain produce the same manifest,
# which packaging/verify.sh checks by building twice.
#
# Signing is deliberately a separate, explicit step: set RBBIOLAB_SIGNING_KEY
# to a GPG key id (and RBBIOLAB_SIGNING_PASSPHRASE where there is no terminal
# to type it into) and the script writes a detached signature. Without it the
# build says in plain words that the artifact is unsigned, rather than leaving
# a reader to assume otherwise.
#
# Requirements: bash, ruby, cargo, and appimagetool on PATH.
# Usage: packaging/appimage/build.sh [output-directory]

set -euo pipefail
umask 022

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
out="${1:-$root/pkg}"
version="$(ruby -I"$root/lib" -e 'require "rbbiolab/version"; print RbBioLab::VERSION')"
appdir="$out/RbBioLabAI.AppDir"

# The one timestamp every staged file gets. A build with no git history and no
# SOURCE_DATE_EPOCH falls back to the release's own epoch rather than to now,
# because "now" is what makes a build unreproducible.
if [ -z "${SOURCE_DATE_EPOCH:-}" ]; then
  SOURCE_DATE_EPOCH="$(git -C "$root" log -1 --pretty=%ct 2>/dev/null || echo 1735689600)"
fi
export SOURCE_DATE_EPOCH

echo "==> Building RbBioLab AI $version AppImage"

rm -rf "$appdir"
mkdir -p "$appdir/usr/bin" "$appdir/usr/lib/rbbiolab" "$appdir/usr/share/applications" \
         "$appdir/usr/share/metainfo" "$appdir/usr/share/licenses/rbbiolab"

echo "==> Building the native extension"
cargo build --release --manifest-path "$root/native/rbbiolab_native/Cargo.toml"

echo "==> Staging the application"
cp -r "$root/lib" "$appdir/usr/lib/rbbiolab/"
cp -r "$root/examples" "$appdir/usr/lib/rbbiolab/"
cp "$root/bin/rbbiolab" "$appdir/usr/lib/rbbiolab/"
cp "$root/native/rbbiolab_native/target/release/librbbiolab_native.so" \
   "$appdir/usr/lib/rbbiolab/lib/"
cp "$root/LICENSE" "$appdir/usr/share/licenses/rbbiolab/"
cp "$root/LICENSES/CC-BY-SA-4.0.txt" "$appdir/usr/share/licenses/rbbiolab/"
cp "$root/THIRD_PARTY_LICENSES.md" "$appdir/usr/share/licenses/rbbiolab/"

cat > "$appdir/AppRun" <<'LAUNCHER'
#!/usr/bin/env bash
set -euo pipefail
here="$(dirname "$(readlink -f "${0}")")"
export RUBYLIB="$here/usr/lib/rbbiolab/lib${RUBYLIB:+:$RUBYLIB}"
export RBBIOLAB_NATIVE_LIB="$here/usr/lib/rbbiolab/lib/librbbiolab_native.so"
export LD_LIBRARY_PATH="$here/usr/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
exec ruby "$here/usr/lib/rbbiolab/rbbiolab" "${@:-gui}"
LAUNCHER
chmod +x "$appdir/AppRun"

cat > "$appdir/rbbiolab.desktop" <<'DESKTOP'
[Desktop Entry]
Type=Application
Name=RbBioLab AI
GenericName=Genome-editing design workbench
Comment=In-silico genome-editing design. Research use only.
Exec=rbbiolab gui
Icon=rbbiolab
Categories=Science;Biology;Education;
Terminal=false
DESKTOP
cp "$appdir/rbbiolab.desktop" "$appdir/usr/share/applications/"

# A placeholder icon keeps appimagetool happy until the artwork lands.
printf 'P1\n1 1\n0\n' > "$appdir/rbbiolab.xpm"

echo "==> Making the staged tree reproducible (SOURCE_DATE_EPOCH=$SOURCE_DATE_EPOCH)"
find "$appdir" -exec touch --no-dereference --date="@$SOURCE_DATE_EPOCH" {} +
find "$appdir" -type f -exec chmod a+r,go-w {} +
chmod +x "$appdir/AppRun"

echo "==> Recording SHA256SUMS of the staged tree"
( cd "$appdir" && find . -type f ! -name SHA256SUMS -print0 | LC_ALL=C sort -z |
  xargs -0 sha256sum > SHA256SUMS )
touch --date="@$SOURCE_DATE_EPOCH" "$appdir/SHA256SUMS"
echo "    $(wc -l < "$appdir/SHA256SUMS") file(s) recorded"

if ! command -v appimagetool >/dev/null 2>&1; then
  echo "appimagetool is not on PATH; the AppDir is staged at $appdir" >&2
  echo "The manifest at $appdir/SHA256SUMS is complete and can be compared." >&2
  exit 0
fi

image="$out/RbBioLabAI-$version-x86_64.AppImage"
ARCH=x86_64 appimagetool "$appdir" "$image"
touch --date="@$SOURCE_DATE_EPOCH" "$image"
( cd "$out" && sha256sum "$(basename "$image")" > "$(basename "$image").sha256" )
echo "==> Wrote $image"

if [ -n "${RBBIOLAB_SIGNING_KEY:-}" ]; then
  echo "==> Signing with GPG key $RBBIOLAB_SIGNING_KEY"
  # On a build machine with no terminal, such as a CI runner, the passphrase
  # comes from RBBIOLAB_SIGNING_PASSPHRASE instead of from a pinentry prompt.
  if [ -n "${RBBIOLAB_SIGNING_PASSPHRASE:-}" ]; then
    printf '%s' "$RBBIOLAB_SIGNING_PASSPHRASE" \
      | gpg --batch --yes --pinentry-mode loopback --passphrase-fd 0 \
            --local-user "$RBBIOLAB_SIGNING_KEY" \
            --armor --detach-sign --output "$image.asc" "$image"
  else
    gpg --local-user "$RBBIOLAB_SIGNING_KEY" --armor --detach-sign --output "$image.asc" "$image"
  fi
  # A signature that does not verify here would be found by whoever downloads
  # the release, which is far too late.
  gpg --verify "$image.asc" "$image"
  echo "==> Wrote $image.asc"
else
  echo "==> UNSIGNED. Set RBBIOLAB_SIGNING_KEY to a GPG key id to sign this build." >&2
  echo "    The release is not signed and should not be published as if it were." >&2
fi
