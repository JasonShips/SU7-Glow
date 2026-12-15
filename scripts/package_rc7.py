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
NAME = 'SU7-Glow-RC7-Kit-v2'
ITEMS = ('Start-Mac.command', 'Start-Windows.cmd', 'start.py', 'glow.py', 'device.py',
         'patch.py', 'sections.json', 'requirements.txt', 'wiring.svg', 'README.md', 'test_rc7.py',
         'ID-Mac.command', 'ID-Windows.cmd', 'box_id.py', 'test_box_id.py')


def guide(files):
    html = (ROOT/'scripts/guide.html').read_text(encoding='utf-8')
    pages = {
        'kit': ('README.md', ['compat','prepare','wires','backup','install','restart','repair','help','developer']),
        'app': ('app.md', ['demo','phone','connect','play','create','app-help']),
        'update': ('update.md', ['support','lab','wireless','observer']),
    }
    for key, (file, ids) in pages.items():
        content = markdown.markdown(files[file].decode(), extensions=['tables', 'fenced_code'])
        assert content.count('<h2>') == len(ids), file
        for tag in ids:
            content = content.replace('<h2>', f'<h2 id="{tag}">', 1)
        if key == 'kit':
            content = content.replace('<h2 id="developer">开发者核对</h2>',
                                      '<details><summary>开发者核对</summary>') + '</details>'
        for anchor in ('phone','connect','app-help'):
            content = content.replace(f'<a id="{anchor}"></a>', '')
            content = content.replace(f'href="app.md#{anchor}"', f'href="#{anchor}"')
        content = content.replace('href="README.md">接线图', 'href="#wires">接线图')
        for name, target in [('README.md','#kit'), ('app.md','#app'), ('update.md','#update')]:
            content = content.replace(f'href="{name}"', f'href="{target}"')
        html = html.replace('{{'+key+'}}', content)
    return html.encode()


def package():
    OUT.mkdir(parents=True, exist_ok=True)
    dest = OUT/(NAME+'.zip')
    files = {k: (KIT/k).read_bytes() for k in ITEMS}
    for k in ('Start-Windows.cmd', 'ID-Windows.cmd'):
        files[k] = files[k].replace(b'\r\n', b'\n').replace(b'\n', b'\r\n')
    files['LICENSE'] = (ROOT/'LICENSE').read_bytes()
    for name in ('app.md', 'update.md', 'home.png', 'mapping.png'):
        files[name] = (ROOT/'docs'/name).read_bytes()
    repo = 'https://github.com/JasonShips/SU7-Glow/blob/rc7-kit-v2/'
    for name in ('README.md', 'app.md', 'update.md'):
        text = files[name].decode().replace('../../docs/app.md', 'app.md').replace('../tools/rc7/README.md', 'README.md')
        text = text.replace('../mobile/App/Glow-RC9-lab.glow', repo+'mobile/App/Glow-RC9-lab.glow')
        text = text.replace('../tools/boot/Observe-Mac.command', repo+'tools/boot/Observe-Mac.command')
        files[name] = text.encode()
    files['START-HERE.html'] = guide(files)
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
