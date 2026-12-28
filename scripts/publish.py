import sys
import os
import subprocess
import glob
import argparse

try:
    # https://docs.github.com/en/actions/learn-github-actions/variables
    if os.environ["GITHUB_ACTIONS"].lower() == "true":
        # 不知为何在 Github Actions 中运行时默认编码为 ANSI，并且 print 需刷新流才能正常显示
        for stream in [sys.stdout, sys.stderr]:
            stream.reconfigure(encoding="utf-8")
except:
    pass

argParser = argparse.ArgumentParser()
argParser.add_argument("--compiler", choices=["MSVC", "ClangCL"], default="MSVC")
argParser.add_argument("--platform", choices=["x64", "ARM64"], default="x64")
argParser.add_argument("--use-native-march", action="store_true")
argParser.add_argument("--version-major", type=int, default=0)
argParser.add_argument("--version-minor", type=int, default=0)
argParser.add_argument("--version-patch", type=int, default=0)
argParser.add_argument("--version-string", default="")
argParser.add_argument("--pfx-path", default="")
argParser.add_argument("--pfx-password", default="")
args = argParser.parse_args()

#####################################################################
#
# 使用 vswhere 查找 msbuild
#
#####################################################################

programFilesX86Path = os.environ["ProgramFiles(x86)"]
vswherePath = programFilesX86Path + "\\Microsoft Visual Studio\\Installer\\vswhere.exe"
if not os.access(vswherePath, os.X_OK):
    raise Exception("未找到 vswhere")

p = subprocess.run(
    vswherePath
    + " -latest -requires Microsoft.Component.MSBuild -find MSBuild\\**\\Bin\\MSBuild.exe",
    capture_output=True,
)
msbuildPath = str(p.stdout, encoding="utf-8").splitlines()[0]
if not os.access(msbuildPath, os.X_OK):
    raise Exception("未找到 msbuild")

#####################################################################
#
# 编译
#
#####################################################################

os.chdir(os.path.dirname(__file__) + "\\..")

p = subprocess.run("git rev-parse --short HEAD", capture_output=True)
commitId = str(p.stdout, encoding="utf-8")[0:-1]

versionNumProps = f";MajorVersion={args.version_major};MinorVersion={args.version_minor};PatchVersion={args.version_patch}"
versionStrProp = "" if args.version_string == "" else f";VersionString={args.version_string}"

msbuildProperties = (
    f"-p:RestorePackagesConfig=true;Configuration=Release;Platform={args.platform};"
    f"DisablePDB=true;UseClangCL={args.compiler == 'ClangCL'};"
    f"UseNativeMicroArch={args.use_native_march};"
    f"OutDir={os.getcwd()}\\publish\\{args.platform}\\;"
    f"CommitId={commitId}{versionNumProps}{versionStrProp}"
)
if args.platform == "x64":
    dependencies = os.path.normpath(os.path.join(os.getcwd(), "..", "dependencies"))
    featureProperties = []

    def add_feature(*items):
        featureProperties.extend(items)

    vfxSdkDir = os.path.join(
        dependencies, "NVIDIA-VFX-SDK-1.3.0.0-windows-x64", "core", "VideoFX")
    if os.path.isfile(os.path.join(vfxSdkDir, "videofx_version.h")):
        add_feature("EnableNvidiaVfx=true", f"VFXSdkDir={vfxSdkDir}", "EnableRTXVideoDenoise=true")
    dlssSdkDir = os.path.join(dependencies, "DLSS")
    if os.path.isfile(os.path.join(dlssSdkDir, "lib", "Windows_x86_64", "x64", "nvsdk_ngx_s.lib")):
        add_feature(
            f"DLSSSdkDir={dlssSdkDir}", "EnableDLSSSR=true", "EnableDLSSZeroMV=true",
            "EnableDLSSFrameGeneration=true", "EnableDLSSNR=true")
    fsr3SdkDir = os.path.join(dependencies, "FSR-SDK-v2.3.0")
    if os.path.isfile(os.path.join(
            fsr3SdkDir, "Kits", "FidelityFX", "framegeneration", "include", "ffx_framegeneration.h")):
        add_feature(
            f"FSR3SdkDir={fsr3SdkDir}", "EnableFSR3ZeroMV=true",
            "EnableFSR3FrameGeneration=true", "EnableAmdOpticalFlow=true")
    fsr2SdkDir = os.path.join(dependencies, "FSR2-DX11-source")
    if os.path.isfile(os.path.join(fsr2SdkDir, "src", "ffx-fsr2-api", "ffx_fsr2.h")):
        add_feature(
            f"FSR2SdkDir={fsr2SdkDir}", f"FSR2RuntimeDir={os.path.join(fsr2SdkDir, 'bin')}",
            "EnableFSR2ZeroMV=true")
    xessSdkDir = os.path.join(dependencies, "XeSS-SDK-3.0.1")
    if os.path.isfile(os.path.join(xessSdkDir, "inc", "xess", "xess.h")):
        add_feature(
            f"XeSSSdkDir={xessSdkDir}", "EnableXeSSZeroMV=true", "EnableXeSSFrameGeneration=true")
    opticalSdkDir = os.path.join(dependencies, "NVIDIAOpticalFlowSDK")
    if os.path.isfile(os.path.join(opticalSdkDir, "nvOpticalFlowD3D12.h")):
        add_feature(f"NvidiaOpticalFlowSdkDir={opticalSdkDir}", "EnableNvidiaOpticalFlow=true")
    laminarDir = os.path.join(dependencies, "laminar")
    if os.path.isfile(os.path.join(laminarDir, "include", "laminar", "laminar_engine.h")):
        add_feature(f"LaminarDir={laminarDir}", "EnableLaminarOpticalFlow=true")
    frayxelDir = os.path.join(dependencies, "frayxel-fg-runtime")
    if os.path.isfile(os.path.join(frayxelDir, "frayxel_gpu.dll")):
        add_feature(f"FrayxelFgRuntimeDir={frayxelDir}", "EnableFrayxelFG=true")
    amdRuntimeDir = os.path.join(dependencies, "dlssnr-amd-runtime")
    if os.path.isfile(os.path.join(amdRuntimeDir, "dlssnr_core.dll")):
        add_feature(f"DlssnrAmdRuntimeDir={amdRuntimeDir}")
    if featureProperties:
        msbuildProperties += ";" + ";".join(featureProperties)
p = subprocess.run(
    [msbuildPath, "Magpie.slnx", "-m", "-t:Rebuild", "-restore", msbuildProperties]
)
if p.returncode != 0:
    raise Exception("编译失败")

#####################################################################
#
# 清理不需要的文件
#
#####################################################################

os.chdir("publish\\" + args.platform)


# 删除文件，忽略错误
def remove_file(file):
    try:
        os.remove(file)
    except:
        pass


for file in glob.glob("*.lib"):
    remove_file(file)

# The v0.5.7 effect identifier is DLSS\DLSS_SR. Rebuilds into an existing
# output directory must not retain the removed v0.5.6 main-effect file.
remove_file(os.path.join("effects", "DLSS", "DLSS_ZeroMV.hlsl"))
if args.platform == "x64" and not os.path.isfile(
    os.path.join("effects", "DLSS", "DLSS_SR.hlsl")
):
    raise Exception("缺少 DLSS_SR 效果文件")

print("清理完毕", flush=True)

#####################################################################
#
# 为 TouchHelper 签名
#
#####################################################################

if args.pfx_path != "":
    pfxPath = os.path.join("..\\..", args.pfx_path)

    # 取最新的 Windows SDK
    windowsSdkDir = max(
        glob.glob(programFilesX86Path + "\\Windows Kits\\10\\bin\\10.*")
    )
    passwordOption = "" if args.pfx_password == "" else f'/p "{args.pfx_password}"'
    p = subprocess.run(
        f'"{windowsSdkDir}\\x64\\signtool.exe" sign /fd SHA256 /a /f "{pfxPath}" {passwordOption} TouchHelper.exe'
    )
    if p.returncode != 0:
        raise Exception("签名失败")
