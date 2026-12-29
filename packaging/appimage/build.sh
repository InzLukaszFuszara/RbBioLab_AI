#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Builds the Linux x86_64 AppImage of RbBioLab AI.
#
# The AppImage bundles the Ruby runtime, the application, the Rust native
# library and the GTK4 libraries the host does not guarantee. It runs on a host
# with no Ruby and no GTK4 installed, which is the whole point of shipping one:
# the interpreter, its standard library, the GUI gems and the shared libraries
# they need are copied into the image and the launcher uses those, never the
# host's. What is deliberately *not* bundled is the graphics stack — glibc,
# libGL, libEGL, Mesa, the Vulkan ICDs, X11 and Wayland — because those have to
# be the host's own or the window never appears.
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
# The executable keeps its position relative to lib/, because it finds the
# library with require_relative("../lib/..."): staged one directory higher it
# looked for usr/lib/lib and found nothing.
mkdir -p "$appdir/usr/lib/rbbiolab/bin"
cp "$root/bin/rbbiolab" "$appdir/usr/lib/rbbiolab/bin/"
cp "$root/native/rbbiolab_native/target/release/librbbiolab_native.so" \
   "$appdir/usr/lib/rbbiolab/lib/"
cp "$root/LICENSE" "$appdir/usr/share/licenses/rbbiolab/"
cp "$root/LICENSES/CC-BY-SA-4.0.txt" "$appdir/usr/share/licenses/rbbiolab/"
cp "$root/THIRD_PARTY_LICENSES.md" "$appdir/usr/share/licenses/rbbiolab/"

# ---------------------------------------------------------------------------
# The Ruby runtime
#
# `exec ruby` in the launcher was the bug behind "AppRun: exec: ruby: not
# found" on a host without Ruby, which is most hosts: Fedora Silverblue and
# Bazzite ship none. The interpreter, its standard library and the gems now
# travel inside the image, and the launcher runs that one by its path.
ruby_prefix="$(ruby -e 'require "rbconfig"; print RbConfig::TOPDIR')"
ruby_api="$(ruby -e 'require "rbconfig"; print RbConfig::CONFIG["ruby_version"]')"
ruby_arch="$(ruby -e 'require "rbconfig"; print RbConfig::CONFIG["arch"]')"
runtime="$appdir/usr/ruby"

echo "==> Staging the Ruby runtime from $ruby_prefix"
mkdir -p "$runtime/bin" "$runtime/lib"
cp "$ruby_prefix/bin/ruby" "$runtime/bin/"
# -P keeps the soname symlinks as symlinks; copying them as files would double
# the size of the biggest library in the image.
cp -P "$ruby_prefix"/lib/libruby.so* "$runtime/lib/"
cp -r "$ruby_prefix/lib/ruby" "$runtime/lib/"

# The gem directory that comes with the interpreter carries this project's
# development tools as well. They are not part of a release, and the caches and
# generated documentation are not either.
rm -rf "$runtime/lib/ruby/gems/$ruby_api/cache" \
       "$runtime/lib/ruby/gems/$ruby_api/doc" \
       "$runtime/lib/ruby/gems/$ruby_api/plugins"
development_gems="rspec rubocop cucumber rdoc rbs typeprof debug parser ast
  diff-lcs regexp_parser parallel ruby-progressbar unicode-display_width
  unicode-emoji lint_roller language_server-protocol rainbow multi_test
  memoist3 sys-uname test-unit power_assert builder mini_mime"
# What is left over from compiling a gem: a Makefile holding the build
# machine's paths, object files, and the logs. None of it is used at runtime,
# and all of it differs between two builds of the same source.
find "$runtime/lib/ruby/gems/$ruby_api" \
     \( -name 'Makefile' -o -name '*.o' -o -name 'mkmf.log' -o -name 'gem_make.out' \
        -o -name '*.log' \) -delete 2>/dev/null || true

for gem_name in $development_gems; do
  rm -rf "$runtime/lib/ruby/gems/$ruby_api/gems/$gem_name"-*
  rm -f  "$runtime/lib/ruby/gems/$ruby_api/specifications/$gem_name"-*.gemspec
  find "$runtime/lib/ruby/gems/$ruby_api/extensions" -maxdepth 2 -name "$gem_name-*" \
       -exec rm -rf {} + 2>/dev/null || true
done

# The GUI gems have to be inside the image whatever the build machine did with
# its own: a machine that keeps them in a bundler directory would otherwise
# stage an interpreter with no GTK bindings at all.
staged_gems="$runtime/lib/ruby/gems/$ruby_api"
if GEM_HOME="$staged_gems" GEM_PATH="$staged_gems" "$runtime/bin/ruby" \
     -e 'Gem::Specification.find_by_name("gtk4")' > /dev/null 2>&1; then
  echo "    the GUI gems came with the interpreter"
else
  # Compiled once into a cache beside the output, then copied in. Compiling
  # them per build would make two builds of the same source differ, because two
  # compilations of the same extension do not produce the same bytes.
  gem_cache="${RBBIOLAB_GEM_CACHE:-$root/pkg/.gui-gems}"
  if [ ! -d "$gem_cache/gems" ]; then
    echo "==> Building the GUI gems into $gem_cache"
    mkdir -p "$gem_cache"
    gem install gtk4 --no-document --install-dir "$gem_cache" > /dev/null 2>&1 || true
  fi
  if [ -d "$gem_cache/gems" ]; then
    mkdir -p "$staged_gems"
    cp -r "$gem_cache"/* "$staged_gems/"
    rm -rf "$staged_gems/cache"
    echo "    the GUI gems were copied in from $gem_cache"
  else
    echo "==> The GUI gems could not be staged; this image will run the command line only" >&2
  fi
fi

# ---------------------------------------------------------------------------
# The shared libraries those need
#
# Everything the interpreter and the staged native extensions link against is
# copied in, except the libraries that must come from the host. Bundling the
# graphics stack is how an AppImage ends up with a black window on a machine
# whose driver is newer than the build container's.
host_libraries='^(ld-linux|libc|libm|libdl|libpthread|librt|libresolv|libnsl|
  libutil|libcrypt|libgcc_s|libstdc\+\+|libGL|libGLX|libGLdispatch|libOpenGL|
  libEGL|libgbm|libdrm|libglapi|libvulkan|libX11|libXau|libXdmcp|libxcb|libXext|
  libXfixes|libXrender|libXi|libXcursor|libXrandr|libXinerama|libxshmfence|
  libwayland|libasound|libpulse|libsystemd|libudev|libdbus|libselinux)'
host_libraries="$(printf '%s' "$host_libraries" | tr -d ' \n')"

copy_library_closure() {
  local object="$1"
  ldd "$object" 2>/dev/null | awk '/=> \//{print $3}' | while read -r library; do
    local name
    name="$(basename "$library")"
    if printf '%s' "$name" | grep -Eq "$host_libraries"; then
      continue
    fi
    [ -e "$appdir/usr/lib/$name" ] && continue
    cp -L "$library" "$appdir/usr/lib/$name"
  done
}

echo "==> Staging the shared libraries they link against"
copy_library_closure "$runtime/bin/ruby"
while read -r extension; do
  copy_library_closure "$extension"
done < <(find "$runtime" "$appdir/usr/lib/rbbiolab" -name '*.so' -o -name '*.so.*')
# A library pulled in above can itself need another one that nothing staged
# names directly, so the closure is walked until it stops growing.
for _pass in 1 2 3 4; do
  before="$(find "$appdir/usr/lib" -maxdepth 1 -name '*.so*' | wc -l)"
  while read -r library; do
    copy_library_closure "$library"
  done < <(find "$appdir/usr/lib" -maxdepth 1 -name '*.so*')
  [ "$(find "$appdir/usr/lib" -maxdepth 1 -name '*.so*' | wc -l)" = "$before" ] && break
done
echo "    $(find "$appdir/usr/lib" -maxdepth 1 -name '*.so*' | wc -l) library/libraries staged"

# GObject introspection reads the GUI's API from typelibs at runtime, so the
# gtk4 gem is useless without them.
typelibs="$(ruby -e 'print Dir["/usr/lib/*/girepository-1.0"].first.to_s')"
if [ -n "$typelibs" ] && [ -d "$typelibs" ]; then
  echo "==> Staging the GObject introspection typelibs"
  mkdir -p "$appdir/usr/lib/girepository-1.0"
  cp "$typelibs"/*.typelib "$appdir/usr/lib/girepository-1.0/"
else
  echo "==> No typelibs found; the GUI will not start from this image" >&2
fi

cat > "$appdir/AppRun" <<LAUNCHER
#!/usr/bin/env bash
# The interpreter is the one inside this image. The host is not asked for a
# Ruby, a gem or a GTK library, and a host that has none still runs this.
set -euo pipefail
here="\$(dirname "\$(readlink -f "\${0}")")"
runtime="\$here/usr/ruby"
# The standard library is named explicitly. A Ruby built without
# --enable-load-relative — rbenv's, and most distribution builds — looks for
# its standard library under the prefix it was *built* in, which does not
# exist on the machine this image runs on: the symptom is "RubyGems were not
# loaded" followed by "cannot load such file -- json".
export RUBYLIB="\$here/usr/lib/rbbiolab/lib:\$runtime/lib/ruby/$ruby_api:\$runtime/lib/ruby/$ruby_api/$ruby_arch\${RUBYLIB:+:\$RUBYLIB}"
export RBBIOLAB_NATIVE_LIB="\$here/usr/lib/rbbiolab/lib/librbbiolab_native.so"
export GEM_HOME="\$runtime/lib/ruby/gems/$ruby_api"
export GEM_PATH="\$GEM_HOME"
export GI_TYPELIB_PATH="\$here/usr/lib/girepository-1.0\${GI_TYPELIB_PATH:+:\$GI_TYPELIB_PATH}"
export LD_LIBRARY_PATH="\$here/usr/lib:\$runtime/lib\${LD_LIBRARY_PATH:+:\$LD_LIBRARY_PATH}"
exec "\$runtime/bin/ruby" "\$here/usr/lib/rbbiolab/bin/rbbiolab" "\${@:-gui}"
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
