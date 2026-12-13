"""Build the small end-user download from a finite list of files, never a dump.
For release packaging only, requires Markdown 3.7. No hardware access.
"""
import hashlib
from pathlib import Path
from zipfile import ZipFile, ZipInfo, ZIP_DEFLATED
import markdown

ROOT = Path(__file__).resolve().parents[1]
KIT = ROOT/'tools/rc7'
OUT = ROOT/'.build/release'
NAME = 'SU7-Glow-RC7-Kit-v1'
ITEMS = ('Start-Mac.command', 'Start-Windows.cmd', 'start.py', 'glow.py', 'device.py',
         'patch.py', 'sections.json', 'requirements.txt', 'wiring.svg', 'README.md', 'test_rc7.py')
HEADER = """<!doctype html>
<html lang="zh-CN"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>SU7 Glow · RC7 车外台架助手</title>
<style>
body{margin:0 auto;padding:24px clamp(16px,4vw,60px) 80px;max-width:900px;
font:17px/1.75 system-ui,"PingFang SC","Microsoft YaHei",sans-serif;color:#172c42}
h1{font-size:clamp(26px,4vw,38px);line-height:1.3}
h2{font-size:24px;margin:38px 0 14px;padding-top:14px;border-top:1px solid #ccd8e5}
a{color:#075ab3;text-underline-offset:3px}
blockquote{margin:24px 0;padding:1px 18px;background:#fff4e5;border-left:4px solid #df8120}
img{width:100%;height:auto}table{border-collapse:collapse;width:100%;font-size:15px}
tr:nth-child(odd){background:#f2f6fa}th{background:#163550;color:white}
td,th{padding:9px;text-align:left;vertical-align:top}
code{overflow-wrap:anywhere;background:#eef3f7}pre{overflow:auto}
li{margin:7px 0}nav{display:flex;flex-wrap:wrap;gap:15px;font-size:15px}
@media print{h2{break-after:avoid}table,blockquote,img{break-inside:avoid}nav{display:none}}
</style><body><nav><a href="#wires">接线图</a><a href="#setup">打开助手</a>
<a href="#options">安装</a><a href="#repair">恢复与排错</a></nav>
"""


def package():
    OUT.mkdir(parents=True, exist_ok=True)
    dest = OUT/(NAME+'.zip')
    files = {k: (KIT/k).read_bytes() for k in ITEMS}
    files['Start-Windows.cmd'] = files['Start-Windows.cmd'].replace(b'\r\n', b'\n').replace(b'\n', b'\r\n')
    files['LICENSE'] = (ROOT/'LICENSE').read_bytes()
    html = markdown.markdown(files['README.md'].decode(), extensions=['tables', 'fenced_code'])
    for i, tag in enumerate(('wires','setup','options','repair'), 2):
        html = html.replace(f'<h2>{i}　', f'<h2 id="{tag}">{i}　')
    files['START-HERE.html'] = (HEADER+html+'</body></html>').encode()
    with ZipFile(dest, 'w') as z:
        for filename, data in sorted(files.items()):
            info = ZipInfo(NAME+'/'+filename)
            info.create_system = 3
            info.external_attr = (0o100755 if filename.endswith('.command') else 0o100644) << 16
            z.writestr(info, data, compress_type=ZIP_DEFLATED)
    checksum = hashlib.sha256(dest.read_bytes()).hexdigest()
    (OUT/'SHA256SUMS.txt').write_text(checksum+'  '+dest.name+'\n', encoding='utf-8')
    print(dest.name, checksum)


if __name__ == '__main__':
    package()
