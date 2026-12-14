#Requires -Version 5.1
param([Parameter(Mandatory)][string]$PackageDirectory)
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$package = [IO.Path]::GetFullPath($PackageDirectory)
$copies = @{
    'docs\experimental\effects\DLSSNR-MULTIPASS.md' = 'DLSSNR-MULTIPASS.md'
    'docs\DLSSNR-TROUBLESHOOTING.md' = 'DLSSNR-TROUBLESHOOTING.md'
    'docs\FRAME_SYNC_GUIDE.md' = 'FRAME_SYNC_GUIDE.md'
    'docs\experimental\effects\FSR3FG.md' = 'FSR3FG-README.md'
    'LICENSE' = 'LICENSE-Magpie.txt'
    'docs\experimental\testing\PARAMETER-INPUT.md' = 'PARAMETER-INPUT.md'
    'docs\README-EXPERIMENTAL-RELEASE.txt' = 'README-Experimental.txt'
    'docs\RELEASE_NOTES_v0.7.1-experimental.md' = 'RELEASE-NOTES.md'
    'docs\THIRD_PARTY_AND_REDISTRIBUTION.md' = 'THIRD-PARTY-NOTICES.md'
    'docs\experimental\design\XESSFG-COMPATIBILITY-NOTICE.md' = 'XESSFG-COMPATIBILITY-NOTICE.md'
    'docs\experimental\effects\XESSFG.md' = 'XESSFG.md'
}
foreach ($source in $copies.Keys) {
    Copy-Item -LiteralPath (Join-Path $root $source) -Destination (Join-Path $package $copies[$source]) -Force
}
Get-ChildItem -LiteralPath $package -File | Where-Object { $_.Extension -in '.exp', '.lib', '.pdb', '.map' } |
    Remove-Item -Force
Write-Output "Experimental package docs staged: $package"
