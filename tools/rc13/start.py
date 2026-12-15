"""Keep optional Xiaomi dependencies out of the recovery path."""

import os
import subprocess
import sys
import venv
from pathlib import Path


def prepare(cloud=False):
    env = Path.home() / ".su7-glow" / ("rc13-{}-{}".format(*sys.version_info[:2]))
    python = env / ("Scripts/python.exe" if os.name == "nt" else "bin/python")
    if not python.is_file():
        print("首次使用，正在准备独立 Python 环境。", flush=True)
        venv.create(env, with_pip=True)
    probe = (
        "from micloud import miutils; import requests, PIL"
        if cloud
        else 'import esptool,sys; sys.exit(esptool.__version__!="4.14.0")'
    )
    if subprocess.run(
        [str(python), "-I", "-c", probe], check=False, stderr=subprocess.DEVNULL
    ).returncode:
        name = "cloud-requirements.txt" if cloud else "requirements.txt"
        print("正在从 PyPI 安装" + ("扫码下载" if cloud else "串口") + "依赖…", flush=True)
        subprocess.run(
            [
                str(python),
                "-I",
                "-m",
                "pip",
                "install",
                "--disable-pip-version-check",
                "--index-url",
                "https://pypi.org/simple",
                "-q",
                "-r",
                str(Path(__file__).with_name(name)),
            ],
            check=True,
        )
    return python


if __name__ == "__main__":
    os.umask(0o077)
    if sys.version_info < (3, 9):  # noqa: UP036 - friendly bootstrap diagnostics
        sys.exit("需要 Python 3.9 或更新版本，推荐 3.11 或 3.12。")
    import glow

    glow.run()
