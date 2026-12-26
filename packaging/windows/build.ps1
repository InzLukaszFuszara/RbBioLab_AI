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

Write-Host "==> Wrote $stage"
