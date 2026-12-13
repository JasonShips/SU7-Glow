"""Install the serial driver library locally only when a hardware action needs it."""
from pathlib import Path
import os
import subprocess
import sys
import venv


def prepare():
    env = Path.home() / '.su7-glow' / ('rc7-%s-%s' % sys.version_info[:2])
    python = env / ('Scripts/python.exe' if os.name == 'nt' else 'bin/python')
    if not python.is_file():
        print('首次使用将创建独立 Python 环境并从 PyPI 安装 esptool。', flush=True)
        venv.create(env, with_pip=True)
    probe = 'import esptool, sys; sys.exit(esptool.__version__ != "4.14.0")'
    if subprocess.run([str(python), '-I', '-c', probe], stderr=subprocess.DEVNULL).returncode:
        subprocess.run([str(python), '-I', '-m', 'pip', 'install', '--disable-pip-version-check',
                        '--index-url', 'https://pypi.org/simple', '-r',
                        str(Path(__file__).with_name('requirements.txt'))], check=True)
    return python


if __name__ == '__main__':
    os.umask(0o077)
    if sys.version_info < (3, 9):
        sys.exit('需要 Python 3.9 或更新版本，建议使用 3.11 或 3.12。')
    try:
        import glow
        glow.main(bootstrap=True)
    except (EOFError, KeyboardInterrupt):
        sys.exit('已中止。若中断了写入，请检查恢复结果。')
    except Exception as exc:
        sys.exit(f'已停止。{exc}\n请保留备份。再次连接前先断电重进下载模式。')
