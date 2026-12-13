"""Interactive RC7 bench assistant. No unattended write mode."""
import os
from pathlib import Path
import sys

import device
from patch import START, END, STOCK, RC7, SOURCES, digest, generate, layout, require, sections


def describe(raw):
    layout(raw)
    if digest(raw[START:END]) == RC7:
        print('已经是 RC7，无需重复安装。')
        return False
    out, offsets = generate(raw)
    base = SOURCES[digest(raw[START:END])]
    print(f'兼容性通过。{base} → RC7，共 {len(offsets)} 个应用扇区。')
    if digest(raw[START:END]) == STOCK:
        print('原厂直升只通过离线验证，未在真实原厂板上一步直刷。')
    print('目标分区 SHA-256', digest(out[START:END]))
    return out


def offline(path):
    path = Path(path.strip().strip('"').strip("'")).expanduser()
    require(path.stat().st_size == device.FLASH, '请选择完整的 4 MiB 备份。')
    out = describe(path.read_bytes())
    if out:
        dest = path.with_name(path.stem+'-RC7.partition.bin')
        require(not dest.exists(), '同名结果已存在，请先移走旧结果。')
        device.save(dest, out[START:END])
        print('仅用于离线核对，不能当作全片或 OTA 刷入。文件', dest)


def choose(board, current, latest):
    options = []
    for d in sorted(device.HOME.iterdir(), reverse=True):
        if d == latest or not d.is_dir() or d.is_symlink():
            continue
        try:
            old = device.load(d, board)
            _, todo = device.restore_plan(current, old, d)
            if todo:
                options.append(d)
                print(len(options), d.name, '恢复到', SOURCES[digest(old[START:END])],
                      f'· {len(todo)} 个扇区')
        except (OSError, ValueError, KeyError, TypeError):
            continue
    require(options, '没有可恢复的同机备份。检查备份目录、当前版本和 OTA 状态。')
    choice = input('选择上面对应的备份序号，直接回车取消 > ').strip()
    if choice not in [str(i+1) for i in range(len(options))]:
        return None
    return options[int(choice)-1]


def main(bootstrap=False):
    os.umask(0o077)
    sections()
    if bootstrap or len(sys.argv) == 1:
        print('SU7 Glow  ·  RC7 车外台架助手\n')
        print('1  只备份并检查兼容性（默认）\n2  自动备份、生成并安装 RC7')
        print('3  从本机备份恢复应用\n4  用已有备份离线生成 RC7，不连接设备\n0  退出')
        op = input('\n请选择 > ').strip() or '1'
    else:
        op = sys.argv[1]
    if op == '0':
        return
    if op == '4':
        return offline(input('完整备份路径 > '))
    require(op in ('1','2','3'), '无效选择。')
    if bootstrap:
        import subprocess
        from start import prepare
        python = prepare()
        # Start a fresh interpreter. Do not pass device data to the installer.
        runner = Path(__file__).resolve()
        raise SystemExit(subprocess.call([str(python), str(runner), op]))
    print('只接车外备用盒。确认三根串口线、电平和原厂供电。')
    print('请按接线图进入下载模式，松开 TP9。不要接转接器电源。')
    if input('已就绪按回车，输入其他内容取消 > ').strip():
        return
    with device.connect() as (reader, board):
        folder, raw = device.capture(reader, board)
        if op == '3':
            selected = choose(board, raw, folder)
            if not selected:
                return
            print('仅恢复应用差异，保留当前配网和其他分区。不要中断供电。')
            if input(f'选中 {selected.name}。输入 RESTORE 恢复 > ').strip() != 'RESTORE':
                return
            try:
                device.restore(reader, board, raw, selected)
            except (Exception, KeyboardInterrupt) as error:
                raise RuntimeError(f'恢复未确认，保留 {selected.name}，重进下载模式后重试同一备份。{error}') from error
            print('恢复应用通过整片校验。')
        else:
            out = describe(raw)
            if not out or op == '1':
                print('本次未写入。')
                return
            print('RC7 拒绝所有来源的 3.10 关灯请求。局域网控制没有认证。')
            print('可能无法启动、无法 OTA 或需要串口恢复。只限断开车辆的备用盒。')
            if input('确认供电稳定并接受风险，输入 RC7 安装，回车取消 > ').strip() != 'RC7':
                print('已取消，未写入。')
                return
            device.install(reader, board, folder)
            print('RC7 写入、逐扇区读回和整片校验通过。')
    print('手动断电，拆掉串口和 TP9 临时连接后再正常上电，核对运行状态。')


if __name__ == '__main__':
    try:
        main()
    except (KeyboardInterrupt, EOFError):
        sys.exit('已中止。若中断了写入，请检查恢复结果。')
    except Exception as exc:
        sys.exit(f'已停止。{exc}\n请保留备份。再次连接前先断电重进下载模式。')
