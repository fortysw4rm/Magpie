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
    'docs\experimental\effects\FRAYXELFG.md' = 'FRAYXELFG.md'
    'LICENSE' = 'LICENSE-Magpie.txt'
    'docs\experimental\testing\PARAMETER-INPUT.md' = 'PARAMETER-INPUT.md'
    'docs\README-EXPERIMENTAL-RELEASE.txt' = 'README-Experimental.txt'
    'docs\RELEASE_NOTES_v0.7.2-experimental.md' = 'RELEASE-NOTES.md'
    'docs\THIRD_PARTY_AND_REDISTRIBUTION.md' = 'THIRD-PARTY-NOTICES.md'
    'docs\experimental\design\XESSFG-COMPATIBILITY-NOTICE.md' = 'XESSFG-COMPATIBILITY-NOTICE.md'
    'docs\experimental\effects\XESSFG.md' = 'XESSFG.md'
}
foreach ($source in $copies.Keys) {
    Copy-Item -LiteralPath (Join-Path $root $source) -Destination (Join-Path $package $copies[$source]) -Force
}
Get-ChildItem -LiteralPath $package -File | Where-Object { $_.Extension -in '.exp', '.lib', '.pdb', '.map' } |
    Remove-Item -Force
$version = (Get-Content -LiteralPath (Join-Path $root 'version.json') -Raw | ConvertFrom-Json).version
$commit = (& git -C $root rev-parse HEAD).Trim()
$files = @(Get-ChildItem -LiteralPath $package -Recurse -File | ForEach-Object {
    [ordered]@{
        path = $_.FullName.Substring($package.Length).TrimStart('\','/').Replace('\','/')
        bytes = $_.Length
        sha256 = (Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash.ToLower()
    }
} | Sort-Object { $_.path })
$manifest = [ordered]@{
    schemaVersion = 1
    package = 'Magpie-Experimental-x64'
    version = $version
    commit = $commit
    configuration = 'Release'
    platform = 'x64'
    featureOptions = [ordered]@{
        EnableDLSSZeroMV = $true
        EnableDLSSSR = $true
        EnableDLSSFrameGeneration = $true
        EnableDLSSNR = $true
        EnableNvidiaOpticalFlow = $true
        EnableFSR2ZeroMV = $true
        EnableFSR3ZeroMV = $true
        EnableFSR3FrameGeneration = $true
        EnableAmdOpticalFlow = $true
        EnableLaminarOpticalFlow = $true
        EnableXeSSZeroMV = $true
        EnableXeSSFrameGeneration = $true
        EnableFrayxelFG = $true
        EnableRTXVideoDenoise = $true
        EnableNvidiaVfx = $true
        EnableNvidiaVfxAsync = $true
        EnableNvidiaVfxCudaHandoff = $true
        NvidiaVfxRuntimeLayout = 'Minimal'
    }
    files = $files
}
$manifest | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath (Join-Path $package 'build-manifest.json') -Encoding utf8
Write-Output "Experimental package docs staged: $package"
