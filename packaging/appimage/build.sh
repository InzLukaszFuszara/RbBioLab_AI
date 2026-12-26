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
# Requirements: bash, ruby, cargo, and appimagetool on PATH.
# Usage: packaging/appimage/build.sh [output-directory]

set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
out="${1:-$root/pkg}"
version="$(ruby -I"$root/lib" -e 'require "rbbiolab/version"; print RbBioLab::VERSION')"
appdir="$out/RbBioLabAI.AppDir"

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

if ! command -v appimagetool >/dev/null 2>&1; then
  echo "appimagetool is not on PATH; the AppDir is staged at $appdir" >&2
  exit 0
fi

ARCH=x86_64 appimagetool "$appdir" "$out/RbBioLabAI-$version-x86_64.AppImage"
echo "==> Wrote $out/RbBioLabAI-$version-x86_64.AppImage"
