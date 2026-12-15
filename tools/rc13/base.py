"""Validate and cache only the one supported original application."""

import os
import subprocess
import tempfile
from pathlib import Path

from patch import OEM, OEM_SIZE, digest, require

NAME = "xiaomi.carlight.cars1-2.3.0_0210.bin"
HERE = Path(__file__).resolve().parent
CACHE = Path.home() / ".su7-glow" / "firmware" / NAME


def read(path):
    require(
        path.is_file() and path.stat().st_size == OEM_SIZE,
        "文件长度不符。请选择原厂 0210 下载文件。",
    )
    data = path.read_bytes()
    require(digest(data) == OEM, "0210 摘要不符，已拒绝。")
    return data


def cache(data):
    require(len(data) == OEM_SIZE and digest(data) == OEM, "拒绝缓存未核对的文件。")
    CACHE.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile(dir=CACHE.parent, delete=False) as f:
        temp = Path(f.name)
        try:
            f.write(data)
            f.flush()
            os.fsync(f.fileno())
        except BaseException:
            f.close()
            temp.unlink(missing_ok=True)
            raise
    try:
        read(temp)
        os.replace(temp, CACHE)
    finally:
        temp.unlink(missing_ok=True)
    return read(CACHE)


def find():
    for path in (CACHE, HERE / NAME, Path.home() / "Downloads" / NAME):
        try:
            if path.is_file():
                return read(path)
        except (ValueError, OSError):
            print("已跳过无法验证的 0210 文件。")
    return None


def path_from(text):
    value = text.strip().strip('"').strip("'")
    if os.name == "posix":
        value = value.replace("\\ ", " ")
    return Path(value).expanduser()


def obtain():
    data = find()
    if data is not None:
        print("已使用本地 0210，SHA-256 一致。")
        return data
    print("首次使用需要原厂 0210。扫码会临时登录小米账号，只查询此型号并下载，登录信息不保存。")
    op = input("1  米家扫码自动下载    2  导入文件    回车取消 > ").strip()
    if op == "1":
        from start import prepare

        try:
            python = prepare(cloud=True)
            result = subprocess.run([str(python), str(HERE / "base.py")], check=False)
            if result.returncode == 0:
                return read(CACHE)
        except (OSError, subprocess.CalledProcessError):
            print("无法准备扫码环境。")
        print("未取得 0210。可拖入之前保存的原厂文件。")
    elif op != "2":
        return None
    name = input("0210 .bin 文件路径，回车取消 > ").strip()
    return cache(read(path_from(name))) if name else None


if __name__ == "__main__":
    os.umask(0o077)
    import cloud

    try:
        cache(cloud.fetch())
        print("0210 校验完成，已保存在本机。")
    except cloud.DownloadError as exc:
        raise SystemExit(str(exc))
    except (OSError, ValueError, KeyboardInterrupt):
        raise SystemExit("下载未完成，未写入灯盒。")
