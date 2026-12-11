# Build an x64 MSI from a tree windows/build.sh already installed.
# This script does not compile MAX, SUE, or NST and does not copy the
# CAD sources. Point -Stage at the mmi directory (the one that contains
# bin, lib, and max).
#
#   powershell -File packaging\windows\build-msi.ps1 -Stage D:\mmi-prefix\mmi -Out D:\MicroMagic-x64.msi
#
# Requires WiX Toolset 4 or newer (`dotnet tool install --global wix`).

param(
    [Parameter(Mandatory = $true)]
    [string]$Stage,
    [string]$Out = ""
)

$ErrorActionPreference = "Stop"

if (-not (Test-Path -LiteralPath $Stage -PathType Container)) {
    Write-Error "Stage directory not found: $Stage`nBuild it elsewhere with: bash windows/build.sh DEST`nThen pass DEST\mmi as -Stage. This script does not compile."
}

$bin = Join-Path $Stage "bin"
foreach ($name in @("max.exe", "sue.exe", "nst.exe", "max.cmd", "sue.cmd", "nst.cmd")) {
    $path = Join-Path $bin $name
    if (-not (Test-Path -LiteralPath $path)) {
        Write-Error "Stage is missing $path. Run windows/build.sh and pass the mmi directory it created."
    }
}

$wix = Get-Command wix -ErrorAction SilentlyContinue
if (-not $wix) {
    Write-Error "The WiX 4 'wix' command is not on PATH."
}

if (-not $Out) {
    $Out = Join-Path (Get-Location) "MicroMagic-x64.msi"
}
$Out = [System.IO.Path]::GetFullPath($Out)
$stageFull = (Resolve-Path -LiteralPath $Stage).Path
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$package = Join-Path $here "Package.wxs"
$harvest = Join-Path $env:TEMP ("mmi-heat-" + [guid]::NewGuid().ToString("N") + ".wxs")

Write-Host "Harvesting $stageFull"
& wix extension add -g WixToolset.Heat.wixext | Out-Null
& wix extension add -g WixToolset.UI.wixext | Out-Null
& wix heat dir $stageFull -cg MmiFiles -dr INSTALLFOLDER -scom -sreg -srd -ag -var var.SourceDir -o $harvest
if ($LASTEXITCODE -ne 0) {
    Write-Error "wix heat failed ($LASTEXITCODE)"
}

Write-Host "Linking $Out"
New-Item -ItemType Directory -Force -Path (Split-Path -Parent $Out) | Out-Null
& wix build $package $harvest -ext WixToolset.UI.wixext -arch x64 -d SourceDir=$stageFull -o $Out
$code = $LASTEXITCODE
Remove-Item -LiteralPath $harvest -ErrorAction SilentlyContinue
if ($code -ne 0) {
    Write-Error "wix build failed ($code)"
}
Write-Host "Wrote $Out"
