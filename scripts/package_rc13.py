"""Local-only ZIP. Explicit allowlist, no OEM bytes, backups or signing keys as files."""

from hashlib import sha256
from pathlib import Path
from zipfile import ZIP_DEFLATED, ZipFile, ZipInfo

import markdown

ROOT = Path(__file__).resolve().parents[1]
SRC = ROOT / "tools/rc13"
NAME = "SU7-Glow-RC13-Kit-preview1"
FILES = (
    "Start-Mac.command",
    "Start-Windows.cmd",
    "base.py",
    "cloud.py",
    "viewer.py",
    "Display.swift",
    "device.py",
    "patch.py",
    "glow.py",
    "box_id.py",
    "start.py",
    "edits.json",
    "requirements.txt",
    "cloud-requirements.txt",
    "wiring.svg",
    "test_kit.py",
    "README.md",
)


def guide(text):
    html = markdown.markdown(text, extensions=["tables", "toc"])
    return (
        """<!doctype html><html lang="zh-CN"><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>SU7 Glow · RC13 安装和恢复</title>
<style>
:root{color-scheme:light dark;--ink:#162337;--paper:#fff;--edge:#dce3ec;--blue:#075ccc;--sub:#f1f5fa;--warn:#fff4e4}
@media(prefers-color-scheme:dark){:root{--paper:#14171a;--ink:#edf1f6;--edge:#363f4b;--blue:#8ec3ff;--sub:#212730;--warn:#3c2b19}}
body{margin:0 auto;padding:4vw 5vw 12vh;max-width:840px;background:var(--paper);color:var(--ink);font:17px/1.72 system-ui,sans-serif;overflow-wrap:anywhere}
nav{display:flex;gap:.7em;flex-wrap:wrap}nav a{padding:6px 13px;border-radius:10px;background:var(--sub);text-decoration:none;font-weight:600}
h1{line-height:1.24;font-size:clamp(27px,4vw,42px)}h2{margin:2.2em 0 .7em;border-top:1px solid var(--edge);padding-top:1.1em;scroll-margin:1em}
li{margin:10px 0}ol,ul{padding-left:1.45em}a{color:var(--blue)}strong{font-weight:700}
blockquote{margin:1em 0;padding:1px 20px;border-left:4px solid #db8621;background:var(--warn);border-radius:8px}
table{border-collapse:collapse;width:100%;font-size:.94em}td,th{text-align:left;vertical-align:top;border-bottom:1px solid var(--edge);padding:9px 12px}td:first-child{width:30%}th,code{background:var(--sub)}code{padding:2px 4px}
img{width:100%;border-radius:14px}
</style><nav><a href="#prepare">准备底包</a><a href="#wires">接线</a><a href="#install">安装</a><a href="#restore">恢复原厂</a><a href="#ota">无线升级</a></nav>"""
        + html
        + "</html>"
    ).encode()


def package():
    import re

    files = {f: (SRC / f).read_bytes() for f in FILES}
    files["LICENSE"] = (ROOT / "LICENSE").read_bytes()
    html = guide(files["README.md"].decode())
    ids = iter(["device", "open", "prepare", "wires", "install", "restore", "ota"])
    files["START-HERE.html"] = re.sub(
        rb"<h2[^>]*>", lambda _: b'<h2 id="' + next(ids).encode() + b'">', html
    )
    assert next(ids, None) is None
    files["Start-Windows.cmd"] = (
        files["Start-Windows.cmd"].replace(b"\r\n", b"\n").replace(b"\n", b"\r\n")
    )
    dest = ROOT / ".build/release" / (NAME + ".zip")
    dest.parent.mkdir(parents=True, exist_ok=True)
    with ZipFile(dest, "w") as z:
        for name, data in sorted(files.items()):
            assert len(data) < 100000 and not any(
                x in data for x in (b"PRIVATE KEY-----", b"/Users/", b"wxid_")
            )
            info = ZipInfo(NAME + "/" + name)
            info.create_system = 3
            info.external_attr = (0o100755 if name.endswith(".command") else 0o100644) << 16
            z.writestr(info, data, compress_type=ZIP_DEFLATED)
    with ZipFile(dest) as z:
        assert z.testzip() is None
    checksum = sha256(dest.read_bytes()).hexdigest()
    dest.with_suffix(".zip.sha256").write_text(checksum + "  " + dest.name + "\n")
    print(dest, checksum)


if __name__ == "__main__":
    package()
