"""Copy repo Conan hooks into the active Conan home before conan install."""
import shutil
import subprocess
from pathlib import Path

home = Path(subprocess.check_output(["conan", "config", "home"], text=True).strip())
destination = home / "extensions" / "hooks"
destination.mkdir(parents=True, exist_ok=True)
source = Path(__file__).resolve().parents[1] / "conan" / "hooks"
for hook in source.glob("hook_*.py"):
    shutil.copyfile(hook, destination / hook.name)
    print(f"Installed Conan hook {hook.name} -> {destination}")
