"""Rebuild only SU7 Glow sections from source. Requires Espressif Xtensa tools."""
import json
from pathlib import Path
import re
import subprocess
from tempfile import TemporaryDirectory

SRC = Path(__file__).resolve().parent
RUNTIME = SRC.parents[2] / 'lan/bench/runtime.c'
PREFIX = 'xtensa-esp32-elf-'
FLAGS = """
-Os -fno-inline-functions-called-once -DGLOW_REFRESH -DGLOW_POWER -DGLOW_FLEX
-DGLOW_STUDIO -DGLOW_PERSIST -DGLOW_SIX -mno-target-align -fno-cse-follow-jumps
-mno-longcalls -fno-ipa-sra -fno-guess-branch-probability -fno-expensive-optimizations
-DGLOW_FILTER_POWER_OFF -std=c11 -fno-jump-tables -fno-tree-switch-conversion
-fno-builtin -ffreestanding -fno-stack-protector -fstack-usage -Wall -Werror
""".split()


def relax(lines):
    # Cross-section calls may exceed short CALL8 range. Keep local calls short.
    def annotated():
        far = False
        for line in lines:
            if line.strip().startswith(('.section', '.text')):
                far = '.studio' in line
            yield far, line

    targets = {line[:-1] for far, line in annotated()
               if far and re.match(r'^[a-zA-Z_]\w*[^:]*:$', line)}
    for far, line in annotated():
        if line.strip().startswith('call8') and (line.split()[-1] in targets) != far:
            yield '.begin longcalls'
            yield line
            yield '.end longcalls'
        else:
            yield line


def compile_sections(folder):
    def run(name, *args):
        subprocess.run([PREFIX + name, *args], check=True, cwd=folder)
    for name in ('hooks', 'poll', 'share'):
        run('as', '--no-transform', '-o', name+'.o', SRC/(name+'.S'))
    run('gcc', '-I', SRC, *FLAGS, '-S', RUNTIME, '-o', 'multi.s')
    lines = (folder/'multi.s').read_text().splitlines()
    (folder/'far.s').write_text('\n'.join(relax(lines))+'\n')
    run('as', '--no-target-align', '-o', 'multi.o', 'far.s')
    run('ld', '--relax', '-T', SRC/'layout.ld', '-o', 'glow.elf',
        'hooks.o', 'poll.o', 'multi.o', 'share.o')
    sections = {}
    for name in re.findall(r'^  \.(\w+) 0x', (SRC/'layout.ld').read_text(), re.M):
        run('objcopy', '-O', 'binary', '-j', '.'+name, 'glow.elf', name+'.part')
        sections[name] = (folder/(name+'.part')).read_bytes().hex()
    return sections


if __name__ == '__main__':
    with TemporaryDirectory() as tmp:
        data = compile_sections(Path(tmp))
    print(json.dumps(data, sort_keys=True, indent=2))
