# SPDX-License-Identifier: GPL-3.0-or-later
#
# Builds the Windows x86_64 release of RbBioLab AI with the MSVC toolchain.
#
# The release carries its own interpreter. Nothing is expected on the machine
# it is installed on: the portable RubyInstaller build, the standard library,
# the GUI gems and the GTK4 DLLs they need are all staged into the folder, and
# the launchers run that interpreter by its path. A Windows machine with no
# Ruby and no GTK4 installed runs this, which is the point of shipping it.
#
# Requirements at build time: Visual Studio Build Tools (MSVC), Rust with the
# x86_64-pc-windows-msvc target, a Ruby with the MSYS2 toolchain (`ridk`) to
# compile the GUI gems against, and 7-Zip to unpack the portable interpreter.
# Inno Setup (`ISCC.exe`) builds the installer; without it the staged folder
# and its archive are still produced.
#
# The build is reproducible in the same way as the Linux one: every staged
# file is given one timestamp, taken from SOURCE_DATE_EPOCH or the commit being
# built, and SHA256SUMS records the digest of everything staged, so two builds
# of the same commit can be compared file by file.
#
# Signing is a separate, explicit step. Set RBBIOLAB_SIGNING_CERT to a
# certificate thumbprint (or a .pfx path with RBBIOLAB_SIGNING_PASSWORD) and
# the script Authenticode-signs the installer with signtool. Without it the
# build says plainly that the artifact is unsigned, which on Windows means
# SmartScreen will warn the people who download it.
#
#   pwsh packaging\windows\build.ps1 -OutputDirectory pkg

[CmdletBinding()]
param(
    [string]$OutputDirectory = "pkg",
    [string]$Target = "x86_64-pc-windows-msvc",
    # The interpreter that travels inside the release. It is pinned by digest:
    # a release must not change because an upstream file did.
    [string]$RubyVersion = "3.3.6-1",
    [string]$RubyDigest = "c0409afee7429b1c2da3a0ce4ecf1ac65673e47901cc4ae455f0d08e1975d179",
    [switch]$SkipGui
)

$ErrorActionPreference = "Stop"
$root = Resolve-Path (Join-Path $PSScriptRoot "..\..")
$version = & ruby -I"$root\lib" -e 'require "rbbiolab/version"; print RbBioLab::VERSION'
$stage = Join-Path $OutputDirectory "RbBioLabAI-$version-win64"

Write-Host "==> Building RbBioLab AI $version for $Target"

if (Test-Path $stage) { Remove-Item -Recurse -Force $stage }
New-Item -ItemType Directory -Force -Path "$stage\lib", "$stage\bin", "$stage\licenses" | Out-Null

Write-Host "==> Building the native extension with MSVC"
& cargo build --release --target $Target --manifest-path "$root\native\rbbiolab_native\Cargo.toml"
if ($LASTEXITCODE -ne 0) { throw "cargo build failed" }

Write-Host "==> Staging the application"
Copy-Item -Recurse "$root\lib\*" "$stage\lib"
Copy-Item -Recurse "$root\examples" "$stage\examples"
# The executable finds the library with require_relative("../lib/..."), so it
# keeps its position relative to lib\ inside the staged tree.
Copy-Item "$root\bin\rbbiolab" "$stage\bin\rbbiolab"
Copy-Item "$root\native\rbbiolab_native\target\$Target\release\rbbiolab_native.dll" "$stage\lib"
Copy-Item "$root\LICENSE", "$root\LICENSES\CC-BY-SA-4.0.txt", "$root\THIRD_PARTY_LICENSES.md" "$stage\licenses"

# ---------------------------------------------------------------------------
# The interpreter
Write-Host "==> Staging the Ruby $RubyVersion runtime"
$archive = Join-Path ([IO.Path]::GetTempPath()) "rubyinstaller-$RubyVersion-x64.7z"
if (-not (Test-Path $archive)) {
    $url = "https://github.com/oneclick/rubyinstaller2/releases/download/RubyInstaller-$RubyVersion/rubyinstaller-$RubyVersion-x64.7z"
    Invoke-WebRequest -Uri $url -OutFile $archive
}
$digest = (Get-FileHash -Algorithm SHA256 $archive).Hash.ToLower()
if ($digest -ne $RubyDigest.ToLower()) {
    throw "the downloaded interpreter does not match the pinned digest: got $digest, expected $RubyDigest"
}
$unpacked = Join-Path ([IO.Path]::GetTempPath()) "rubyinstaller-$RubyVersion"
if (Test-Path $unpacked) { Remove-Item -Recurse -Force $unpacked }
# A PATH that has MSYS2 on it — any machine with RubyInstaller's devkit —
# resolves "7z" to a shell script, which PowerShell refuses to run in a
# pipeline ("Cannot run a document in the middle of a pipeline"). The real
# executable is found by name and path instead.
$sevenZip = @(
    "$env:ProgramFiles\7-Zip\7z.exe",
    "${env:ProgramFiles(x86)}\7-Zip\7z.exe"
) | Where-Object { Test-Path $_ } | Select-Object -First 1
if (-not $sevenZip) {
    $sevenZip = (Get-Command 7z.exe -CommandType Application -ErrorAction SilentlyContinue).Source
}
if (-not $sevenZip) { throw "7-Zip (7z.exe) was not found; the interpreter cannot be unpacked" }
& $sevenZip x -o"$unpacked" $archive | Out-Null
if ($LASTEXITCODE -ne 0) { throw "could not unpack the interpreter with $sevenZip" }
$inner = Get-ChildItem -Directory $unpacked | Select-Object -First 1
Copy-Item -Recurse $inner.FullName "$stage\ruby"
# The release does not compile anything, so the headers and static libraries
# stay out of it.
Remove-Item -Recurse -Force "$stage\ruby\include" -ErrorAction SilentlyContinue
Get-ChildItem -Recurse -Filter "*.a" "$stage\ruby\lib" -ErrorAction SilentlyContinue |
    Remove-Item -Force -ErrorAction SilentlyContinue

$stagedRuby = "$stage\ruby\bin\ruby.exe"
$apiVersion = & $stagedRuby -e 'require "rbconfig"; print RbConfig::CONFIG["ruby_version"]'
$arch = & $stagedRuby -e 'require "rbconfig"; print RbConfig::CONFIG["arch"]'
$gemHome = "$stage\ruby\lib\ruby\gems\$apiVersion"

# ---------------------------------------------------------------------------
# The GUI gems and the GTK4 DLLs they load
#
# The Ruby-GNOME gems are built from source on Windows, against the MSYS2
# toolchain of the *build* machine, and then the DLLs they need are copied in
# beside them, because the machine this is installed on has no MSYS2.
if ($SkipGui) {
    Write-Warning "Skipping the GUI gems: this build runs the command line only."
} else {
    Write-Host "==> Building the GUI gems against the build machine's toolchain"
    & ridk exec gem install gtk4 --no-document --install-dir $gemHome
    if ($LASTEXITCODE -ne 0) { throw "the GUI gems did not build" }

    # The leftovers of compiling a gem — Makefiles holding the build machine's
    # paths, object files, logs — are used by nothing at runtime.
    Get-ChildItem -Recurse -Include "Makefile", "*.o", "mkmf.log", "gem_make.out" $gemHome -ErrorAction SilentlyContinue |
        Remove-Item -Force -ErrorAction SilentlyContinue

    Write-Host "==> Staging the GTK4 libraries and typelibs"
    $ucrt = & ridk exec cygpath -w /ucrt64
    if ($LASTEXITCODE -ne 0 -or -not (Test-Path $ucrt)) {
        throw "the MSYS2 ucrt64 tree was not found; GTK4 cannot be staged"
    }
    # Every DLL the gems' extensions load, and everything those load in turn.
    #
    # A dependency is staged when MSYS2 has a library of that name, whatever
    # path ldd resolved it to. ldd runs with the build machine's PATH, which
    # has RubyInstaller's own bin on it, so a library that exists in both —
    # zlib1.dll, libffi-8.dll, libwinpthread-1.dll — resolves there and used to
    # be skipped as though it were a system library. The MSYS2 build of GTK
    # was then staged beside RubyInstaller's older copies of what it loads, and
    # on the user's machine cairo.so died with "the specified procedure could
    # not be found": the DLL was there, the export it wanted was not. Either
    # whole set works; the mixture does not.
    $wanted = [System.Collections.Generic.HashSet[string]]::new()
    $queue = [System.Collections.Generic.Queue[string]]::new()
    Get-ChildItem -Recurse -Filter "*.so" $gemHome | ForEach-Object { $queue.Enqueue($_.FullName) }
    Get-ChildItem -Filter "libgtk-4*.dll" "$ucrt\bin" | ForEach-Object { $queue.Enqueue($_.FullName) }
    while ($queue.Count -gt 0) {
        $object = $queue.Dequeue()
        $posix = (& ridk exec cygpath -u $object).Trim()
        $lines = & ridk exec ldd $posix 2>$null
        foreach ($line in $lines) {
            if ($line -notmatch '=>\s+(\S+)') { continue }
            $name = Split-Path $matches[1] -Leaf
            # Not in MSYS2: a Windows system library, which stays the host's.
            if (-not (Test-Path (Join-Path "$ucrt\bin" $name))) { continue }
            if (-not $wanted.Add($name)) { continue }
            $queue.Enqueue((Join-Path "$ucrt\bin" $name))
        }
    }
    foreach ($name in $wanted) {
        Copy-Item (Join-Path "$ucrt\bin" $name) "$stage\ruby\bin\$name" -Force
    }
    Write-Host "    $($wanted.Count) library/libraries staged"

    # What was staged is checked against what MSYS2 holds, by digest, because a
    # mixed set loads on the build machine — where the missing half is still on
    # PATH — and fails on the user's. A build that cannot be loaded there is
    # not worth shipping, so this fails the build rather than warning.
    Write-Host "==> Checking the staged library closure"
    $mixed = @()
    foreach ($name in $wanted) {
        $staged = Join-Path "$stage\ruby\bin" $name
        if (-not (Test-Path $staged)) { $mixed += "$name is missing from the package"; continue }
        $here = (Get-FileHash -Algorithm SHA256 $staged).Hash
        $there = (Get-FileHash -Algorithm SHA256 (Join-Path "$ucrt\bin" $name)).Hash
        if ($here -ne $there) { $mixed += "$name is not the library the gems were built against" }
    }
    if ($mixed.Count -gt 0) {
        throw "the staged libraries are a mixture, and the GUI would not start on a machine without MSYS2:`n  " + ($mixed -join "`n  ")
    }
    Write-Host "    $($wanted.Count) library/libraries verified"

    # GObject introspection reads the GUI's API from typelibs at runtime.
    if (Test-Path "$ucrt\lib\girepository-1.0") {
        New-Item -ItemType Directory -Force -Path "$stage\lib\girepository-1.0" | Out-Null
        Copy-Item "$ucrt\lib\girepository-1.0\*.typelib" "$stage\lib\girepository-1.0\"
    } else {
        throw "no typelibs were found; the GUI would not start from this build"
    }
    # GTK draws no icon and finds no theme without these.
    foreach ($share in @("glib-2.0\schemas", "icons\Adwaita", "icons\hicolor")) {
        if (Test-Path "$ucrt\share\$share") {
            New-Item -ItemType Directory -Force -Path "$stage\share\$share" | Out-Null
            Copy-Item -Recurse -Force "$ucrt\share\$share\*" "$stage\share\$share"
        }
    }
}

# ---------------------------------------------------------------------------
# The launchers
#
# Both set the environment the staged interpreter needs and then run it by its
# path: nothing is read from the machine's PATH, GEM_HOME or registry.
@"
@echo off
setlocal
set "HERE=%~dp0"
set "RUBYLIB=%HERE%lib;%HERE%ruby\lib\ruby\$apiVersion;%HERE%ruby\lib\ruby\$apiVersion\$arch"
set "RBBIOLAB_NATIVE_LIB=%HERE%lib\rbbiolab_native.dll"
set "GEM_HOME=%HERE%ruby\lib\ruby\gems\$apiVersion"
set "GEM_PATH=%GEM_HOME%"
set "GI_TYPELIB_PATH=%HERE%lib\girepository-1.0"
set "XDG_DATA_DIRS=%HERE%share"
set "PATH=%HERE%ruby\bin;%PATH%"
"%HERE%ruby\bin\ruby.exe" "%HERE%bin\rbbiolab" %*
"@ | Set-Content -Encoding ascii "$stage\rbbiolab.cmd"

# rubyw.exe opens no console window, which is what a shortcut should run.
@"
@echo off
setlocal
set "HERE=%~dp0"
set "RUBYLIB=%HERE%lib;%HERE%ruby\lib\ruby\$apiVersion;%HERE%ruby\lib\ruby\$apiVersion\$arch"
set "RBBIOLAB_NATIVE_LIB=%HERE%lib\rbbiolab_native.dll"
set "GEM_HOME=%HERE%ruby\lib\ruby\gems\$apiVersion"
set "GEM_PATH=%GEM_HOME%"
set "GI_TYPELIB_PATH=%HERE%lib\girepository-1.0"
set "XDG_DATA_DIRS=%HERE%share"
set "PATH=%HERE%ruby\bin;%PATH%"
start "" "%HERE%ruby\bin\rubyw.exe" "%HERE%bin\rbbiolab" gui
"@ | Set-Content -Encoding ascii "$stage\rbbiolab-gui.cmd"

# ---------------------------------------------------------------------------
# One timestamp, one manifest
$epoch = $env:SOURCE_DATE_EPOCH
if (-not $epoch) {
    $epoch = (& git -C $root log -1 --pretty=%ct 2>$null)
}
if (-not $epoch) { $epoch = 1735689600 }
$stamp = [DateTimeOffset]::FromUnixTimeSeconds([int64]$epoch).UtcDateTime

Write-Host "==> Making the staged tree reproducible (SOURCE_DATE_EPOCH=$epoch)"
Get-ChildItem -Recurse -Force $stage | ForEach-Object {
    $_.CreationTimeUtc = $stamp
    $_.LastWriteTimeUtc = $stamp
    $_.LastAccessTimeUtc = $stamp
}

Write-Host "==> Recording SHA256SUMS of the staged tree"
$manifest = Join-Path $stage "SHA256SUMS"
Get-ChildItem -Recurse -File $stage |
    Where-Object { $_.Name -ne "SHA256SUMS" } |
    Sort-Object FullName |
    ForEach-Object {
        $digest = (Get-FileHash -Algorithm SHA256 $_.FullName).Hash.ToLower()
        $relative = $_.FullName.Substring($stage.Length + 1).Replace("\", "/")
        "$digest  ./$relative"
    } | Set-Content -Encoding ascii $manifest
(Get-Item $manifest).LastWriteTimeUtc = $stamp
Write-Host "    $((Get-Content $manifest).Count) file(s) recorded"

# ---------------------------------------------------------------------------
# The installer
# A plain path, not a command object: `& $command.FullName` on what
# Get-Command returns is $null — a CommandInfo has Source, not FullName — and
# PowerShell then says only that "the expression after '&' ... produced an
# object that was not valid", which is what stopped release run #5.
$iscc = (Get-Command ISCC.exe -CommandType Application -ErrorAction SilentlyContinue).Source
if (-not $iscc) {
    $iscc = @(
        "${env:ProgramFiles(x86)}\Inno Setup 6\ISCC.exe",
        "$env:ProgramFiles\Inno Setup 6\ISCC.exe",
        "${env:ProgramFiles(x86)}\Inno Setup 5\ISCC.exe"
    ) | Where-Object { Test-Path $_ } | Select-Object -First 1
}
$installer = $null
if ($iscc) {
    Write-Host "==> Building the installer with $iscc"
    & $iscc "/DAppVersion=$version" "/DStageDir=$((Resolve-Path $stage).Path)" `
        "/O$((Resolve-Path $OutputDirectory).Path)" "$root\packaging\windows\installer.iss"
    if ($LASTEXITCODE -ne 0) { throw "the installer did not build" }
    $installer = Join-Path (Resolve-Path $OutputDirectory) "RbBioLabAI-$version-x64-setup.exe"
    if (-not (Test-Path $installer)) {
        $produced = (Get-ChildItem $OutputDirectory | ForEach-Object { $_.Name }) -join ", "
        throw "the installer was expected at $installer; the output directory holds: $produced"
    }
} else {
    Write-Warning "Inno Setup (ISCC.exe) is not installed; no installer was built. The staged folder at $stage is complete and runs with rbbiolab.cmd."
}

# ---------------------------------------------------------------------------
# Signing
$signable = @($installer) | Where-Object { $_ -and (Test-Path $_) }
if ($env:RBBIOLAB_SIGNING_CERT -and $signable) {
    Write-Host "==> Signing with signtool"
    $arguments = @("sign", "/fd", "SHA256", "/tr", "http://timestamp.digicert.com", "/td", "SHA256")
    if (Test-Path $env:RBBIOLAB_SIGNING_CERT) {
        $arguments += @("/f", $env:RBBIOLAB_SIGNING_CERT)
        if ($env:RBBIOLAB_SIGNING_PASSWORD) { $arguments += @("/p", $env:RBBIOLAB_SIGNING_PASSWORD) }
    } else {
        $arguments += @("/sha1", $env:RBBIOLAB_SIGNING_CERT)
    }
    foreach ($file in $signable) {
        & signtool @arguments $file
        if ($LASTEXITCODE -ne 0) { throw "signtool failed on $file" }
    }
} elseif (-not $signable) {
    Write-Warning "Nothing to sign: no installer was produced."
} else {
    Write-Warning "UNSIGNED. Set RBBIOLAB_SIGNING_CERT to a certificate thumbprint or .pfx path to sign this build; unsigned, Windows SmartScreen will warn the people who download it."
}

Write-Host "==> Wrote $stage"
if ($installer -and (Test-Path $installer)) { Write-Host "==> Wrote $installer" }
