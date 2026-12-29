# SPDX-License-Identifier: GPL-3.0-or-later
#
# Builds the Windows x86_64 release of RbBioLab AI with the MSVC toolchain.
#
# Produces a self-contained folder and an rbbiolab.exe launcher: the Ruby
# runtime, the application, the Rust native DLL built with
# x86_64-pc-windows-msvc, and the GTK4 and Vulkan loader DLLs. Reference
# datasets are never bundled; they are fetched into the user's cache at runtime
# under their own licences (see THIRD_PARTY_LICENSES.md).
#
# Requirements: Visual Studio Build Tools (MSVC), Rust with the
# x86_64-pc-windows-msvc target, RubyInstaller with DevKit, and Ocra or Exerb
# for the launcher.
#
# The build is reproducible in the same way as the Linux one: every staged
# file is given one timestamp, taken from SOURCE_DATE_EPOCH or the commit being
# built, and SHA256SUMS records the digest of everything staged, so two builds
# of the same commit can be compared file by file.
#
# Signing is a separate, explicit step. Set RBBIOLAB_SIGNING_CERT to a
# certificate thumbprint (or a .pfx path with RBBIOLAB_SIGNING_PASSWORD) and
# the script Authenticode-signs the launcher with signtool. Without it the
# build says plainly that the artifact is unsigned, which on Windows means
# SmartScreen will warn the people who download it.
#
#   pwsh packaging\windows\build.ps1 -OutputDirectory pkg

[CmdletBinding()]
param(
    [string]$OutputDirectory = "pkg",
    [string]$Target = "x86_64-pc-windows-msvc"
)

$ErrorActionPreference = "Stop"
$root = Resolve-Path (Join-Path $PSScriptRoot "..\..")
$version = & ruby -I"$root\lib" -e 'require "rbbiolab/version"; print RbBioLab::VERSION'
$stage = Join-Path $OutputDirectory "RbBioLabAI-$version-win64"

Write-Host "==> Building RbBioLab AI $version for $Target"

if (Test-Path $stage) { Remove-Item -Recurse -Force $stage }
New-Item -ItemType Directory -Force -Path "$stage\lib", "$stage\licenses" | Out-Null

Write-Host "==> Building the native extension with MSVC"
& cargo build --release --target $Target --manifest-path "$root\native\rbbiolab_native\Cargo.toml"
if ($LASTEXITCODE -ne 0) { throw "cargo build failed" }

Write-Host "==> Staging the application"
Copy-Item -Recurse "$root\lib\*" "$stage\lib"
Copy-Item -Recurse "$root\examples" "$stage\examples"
Copy-Item "$root\bin\rbbiolab" "$stage\rbbiolab.rb"
Copy-Item "$root\native\rbbiolab_native\target\$Target\release\rbbiolab_native.dll" "$stage\lib"
Copy-Item "$root\LICENSE", "$root\LICENSES\CC-BY-SA-4.0.txt", "$root\THIRD_PARTY_LICENSES.md" "$stage\licenses"

Write-Host "==> Building the launcher"
if (Get-Command ocra -ErrorAction SilentlyContinue) {
    Push-Location $stage
    & ocra --no-autoload --output "rbbiolab.exe" "rbbiolab.rb" "lib\**\*" "lib\rbbiolab_native.dll"
    Pop-Location
} else {
    Write-Warning "ocra is not installed; the staged folder is at $stage and rbbiolab.rb runs with ruby"
}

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

$launcher = Join-Path $stage "rbbiolab.exe"
if ($env:RBBIOLAB_SIGNING_CERT -and (Test-Path $launcher)) {
    Write-Host "==> Signing the launcher with signtool"
    $arguments = @("sign", "/fd", "SHA256", "/tr", "http://timestamp.digicert.com", "/td", "SHA256")
    if (Test-Path $env:RBBIOLAB_SIGNING_CERT) {
        $arguments += @("/f", $env:RBBIOLAB_SIGNING_CERT)
        if ($env:RBBIOLAB_SIGNING_PASSWORD) { $arguments += @("/p", $env:RBBIOLAB_SIGNING_PASSWORD) }
    } else {
        $arguments += @("/sha1", $env:RBBIOLAB_SIGNING_CERT)
    }
    & signtool @arguments $launcher
    if ($LASTEXITCODE -ne 0) { throw "signtool failed" }
} else {
    Write-Warning "UNSIGNED. Set RBBIOLAB_SIGNING_CERT to a certificate thumbprint or .pfx path to sign this build; unsigned, Windows SmartScreen will warn the people who download it."
}

Write-Host "==> Wrote $stage"
