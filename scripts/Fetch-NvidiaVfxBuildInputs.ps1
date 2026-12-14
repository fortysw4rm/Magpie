#Requires -Version 5.1
# Stages the files an EnableNvidiaVfx=true x64 build compiles and packages.
# Headers and the LoadLibrary proxies come from the public Maxine-VFX-SDK
# commit (0.7.6). SDK 1.3.0 feature headers are not in that repo; this script
# writes the selector names the 1.3.0 DLLs and the public VFX 1.3 guide use.
# The runtime DLLs and license files are the ones already redistributed in the
# public Magpie v0.7.1-experimental package, checked against NvidiaVfxRuntime.props.
$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path $PSScriptRoot -Parent
$sdk = Join-Path (Split-Path $repoRoot -Parent) 'dependencies\NVIDIA-VFX-SDK-1.3.0.0-windows-x64\core\VideoFX'
$sdk = [IO.Path]::GetFullPath($sdk)
$headerCommit = 'f12bd18929e9065cff4f24cb93ac5f4202dc1c4a'
$headerBase = "https://raw.githubusercontent.com/NVIDIA-Maxine/Maxine-VFX-SDK/$headerCommit"
$releaseUrl = 'https://github.com/SAOG0721/Magpie/releases/download/v0.7.1-experimental/Magpie-Experimental-x64.zip'
$releaseSha256 = 'A043AB5AF2629F0F87E7DCF69492789B2AF63A4F4881B70F1EA5AD634E6A306C'
$utf8 = New-Object System.Text.UTF8Encoding $false

function New-Directory([string]$Path) {
    if (!(Test-Path -LiteralPath $Path)) {
        New-Item -ItemType Directory -Path $Path | Out-Null
    }
}

function Save-Url([string]$Url, [string]$Destination, [string]$ExpectedSha256) {
    New-Directory (Split-Path $Destination -Parent)
    if ((Test-Path -LiteralPath $Destination) -and ((Get-FileHash -LiteralPath $Destination -Algorithm SHA256).Hash -eq $ExpectedSha256)) {
        return
    }
    $temporary = "$Destination.download"
    & curl.exe -fsSL --retry 5 --retry-all-errors -L -o $temporary $Url
    if ($LASTEXITCODE -ne 0) { throw "Download failed: $Url" }
    $hash = (Get-FileHash -LiteralPath $temporary -Algorithm SHA256).Hash
    if ($hash -ne $ExpectedSha256) { throw "Checksum mismatch for $Url : $hash" }
    Move-Item -LiteralPath $temporary -Destination $Destination -Force
}

function Write-Text([string]$Path, [string]$Text) {
    New-Directory (Split-Path $Path -Parent)
    [IO.File]::WriteAllText($Path, $Text.Replace("`r`n", "`n"), $utf8)
}

$publicFiles = @{
    'nvvfx/include/nvCVImage.h' = 'EE3049816378CA612AD1B26044B7EAA202340D8C881C9ED5DDE46050229650DE'
    'nvvfx/include/nvCVStatus.h' = '3CA630F750F87AAC6775ABCEEB1E9854D20341F7D03CF866F9E932AF14D91197'
    'nvvfx/include/nvTransferD3D.h' = '9EBC84E07FA1465BBC1190C39FA70B01F04030533435CA5EF110C8465238081D'
    'nvvfx/include/nvTransferD3D11.h' = '117AC2F832BE4329728E55D910EDB94E5941C90D36716B5F4137CA6014643E3C'
    'nvvfx/include/nvVideoEffects.h' = 'EFE1626654D5437AC549F95599FB8C34FCC026444871647D7945520CF3239ACA'
    'nvvfx/src/NVVideoEffectsProxy.cpp' = 'BE03034125D1F964B3AB1C99916D9989072D18F17B16DD22AE93EEB2ECAF95CE'
    'nvvfx/src/nvCVImageProxy.cpp' = '0AFE713F6A6174C7AE0E12E6A6C7CF5918D364C6F8D5F987867ADB73226F4F15'
}
foreach ($relative in $publicFiles.Keys) {
    $url = "$headerBase/$($relative.Replace('\', '/'))"
    $destination = [IO.Path]::GetFullPath((Join-Path $sdk ($relative.Replace('/', '\'))))
    Save-Url $url $destination $publicFiles[$relative]
}

Write-Text (Join-Path $sdk 'videofx_version.h') @"
/* Presence marker for src/BuildOptions.props.
   Compile headers are public Maxine-VFX-SDK $headerCommit (0.7.6).
   The loaded NVVideoEffects.dll must still report 0x01030000. */
"@

Write-Text (Join-Path $sdk 'features\nvvfxvideoframegeneration\include\nvVFXVideoFrameGeneration.h') @'
#pragma once
/* 1.3.0 feature selectors. The effect name is in the public VFX 1.3 guide.
   The other names are the parameter strings in nvVFXVideoFrameGeneration.dll 1.3.0.0. */
#define NVVFX_FX_VIDEO_FRAME_GENERATION "VideoFrameGeneration"
#define NVVFXVIDEOFRAMEGENERATION_MODE "Mode"
#define NVVFXVIDEOFRAMEGENERATION_FRAME_MULTIPLIER "FrameMultiplier"
#define NVVFXVIDEOFRAMEGENERATION_FRAME_INDEX "FrameIndex"
#define NVVFXVIDEOFRAMEGENERATION_TIMESTEP "Timestep"
#define NVVFXVIDEOFRAMEGENERATION_SHOT_CHANGE "ShotChange"
#define NVVFXVIDEOFRAMEGENERATION_AUTOMATIC_SHOT_CHANGE_DETECTION_ENABLED "AutomaticShotChangeDetectionEnabled"
#define NVVFX_INPUT_WIDTH "InputWidth"
#define NVVFX_INPUT_HEIGHT "InputHeight"
'@

Write-Text (Join-Path $sdk 'features\nvvfxtruehdr\include\nvVFXTrueHDR.h') @'
#pragma once
/* Effect name from the public VFX 1.3 TrueHDR guide.
   Parameter names are the strings in nvVFXTrueHDR.dll 1.3.0.0. */
#define NVVFX_FX_TRUE_HDR "TrueHDR"
#define NVVFXTRUEHDR_CONTRAST "Contrast"
#define NVVFXTRUEHDR_SATURATION "Saturation"
#define NVVFXTRUEHDR_MIDDLE_GRAY "MiddleGray"
#define NVVFXTRUEHDR_LUMINANCE "Luminance"
#define NVVFXTRUEHDR_DEBANDING_OFF "DebandingOff"
'@

Write-Text (Join-Path $sdk 'features\nvvfxvideosuperres\include\nvVFXVideoSuperRes.h') @'
#pragma once
/* ImageEncodingMode is the parameter name in nvVFXVideoSuperRes.dll 1.3.0.0.
   RGB8 = 0 and RGB10A2 = 1 match the public 1.3 Python ImageEncoding values. */
#define NVVFX_IMAGE_ENCODING_MODE "ImageEncodingMode"
#define NVVFX_IMAGE_ENCODING_RGB8 0u
#define NVVFX_IMAGE_ENCODING_RGB10A2 1u
'@

Write-Text (Join-Path $sdk 'features\nvvfxupscale\include\nvVFXUpscale.h') @'
#pragma once
/* NVVFX_FX_SR_UPSCALE ("Upscale") is already defined by the public nvVideoEffects.h. */
'@

$dllHashes = @{
    'NVVideoEffects.dll' = '2FAB7E1C13EF28C2AB8F14D9DFACB5062B7B74374035AF7466C58458922EC1BE'
    'NVCVImage.dll' = 'AFD9B7AD335D78663126B315C50C2A8820C474CE6DEBEDA414DD633ACEAD949D'
    'cudart64_12.dll' = 'F5FB39DAB8D8C5E7CF7E6E9B12EC1D27E4A6505A6BCE28DD34AA1E9A26B4D9E3'
    'nvngxruntime.dll' = '531878E1C60CE10171CCC4F56BF87060CD5D34ED93A00B198A5FFFE04EA42FB5'
    'nvVFXUpscale.dll' = '55B32C685D2A42350B55D8DFD1D58F715FE002A35F44E9CCEE370260D9B698ED'
    'nvVFXVideoSuperRes.dll' = '5BA6AC2A933C3CCE56DD202A1780023E405EA57BDC32B85BC7787D44B08C0B3D'
    'nvngx_vsr.dll' = '3ED97A8F5DD0AFD5CEB9E98B3FA9A868A134F74103B3747E9765595606C3F509'
    'nvVFXVideoFrameGeneration.dll' = 'F803E891E75B1A1D9D4A42C0FFFC208FA48953E6E135CE9493E935BC0044FC97'
    'nvVFXTrueHDR.dll' = 'B762C5DAEC5F3CD85EC78A34CE1985212FCE86828A01316106BAE62DC1D6097D'
    'nvngx_truehdr.dll' = 'AEDDF0387D7F440C2BD4634D2E496065DB17D590B222CE4DDCA26015E96CC7CD'
}
$dllTargets = @{
    'NVVideoEffects.dll' = 'bin\NVVideoEffects.dll'
    'NVCVImage.dll' = 'bin\NVCVImage.dll'
    'cudart64_12.dll' = 'bin\cudart64_12.dll'
    'nvngxruntime.dll' = 'bin\nvngxruntime.dll'
    'nvVFXUpscale.dll' = 'features\nvvfxupscale\bin\nvVFXUpscale.dll'
    'nvVFXVideoSuperRes.dll' = 'features\nvvfxvideosuperres\bin\nvVFXVideoSuperRes.dll'
    'nvngx_vsr.dll' = 'features\nvvfxvideosuperres\bin\nvngx_vsr.dll'
    'nvVFXVideoFrameGeneration.dll' = 'features\nvvfxvideoframegeneration\bin\nvVFXVideoFrameGeneration.dll'
    'nvVFXTrueHDR.dll' = 'features\nvvfxtruehdr\bin\nvVFXTrueHDR.dll'
    'nvngx_truehdr.dll' = 'features\nvvfxtruehdr\bin\nvngx_truehdr.dll'
}
$licenseHashes = @{
    'NVIDIA-Open-Model-License-Agreements-24-10-2025.pdf' = '4D2FB590AA9B30C47F2058BFF17291DF7FA2AA0C1BD775A20703DA9BB267CFAB'
    'NVIDIA-Software-License-Agreement-2025.05.05.pdf' = '887D7381EED7CD2E6D9FBFA9C9BBDA4E32DF20BF506CFF79DC5C8DAE20CCC531'
    'product-specific-terms-for-nvidia-ai-products-2025.05.05.pdf' = '5C755AB1145DEB6CE422C2D376F4C3ADB55DA9F6F2492F35E6D4759E7E3E5499'
    'ThirdPartyLicenses.txt' = '207B323C79C8D73A1570378597B77DD6CE15D05D0391D9C4D1AEF628490BBE70'
}

$zip = Join-Path $sdk '..\..\v0.7.1-experimental-Magpie-Experimental-x64.zip'
$zip = [IO.Path]::GetFullPath($zip)
Save-Url $releaseUrl $zip $releaseSha256

Add-Type -AssemblyName System.IO.Compression.FileSystem
$archive = [IO.Compression.ZipFile]::OpenRead($zip)
try {
    function Copy-ZipEntry([string]$EntryName, [string]$Destination, [string]$ExpectedSha256) {
        if ((Test-Path -LiteralPath $Destination) -and ((Get-FileHash -LiteralPath $Destination -Algorithm SHA256).Hash -eq $ExpectedSha256)) {
            return
        }
        $entry = $archive.GetEntry($EntryName)
        if ($null -eq $entry) { throw "Official package is missing $EntryName" }
        New-Directory (Split-Path $Destination -Parent)
        $temporary = "$Destination.download"
        $inputStream = $entry.Open()
        try {
            $outputStream = [IO.File]::Create($temporary)
            try { $inputStream.CopyTo($outputStream) } finally { $outputStream.Dispose() }
        } finally { $inputStream.Dispose() }
        $hash = (Get-FileHash -LiteralPath $temporary -Algorithm SHA256).Hash
        if ($hash -ne $ExpectedSha256) { throw "Official package hash mismatch: $EntryName" }
        Move-Item -LiteralPath $temporary -Destination $Destination -Force
    }

    $prefix = 'Magpie-Experimental-x64/'
    foreach ($name in $dllTargets.Keys) {
        Copy-ZipEntry ($prefix + $name) (Join-Path $sdk $dllTargets[$name]) $dllHashes[$name]
    }
    $licenseDirectories = @(
        (Join-Path $sdk 'license'),
        (Join-Path $sdk 'features\nvvfxupscale\license'),
        (Join-Path $sdk 'features\nvvfxvideosuperres\license'),
        (Join-Path $sdk 'features\nvvfxvideoframegeneration\license'),
        (Join-Path $sdk 'features\nvvfxtruehdr\license')
    )
    foreach ($name in $licenseHashes.Keys) {
        foreach ($directory in $licenseDirectories) {
            Copy-ZipEntry ($prefix + 'NVIDIA-VFX-Licenses/' + $name) (Join-Path $directory $name) $licenseHashes[$name]
        }
    }
    Copy-ZipEntry ($prefix + 'NVIDIA-VFX-Licenses/ThirdPartyLicenses.txt') (Join-Path $sdk 'bin\ThirdPartyLicenses.txt') $licenseHashes['ThirdPartyLicenses.txt']
} finally {
    $archive.Dispose()
}

Write-Output "NVIDIA VFX 1.3.0.0 build inputs ready: $sdk"
