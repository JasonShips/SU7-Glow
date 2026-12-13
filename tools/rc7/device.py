"""CH340 transport and device-bound recovery transactions."""
from contextlib import contextmanager
from datetime import datetime
from hashlib import md5
import json
import os
from pathlib import Path
import tempfile
import zlib

from patch import (FLASH, START, END, BLOCK, RC7, changes,
                   digest, generate, layout, require)

HOME = Path.home() / 'SU7-Glow-Backups'


def save(path, data):
    with path.open('xb') as stream:
        stream.write(data)
        stream.flush()
        os.fsync(stream.fileno())
    require(path.read_bytes() == data, '本地备份读回失败。')
    if os.name == 'posix':
        fd = os.open(path.parent, os.O_RDONLY)
        try:
            os.fsync(fd)
        finally:
            os.close(fd)


def archive(board, raw, root=HOME):
    root.mkdir(mode=0o700, parents=True, exist_ok=True)
    folder = Path(tempfile.mkdtemp(prefix=datetime.now().strftime('%Y%m%d-%H%M%S-'), dir=root))
    save(folder/'before.bin', raw)
    info = dict(board=board, sha256=digest(raw), partition=digest(raw[START:END]))
    save(folder/'device.json', json.dumps(info, indent=2).encode())
    return folder


def load(folder, board):
    info = json.loads((folder/'device.json').read_bytes())
    require(info['board'] == board, '此备份属于另一台灯盒。')
    raw = (folder/'before.bin').read_bytes()
    require(len(raw) == FLASH and digest(raw) == info['sha256']
            and digest(raw[START:END]) == info['partition'], '本地备份损坏，拒绝写入。')
    return raw


def fingerprint(rom):
    mac = bytes(rom.read_mac())
    require(len(mac) == 6 and mac not in (bytes(6), b'\xff'*6), '设备编号无效。')
    return digest(b'SU7-Glow/RC7/' + mac)


def inspect(rom):
    rom.connect(mode='no_reset', attempts=3)
    require(not rom.secure_download_mode and not rom.sync_stub_detected,
            '不是普通 ROM 下载模式。请按教程断电重进，不支持受限下载。')
    require(rom.read_reg(rom.CHIP_DETECT_MAGIC_REG_ADDR) == rom.MAGIC_VALUE,
            '不是支持的经典 ESP32。')
    require(not rom.get_flash_encryption_enabled() and not rom.get_secure_boot_enabled()
            and not rom.stub_is_disabled, '芯片安全配置不支持，停止。请勿修改安全设置。')
    return fingerprint(rom)


@contextmanager
def connect():
    import esptool
    from serial.tools.list_ports import comports
    require(esptool.__version__ == '4.14.0', '依赖版本不符，请使用随附启动器。')
    ports = [p.device for p in comports() if (p.vid, p.pid) == (0x1A86, 0x7523)]
    require(len(ports) == 1, '请只插入一个 CH340G，检查驱动、数据线和 USB 授权。')
    print('检测到 CH340G，正在尝试下载握手…')
    with esptool.ESP32ROM(ports[0], 115200) as rom:
        board = inspect(rom)
        reader = rom.run_stub()
        require(esptool.cmds.detect_flash_size(reader) == '4MB', '仅支持 4 MiB Flash。')
        reader.flash_set_parameters(FLASH)
        require(reader.IS_STUB and reader.FLASH_SECTOR_SIZE == BLOCK and
                reader.FLASH_WRITE_SIZE >= BLOCK+16 and fingerprint(reader) == board,
                '芯片或写入能力不匹配。')
        yield reader, board


def matches(reader, data):
    return reader.flash_md5sum(0, FLASH) == md5(data).hexdigest()


def capture(reader, board, root=HOME):
    raw = bytearray()
    for i in range(0, FLASH, 65536):
        chunk = reader.read_flash(i, 65536)
        require(len(chunk) == 65536, '备份读取中断。')
        raw.extend(chunk)
        print(f'\r正在读取完整备份 {len(raw)*100/FLASH:5.1f}%', end='', flush=True)
    print()
    raw = bytes(raw)
    require(raw[:1]*FLASH != raw and matches(reader, raw) and fingerprint(reader) == board,
            '全片校验失败，请检查供电和串口。')
    folder = archive(board, raw, root)
    print('全片校验通过，独立备份已保存到', folder)
    return folder, raw


def sector(reader, addr, data, allowed):
    require(addr in allowed and START <= addr < START+0x158000 and addr % BLOCK == 0
            and len(data) == BLOCK and reader.IS_STUB and reader.FLASH_SECTOR_SIZE == BLOCK,
            '拒绝超出计划的扇区。')
    packed = zlib.compress(data, 9)
    require(len(packed) <= reader.FLASH_WRITE_SIZE, '压缩块过大。')
    require(reader.flash_defl_begin(BLOCK, len(packed), addr) == 1, '分块异常。')
    reader.flash_defl_block(packed, 0)
    reader.flash_defl_finish(reboot=False)
    require(reader.read_flash(addr, BLOCK) == data, f'扇区 {addr:#x} 读回失败。')


def verify(reader, expected, board):
    require(fingerprint(reader) == board and matches(reader, expected), '整片校验失败。')
    require(reader.flash_md5sum(START, END-START) == md5(expected[START:END]).hexdigest(),
            '应用分区校验失败。')


def restore_plan(current, original, folder):
    # Recompute every address from a verified base. Never use addresses from disk.
    layout(current, scenes=False)
    target, allowed = generate(original)
    repaired = current[:START] + original[START:END] + current[END:]
    todo = changes(current, repaired)
    require(set(todo).issubset(allowed), '应用含补丁范围外的变化，可能已 OTA，停止恢复。')
    partial = []
    for addr in todo:
        if current[addr:addr+BLOCK] != target[addr:addr+BLOCK]:
            partial.append(addr)
    if partial:
        require((folder/'started').is_file() and (folder/'started').read_bytes() == RC7.encode(), '未知应用且无本次写入记录。')
        for addr in partial:
            require((folder/f'touch-{addr:x}').is_file(), '异常扇区没有对应的写入记录。')
    return repaired, todo


def check_live(reader, board, raw, offsets):
    require(fingerprint(reader) == board and matches(reader, raw), '设备或全片内容已变化。')
    verify_blocks = sorted({addr+step for addr in offsets for step in (-BLOCK, 0, BLOCK)})
    for addr in verify_blocks:
        require(reader.read_flash(addr, BLOCK) == raw[addr:addr+BLOCK],
                '待写扇区或相邻扇区二次读取不一致。')


def restore(reader, board, current, folder):
    original = load(folder, board)
    repaired, todo = restore_plan(current, original, folder)
    check_live(reader, board, current, todo)
    if todo and not (folder/'started').exists():
        save(folder/'started', RC7.encode())
    for i, addr in enumerate(reversed(todo), 1):
        marker = folder/f'touch-{addr:x}'
        if not marker.exists():
            save(marker, b'restore')
        sector(reader, addr, repaired[addr:addr+BLOCK], todo)
        print(f'恢复并核对 {i}/{len(todo)}')
    verify(reader, repaired, board)


def install(reader, board, folder):
    original = load(folder, board)
    expected, todo = generate(original)
    require(digest(expected[START:END]) == RC7, '目标校验失败。')
    check_live(reader, board, original, todo)
    save(folder/'started', RC7.encode())
    touched = []
    try:
        for i, addr in enumerate(todo, 1):
            save(folder/f'touch-{addr:x}', b'install')
            touched.append(addr)
            sector(reader, addr, expected[addr:addr+BLOCK], todo)
            print(f'写入并核对 {i}/{len(todo)}')
        verify(reader, expected, board)
    except BaseException as error:
        try:
            print('写入或核对异常，正在尝试回退。请保持供电。')
        except OSError:
            pass
        try:
            require(fingerprint(reader) == board, '设备身份无法核对。')
            for addr in reversed(touched):
                sector(reader, addr, original[addr:addr+BLOCK], todo)
            verify(reader, original, board)
        except BaseException as recovery:
            raise RuntimeError(f'回退未确认。保留备份 {folder.name}，重进下载模式选 3 恢复。'
                               f'详情 {recovery}') from error
        raise RuntimeError(f'本次安装未完成。已恢复并核对写入前状态。详情 {error}') from error
