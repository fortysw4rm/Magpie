#Requires -Version 5.1
# Stages the x64 SDKs for the official v0.7.2-experimental feature set.
# Headers and import libraries come from public NVIDIA, AMD, and Intel repositories.
# Runtime DLLs and license files are copied from the public Magpie experimental
# package and checked against the hashes this repository already pins.
$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path $PSScriptRoot -Parent
$dep = [IO.Path]::GetFullPath((Join-Path (Split-Path $repoRoot -Parent) 'dependencies'))
$env:GIT_TERMINAL_PROMPT = '0'
& (Join-Path $PSScriptRoot 'Fetch-NvidiaVfxBuildInputs.ps1')

$zip = [IO.Path]::GetFullPath((Join-Path $dep 'NVIDIA-VFX-SDK-1.3.0.0-windows-x64\v0.7.2-experimental-Magpie-Experimental-x64.zip'))
if (!(Test-Path -LiteralPath $zip)) { throw "Official package was not staged: $zip" }
Add-Type -AssemblyName System.IO.Compression.FileSystem
$archive = [IO.Compression.ZipFile]::OpenRead($zip)
try {
    function Copy-Official([string]$Name, [string]$Destination, [string]$ExpectedSha256) {
        if ((Test-Path -LiteralPath $Destination) -and
            ((Get-FileHash -LiteralPath $Destination -Algorithm SHA256).Hash -eq $ExpectedSha256)) { return }
        $entry = $archive.GetEntry("Magpie-Experimental-x64/$Name")
        if ($null -eq $entry) { throw "Official package is missing $Name" }
        New-Item -ItemType Directory -Path (Split-Path $Destination -Parent) -Force | Out-Null
        $temporary = "$Destination.download"
        $inputStream = $entry.Open()
        try {
            $outputStream = [IO.File]::Create($temporary)
            try { $inputStream.CopyTo($outputStream) } finally { $outputStream.Dispose() }
        } finally { $inputStream.Dispose() }
        $hash = (Get-FileHash -LiteralPath $temporary -Algorithm SHA256).Hash
        if ($ExpectedSha256 -and $hash -ne $ExpectedSha256) {
            throw "Official package hash mismatch: $Name is $hash"
        }
        Move-Item -LiteralPath $temporary -Destination $Destination -Force
    }
    function Assert-Ascii([string]$RelativeDll, [string[]]$Needles) {
        $entry = $archive.GetEntry("Magpie-Experimental-x64/$RelativeDll")
        if ($null -eq $entry) { throw "Official package is missing $RelativeDll" }
        $stream = $entry.Open()
        try {
            $buffer = New-Object byte[] $entry.Length
            $read = 0
            while ($read -lt $buffer.Length) {
                $n = $stream.Read($buffer, $read, $buffer.Length - $read)
                if ($n -le 0) { break }
                $read += $n
            }
        } finally { $stream.Dispose() }
        $text = [Text.Encoding]::ASCII.GetString($buffer)
        foreach ($needle in $Needles) {
            if (!$text.Contains($needle)) { throw "$RelativeDll does not contain selector '$needle'" }
        }
    }

    Assert-Ascii 'nvVFXVideoFrameGeneration.dll' @(
        'VideoFrameGeneration', 'Mode', 'FrameMultiplier', 'FrameIndex', 'ShotChange',
        'AutomaticShotChangeDetectionEnabled', 'Timestep', 'InputWidth', 'InputHeight')
    Assert-Ascii 'nvVFXTrueHDR.dll' @(
        'TrueHDR', 'Contrast', 'Saturation', 'MiddleGray', 'Luminance', 'DebandingOff')
    Assert-Ascii 'nvVFXVideoSuperRes.dll' @('ImageEncodingMode', 'QualityLevel')
    Assert-Ascii 'NVCVImage.dll' @('RGB10A2', 'NvCVImage_PixelFormat13', 'NvCVImage_ComponentType11')

    function Get-Sparse([string]$Url, [string]$Destination, [string]$Branch, [string[]]$Paths, [string]$Ready) {
        if (Test-Path -LiteralPath $Ready) { return }
        if (Test-Path -LiteralPath $Destination) { Remove-Item -LiteralPath $Destination -Recurse -Force }
        & git clone --depth 1 --filter=blob:none --sparse --branch $Branch $Url $Destination
        if ($LASTEXITCODE -ne 0) { throw "git clone failed: $Url" }
        Push-Location $Destination
        try {
            & git sparse-checkout set @Paths
            if ($LASTEXITCODE -ne 0) { throw "sparse-checkout failed: $Url" }
        } finally { Pop-Location }
    }

    $dlss = Join-Path $dep 'DLSS'
    Get-Sparse 'https://github.com/NVIDIA/DLSS.git' $dlss 'main' @(
        'include', 'lib/Windows_x86_64/x64') (Join-Path $dlss 'include\nvsdk_ngx.h')
    Copy-Official 'nvngx_dlss.dll' (Join-Path $dlss 'lib\Windows_x86_64\rel\nvngx_dlss.dll') `
        'BE6E434A94CA32499515EB62CA0E6C274526055D568D0426E4C652DCDFB6EE6E'
    Copy-Official 'NVIDIA-DLSS-LICENSE.txt' (Join-Path $dlss 'LICENSE.txt') ''
    Copy-Official 'nvngx_dlssnr.dll' (Join-Path $dep 'dlssnr-runtime\nvngx_dlssnr.dll') `
        'A8A237A967469C455A84654932B513AB656FBAA1E0C44504B1E1BF0890F902B8'

    & (Join-Path $PSScriptRoot 'Fetch-NvapiHeaders.ps1') -OutputDirectory (Join-Path $dep 'nvapi-sdk')

    $dlssg = Join-Path $dep 'dlssg-sm86'
    foreach ($name in @(
        'version.dll', 'native.ini', 'forward.ini', 'THIRD_PARTY_NOTICES.txt', 'LICENSE.md',
        'dlssg_sm86/backend/sm86_backend.dll', 'dlssg_sm86/kernels/fg_kernels.dll',
        'dlssg_sm86/runtime/nvngx_dlssg.dll')) {
        Copy-Official "runtimes/dlssg_sm86/$name" (Join-Path $dlssg ($name -replace '/','\')) ''
    }
    . (Join-Path $PSScriptRoot 'DlssgSm86Package.ps1')
    $null = Assert-DlssgSm86Files $dlssg

    $fsr3 = Join-Path $dep 'FSR-SDK-v2.3.0'
    Get-Sparse 'https://github.com/GPUOpen-LibrariesAndSDKs/FidelityFX-SDK.git' $fsr3 'v2.3.0' @(
        'Kits/FidelityFX') (Join-Path $fsr3 'Kits\FidelityFX\framegeneration\include\ffx_framegeneration.h')
    Copy-Official 'amd_fidelityfx_loader_dx12.dll' (Join-Path $fsr3 'Kits\FidelityFX\signedbin\amd_fidelityfx_loader_dx12.dll') `
        'E2D85AA05A9BD9ED8B38935FDF5199372CCA6F74C12015143BB6F945EE1608AA'
    Copy-Official 'amd_fidelityfx_framegeneration_dx12.dll' (Join-Path $fsr3 'Kits\FidelityFX\signedbin\amd_fidelityfx_framegeneration_dx12.dll') `
        '02297BEEDD285E822D3A64F314CF00FAF378DCEC0EDC47FF0C4DD71B3A8C2F18'
    Copy-Official 'amd_fidelityfx_upscaler_dx12.dll' (Join-Path $fsr3 'Kits\FidelityFX\signedbin\amd_fidelityfx_upscaler_dx12.dll') `
        'D0DCCCC74A43C44BA435B7A369B456E0970D8A4464E4BD683119B374F2C9FB46'
    Copy-Official 'AMD-FSR-SDK-THIRD-PARTY.md' (Join-Path $fsr3 '3rdpartynotice.md') ''
    Copy-Official 'AMD-FSR-SDK-LICENSE.md' (Join-Path $fsr3 'Kits\FidelityFX\docs\license.md') ''

    $fsr2 = Join-Path $dep 'FSR2-DX11-source'
    Get-Sparse 'https://github.com/GPUOpen-Effects/FidelityFX-FSR2.git' $fsr2 'v2.2.1' @('src/ffx-fsr2-api') `
        (Join-Path $fsr2 'src\ffx-fsr2-api\ffx_fsr2.h')
    $dx11Header = Join-Path $fsr2 'src\ffx-fsr2-api\dx11\ffx_fsr2_dx11.h'
    if (!(Test-Path -LiteralPath $dx11Header)) {
        New-Item -ItemType Directory -Path (Split-Path $dx11Header -Parent) -Force | Out-Null
        & curl.exe -fsSL --retry 5 --retry-all-errors -L -o $dx11Header `
            'https://raw.githubusercontent.com/optiscaler/OptiScaler/fb62d2fa78c44fc62859586aa9c4e5860b3f93e0/OptiScaler/include/fsr2/dx11/ffx_fsr2_dx11.h'
        if ($LASTEXITCODE -ne 0) { throw 'FSR2 DX11 header download failed' }
    }
    Copy-Official 'ffx_fsr2_api_x64.dll' (Join-Path $fsr2 'bin\ffx_fsr2_api_x64.dll') `
        '827BB549D03B140FB696F58D458559782FEA0B6E326511CB1081976D1D767E1E'
    Copy-Official 'ffx_fsr2_api_dx11_x64.dll' (Join-Path $fsr2 'bin\ffx_fsr2_api_dx11_x64.dll') `
        '9B303A6F631E523968643E5A091726424158F9F2458CFFA88F86F6428906C0F6'
    Copy-Official 'AMD-FSR2-DX11-LICENSE.txt' (Join-Path $fsr2 'LICENSE.txt') ''

    $xessZip = Join-Path $dep 'XeSS_SDK_3.0.1.zip'
    $xess = Join-Path $dep 'XeSS-SDK-3.0.1'
    if (!(Test-Path -LiteralPath (Join-Path $xess 'inc\xess\xess.h'))) {
        if (!(Test-Path -LiteralPath $xessZip)) {
            & curl.exe -fsSL --retry 5 --retry-all-errors -L -o $xessZip `
                'https://github.com/intel/xess/releases/download/v3.0.1/XeSS_SDK_3.0.1.zip'
            if ($LASTEXITCODE -ne 0) { throw 'XeSS SDK download failed' }
        }
        $xessExtract = Join-Path $dep 'XeSS-SDK-3.0.1.extract'
        if (Test-Path -LiteralPath $xessExtract) { Remove-Item -LiteralPath $xessExtract -Recurse -Force }
        Expand-Archive -LiteralPath $xessZip -DestinationPath $xessExtract -Force
        $header = Get-ChildItem -LiteralPath $xessExtract -Recurse -Filter 'xess.h' |
            Where-Object { $_.FullName -match '[\\/]xess[\\/]xess\.h$' } | Select-Object -First 1
        if ($null -eq $header) { throw 'XeSS SDK archive has no inc/xess/xess.h' }
        $sdkRoot = $header.Directory.Parent.Parent.FullName
        if (Test-Path -LiteralPath $xess) { Remove-Item -LiteralPath $xess -Recurse -Force }
        if ($sdkRoot -eq $xessExtract) {
            Move-Item -LiteralPath $xessExtract -Destination $xess
        } else {
            Move-Item -LiteralPath $sdkRoot -Destination $xess
        }
    }
    foreach ($lib in @('libxess.lib', 'libxess_fg.lib', 'libxell.lib')) {
        if (!(Test-Path -LiteralPath (Join-Path $xess "lib\$lib"))) { throw "XeSS SDK is missing lib\$lib" }
    }
    Copy-Official 'libxess.dll' (Join-Path $xess 'bin\libxess.dll') `
        '251659DD84A3E84DE67C886A4186E01F3ECA49B00641906FE38BB6B807E5D5B7'
    Copy-Official 'libxess_fg.dll' (Join-Path $xess 'bin\libxess_fg.dll') `
        'EC5E0C65E075570C6EDE72618BB666D0BE0C2E10B2EA9762C0FE8CB8E375AB27'
    Copy-Official 'libxell.dll' (Join-Path $xess 'bin\libxell.dll') `
        '61AEEAB7FDCFB6D1742F86C14C68C663D759607D01A6132645C857291EAEBB86'
    Copy-Official 'INTEL-XESS-LICENSE.txt' (Join-Path $xess 'LICENSE.txt') ''
    Copy-Official 'INTEL-XESS-THIRD-PARTY.txt' (Join-Path $xess 'third-party-programs.txt') ''

    $optical = Join-Path $dep 'NVIDIAOpticalFlowSDK'
    $opticalReady = Join-Path $optical 'nvOpticalFlowD3D12.h'
    if (!(Test-Path -LiteralPath $opticalReady)) {
        $opticalClone = Join-Path $dep 'dxvk-nvapi-of'
        Get-Sparse 'https://github.com/jp7677/dxvk-nvapi.git' $opticalClone 'master' @('inc/nvofapi') `
            (Join-Path $opticalClone 'inc\nvofapi\nvOpticalFlowD3D12.h')
        New-Item -ItemType Directory -Path $optical -Force | Out-Null
        Copy-Item (Join-Path $opticalClone 'inc\nvofapi\nvOpticalFlow*.h') -Destination $optical
    }

    $amdRuntime = [IO.Path]::GetFullPath((Join-Path $dep 'dlssnr-amd-runtime'))
    $amdPrefix = 'Magpie-Experimental-x64/dlssnr-amd/'
    $amdRoot = $amdRuntime.TrimEnd('\') + '\'
    foreach ($entry in $archive.Entries) {
        if (!$entry.FullName.StartsWith($amdPrefix) -or $entry.FullName.EndsWith('/')) { continue }
        $relative = $entry.FullName.Substring($amdPrefix.Length).Replace('/', '\')
        if ($relative.Contains('..')) { throw "Unexpected AMD runtime path: $($entry.FullName)" }
        $destination = [IO.Path]::GetFullPath((Join-Path $amdRuntime $relative))
        if (!$destination.StartsWith($amdRoot, [StringComparison]::OrdinalIgnoreCase)) {
            throw "AMD runtime path escaped the destination: $($entry.FullName)"
        }
        New-Item -ItemType Directory -Path (Split-Path $destination -Parent) -Force | Out-Null
        $inputStream = $entry.Open()
        try {
            $outputStream = [IO.File]::Create($destination)
            try { $inputStream.CopyTo($outputStream) } finally { $outputStream.Dispose() }
        } finally { $inputStream.Dispose() }
    }
    foreach ($required in @(
        'dlssnr_core.dll', 'dlssnr_extract_model.exe', 'LICENSE-DLSSNR-AMD.txt',
        'shaders\shader-constants.txt', 'aco\rdna4\shell-aliases.txt', 'aco\rdna3\shell-aliases.txt')) {
        if (!(Test-Path -LiteralPath (Join-Path $amdRuntime $required) -PathType Leaf)) {
            throw "Official package is missing dlssnr-amd\$required"
        }
    }

    $frayxel = Join-Path $dep 'frayxel-fg-runtime'
    Copy-Official 'frayxel_gpu.dll' (Join-Path $frayxel 'frayxel_gpu.dll') `
        'B94F3DACC6081A7702DE9B7ACDB299A7154094899E7B0A6461B199434CB59DE2'
    Copy-Official 'LICENSE-FRAYXEL.txt' (Join-Path $frayxel 'LICENSE-FRAYXEL.txt') `
        '0BCC5B82F1AFF5C8B380F990A13A3390D46C4EBDF8DC8756AB421E2F4A76148B'
    $frayxelCommit = 'c521d94e5938d9e748e6fac88414f76c2985f93e'
    $frayxelHeaders = @{
        'frayxel.h' = '2EDA762EE7E7B61024376DB60736501885AA86194607820E9386DA014B27B099'
        'frayxel_rt.h' = 'C2628124AD9BF96FA99D6DD0A77EE573507AA71C72A725BFB9B277FC6FD5ACFE'
        'frayxel_rt_d3d11.h' = '9F035323A8A2C9EC5EA9AE397C415AE68D12601540B529A5A9C1CFDED9D431B6'
    }
    foreach ($name in $frayxelHeaders.Keys) {
        $destination = Join-Path $frayxel "include\$name"
        $expected = $frayxelHeaders[$name]
        if ((Test-Path -LiteralPath $destination) -and
            ((Get-FileHash -LiteralPath $destination -Algorithm SHA256).Hash -eq $expected)) { continue }
        New-Item -ItemType Directory -Path (Split-Path $destination -Parent) -Force | Out-Null
        $temporary = "$destination.download"
        & curl.exe -fsSL --retry 5 --retry-all-errors -L -o $temporary `
            "https://raw.githubusercontent.com/shiquc/Frayxel-Frame-Generation/$frayxelCommit/native/$name"
        if ($LASTEXITCODE -ne 0) { throw "Frayxel header download failed: $name" }
        $hash = (Get-FileHash -LiteralPath $temporary -Algorithm SHA256).Hash
        if ($hash -ne $expected) { throw "Frayxel header hash mismatch: $name is $hash" }
        Move-Item -LiteralPath $temporary -Destination $destination -Force
    }

    $laminar = Join-Path $dep 'laminar'
    Get-Sparse 'https://github.com/SAOG0721/Laminar.git' $laminar 'v0.5.0' @(
        'include', 'src', 'shaders') (Join-Path $laminar 'include\laminar\laminar_engine.h')
} finally { $archive.Dispose() }

Write-Output "Experimental x64 SDK inputs ready: $dep"
