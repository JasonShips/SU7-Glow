"""CH340 transport and device-bound recovery transactions."""

import io
import json
import os
import tempfile
import zlib
from contextlib import contextmanager, redirect_stdout
from datetime import datetime
from hashlib import md5
from pathlib import Path

from patch import (
    BLOCK,
    BOOT_ORDER,
    END,
    FLASH,
    GUARD,
    META,
    RC7,
    START,
    STOCK,
    TABLE,
    TARGET,
    A,
    B,
    changes,
    digest,
    generate,
    require,
    source,
)

HOME = Path.home() / "SU7-Glow-Backups"


def save(path, data):
    with path.open("xb") as stream:
        stream.write(data)
        stream.flush()
        os.fsync(stream.fileno())
    require(path.read_bytes() == data, "本地备份读回失败。")
    if os.name == "posix":
        fd = os.open(path.parent, os.O_RDONLY)
        try:
            os.fsync(fd)
        finally:
            os.close(fd)


def archive(board, raw, root=HOME):
    root.mkdir(mode=0o700, parents=True, exist_ok=True)
    folder = Path(tempfile.mkdtemp(prefix=datetime.now().strftime("%Y%m%d-%H%M%S-"), dir=root))
    save(folder / "before.bin", raw)
    info = {"board": board, "sha256": digest(raw), "partition": digest(raw[START:END])}
    save(folder / "device.json", json.dumps(info, indent=2).encode())
    return folder


def load(folder, board):
    info = json.loads((folder / "device.json").read_bytes())
    require(info["board"] == board, "此备份属于另一台灯盒。")
    raw = (folder / "before.bin").read_bytes()
    require(
        len(raw) == FLASH
        and digest(raw) == info["sha256"]
        and digest(raw[START:END]) == info["partition"],
        "本地备份损坏，拒绝写入。",
    )
    return raw


def fingerprint(rom):
    mac = bytes(rom.read_mac())
    require(len(mac) == 6 and mac not in (bytes(6), b"\xff" * 6), "设备编号无效。")
    return digest(b"SU7-Glow/RC7/" + mac)


def inspect(rom):
    rom.connect(mode="no_reset", attempts=3)
    require(
        not rom.secure_download_mode and not rom.sync_stub_detected,
        "不是普通 ROM 下载模式。请按教程断电重进，不支持受限下载。",
    )
    require(
        rom.read_reg(rom.CHIP_DETECT_MAGIC_REG_ADDR) == rom.MAGIC_VALUE, "不是支持的经典 ESP32。"
    )
    require(rom.get_chip_spi_pads() == (0, 0, 0, 0, 0), "非默认 Flash 引脚配置，停止。")
    require(
        not rom.get_flash_encryption_enabled()
        and not rom.get_secure_boot_enabled()
        and not rom.stub_is_disabled,
        "芯片安全配置不支持，停止。请勿修改安全设置。",
    )
    return fingerprint(rom)


@contextmanager
def connect():
    import esptool
    from serial.tools.list_ports import comports

    require(esptool.__version__ == "4.14.0", "依赖版本不符，请使用随附启动器。")
    ports = [p.device for p in comports() if (p.vid, p.pid) == (0x1A86, 0x7523)]
    require(len(ports) == 1, "请只插入一个 CH340G，检查驱动、数据线和 USB 授权。")
    print("检测到 CH340G，正在尝试下载握手…")
    with esptool.ESP32ROM(ports[0], 115200) as rom:
        board = inspect(rom)
        reader = rom.run_stub()
        require(esptool.cmds.detect_flash_size(reader) == "4MB", "仅支持 4 MiB Flash。")
        reader.flash_set_parameters(FLASH)
        require(
            reader.IS_STUB
            and reader.FLASH_SECTOR_SIZE == BLOCK
            and reader.FLASH_WRITE_SIZE == 16384
            and fingerprint(reader) == board,
            "芯片或写入能力不匹配。",
        )
        yield reader, board


def matches(reader, data):
    return reader.flash_md5sum(0, FLASH) == md5(data).hexdigest()


def read_all(reader, title):
    buf = bytearray()
    for addr in range(0, FLASH, 65536):
        chunk = reader.read_flash(addr, 65536)
        require(len(chunk) == 65536, "串口读取不足。")
        buf.extend(chunk)
        print(f"\r{title}  {len(buf) * 100 / FLASH:5.1f}%", end="", flush=True)
    print()
    return bytes(buf)


def check(reader, board, raw):
    require(
        reader.IS_STUB
        and reader.FLASH_SECTOR_SIZE == BLOCK
        and reader.FLASH_WRITE_SIZE == 16384
        and fingerprint(reader) == board
        and len(raw) == FLASH
        and matches(reader, raw),
        "灯盒身份或全片内容变化，无法继续。",
    )


def capture(reader, board, root=HOME):
    raw = read_all(reader, "第一次读取")
    require(
        raw[:1] * FLASH != raw and read_all(reader, "第二次核对") == raw, "两次读取不一致，停止。"
    )
    check(reader, board, raw)
    folder = archive(board, raw, root)
    print("双读一致，备份已保存到", folder)
    return folder, raw


def legacy_stock(folder, reader, board):
    """Accept the old two-read research archive only if it records this chip."""
    info = json.loads((folder / "report.json").read_bytes())
    require(
        info.get("board") == digest(bytes(reader.read_mac())) and fingerprint(reader) == board,
        "缺少同机身份凭据或设备不同。",
    )
    raw = (folder / "read1.bin").read_bytes()
    require(
        source(raw) == STOCK
        and raw == (folder / "read2.bin").read_bytes()
        and info["both_sha256"] == [digest(raw)] * 2,
        "原始备份未通过双份核对。",
    )
    return raw


def import_stock(folder, reader, board, root=HOME):
    return archive(board, legacy_stock(folder, reader, board), root)


def allowed(k):
    return k % BLOCK == 0 and (A <= k < END or k in (*BOOT_ORDER, META, META + BLOCK))


def sector(reader, board, k, data):
    require(
        allowed(k)
        and len(data) == BLOCK
        and reader.IS_STUB
        and reader.FLASH_SECTOR_SIZE == BLOCK
        and reader.FLASH_WRITE_SIZE == 16384
        and fingerprint(reader) == board,
        "写入范围或身份错误。",
    )
    packed = zlib.compress(data, 9)
    require(len(packed) <= reader.FLASH_WRITE_SIZE, "压缩分块过大。")
    # esptool normally prints a separate line for every compressed sector.
    with redirect_stdout(io.StringIO()):
        blocks = reader.flash_defl_begin(BLOCK, len(packed), k)
    require(blocks == 1, "压缩分块异常。")
    reader.flash_defl_block(packed, 0)
    reader.flash_defl_finish(reboot=False)
    require(reader.read_flash(k, BLOCK) == data, f"扇区 {k:#x} 读回不符。")


def resume_ok(current, original, board, root):
    """Recover a torn write only on the same snapshot and within journaled pages.
    The journal never supplies bytes or addresses to the writer.
    """
    if not root.is_dir():
        return False
    for folder in root.iterdir():
        if (
            folder.is_symlink()
            or not (folder / "transaction.json").is_file()
            or (folder / "done").exists()
        ):
            continue
        try:
            log = json.loads((folder / "transaction.json").read_bytes())
            before = load(folder, board)
            if log["base"] != digest(before) or log["restore"] != digest(original):
                continue
            # A boot between attempts can change NVS. Compare only code and
            # selection here. Never write those unrelated runtime changes.
            diff = [
                k
                for k in changes(before, current)
                if BLOCK <= k < 0x9000 or META <= k < META + 2 * BLOCK or A <= k < END
            ]
            if not diff or not all(allowed(k) for k in diff):
                continue
            for k in diff:
                mark = (folder / f"touch-{k:x}").read_bytes()
                if mark != digest(before[k : k + BLOCK]).encode():
                    break
            else:
                return True
        except (OSError, ValueError, KeyError, TypeError):
            continue
    return False


def recognized(raw):
    import struct

    from patch import OLD, layout

    if digest(raw[BLOCK:0x8000]) != GUARD:
        try:
            layout(raw, scenes=False)
        except ValueError:
            return False
        return digest(raw[A:B]) == OLD and digest(raw[B:END]) in (RC7, STOCK)
    # After a subsequent OTA the other slot may be partially overwritten.
    # Require at least one complete known Glow slot with a matching record.
    for index, slot in enumerate((raw[A:B], raw[B:END])):
        offset = META + index * BLOCK
        seq, tag, inv, version, chk, pad, state, crc = struct.unpack_from("<8I", raw, offset)
        if (
            seq >= 5
            and seq != 0xFFFFFFFF
            and ((seq - 1) & 1) == index
            and tag == 0x39574C47
            and inv == 0xFFFFFFFF - seq
            and chk == 0xFFFFFFFF - version
            and pad == 0xFFFFFFFF
            and state in (0x7FFFFFFF, 3, 2)
            and crc == zlib.crc32(raw[offset : offset + 4], 0xFFFFFFFF)
            and version == 13
            and digest(slot) == TARGET
        ):
            return True
    return False


def recovery(raw, original, board, root=HOME):
    source(original)
    require(len(raw) == FLASH and digest(raw[0x8000:0x9000]) == TABLE, "分区表不同，拒绝恢复。")
    require(
        recognized(raw) or resume_ok(raw, original, board, root),
        "当前固件未知，也没有匹配的中断记录。",
    )
    target = bytearray(raw)
    for lo, hi in [(A, END), (META, META + 2 * BLOCK), (BLOCK, 0x8000)]:
        target[lo:hi] = original[lo:hi]
    # Restore the legacy active application first, then its selection before
    # overwriting slot A. User settings, partition table and RF data stay live.
    order = [*range(B, END, BLOCK), META + BLOCK, META, *range(A, B, BLOCK), *BOOT_ORDER]
    todo = set(changes(raw, target))
    require(todo.issubset(order), "不在恢复范围。")
    return bytes(target), [k for k in order if k in todo]


def transact(reader, board, folder, target, order, restore, installing):
    original = load(folder, board)
    source(restore)
    if installing:
        require(
            original == restore and (target, order) == generate(original, target[A:B]),
            "安装计划不匹配。",
        )
    else:
        require(
            (target, order) == recovery(original, restore, board, folder.parent), "恢复计划不匹配。"
        )
    require(
        set(order) == set(changes(original, target))
        and len(order) == len(set(order))
        and all(allowed(k) for k in order),
        "写入清单不匹配。",
    )
    require(order, "已经是选定的版本，不需要写入。")
    check(reader, board, original)
    require(reader.read_flash(BLOCK, 0xE000) == original[BLOCK:0xF000], "引导区复核失败。")
    save(
        folder / "transaction.json",
        json.dumps(
            {
                "base": digest(original),
                "restore": digest(restore),
                "target": digest(target),
                "action": "install" if installing else "restore",
            }
        ).encode(),
    )
    touched = []
    expected = bytearray(original)
    previous = None
    try:
        for i, k in enumerate(order, 1):
            phase = (
                "引导"
                if k in BOOT_ORDER
                else "启动记录"
                if k < A
                else "第一槽"
                if k < B
                else "第二槽"
            )
            if phase != previous:
                check(reader, board, expected)
                previous = phase
                print(f"\n正在写入并读回{phase}，请保持供电。")
            save(folder / f"touch-{k:x}", digest(original[k : k + BLOCK]).encode())
            touched.append(k)
            sector(reader, board, k, target[k : k + BLOCK])
            expected[k : k + BLOCK] = target[k : k + BLOCK]
            print(f"\r已核对 {i}/{len(order)}", end="", flush=True)
        print()
        check(reader, board, target)
        require(reader.read_flash(BLOCK, 0xE000) == target[BLOCK:0xF000], "引导或启动记录异常。")
    except BaseException as cause:
        try:
            print("\n写入异常，正在尝试撤销本次改动。保持供电，不要拔线。", flush=True)
        except OSError:
            pass
        try:
            for k in reversed(touched):
                sector(reader, board, k, original[k : k + BLOCK])
            check(reader, board, original)
        except BaseException as failure:  # noqa: BLE001 - preserve the original failure
            raise RuntimeError(
                f"回退未确认。保留 {folder}，重新进入下载模式选恢复。{failure}"
            ) from cause
        raise RuntimeError("操作中断，已回到操作前的内容并核对全片。") from cause
    try:
        save(folder / "done", digest(target).encode())
    except (OSError, ValueError):
        print("整片已核对，但无法保存完成标记。请保留备份，不要重复刷写。")


def install(reader, board, folder, slot):
    original = load(folder, board)
    target, order = generate(original, slot)
    transact(reader, board, folder, target, order, original, True)


def restore(reader, board, folder, selected):
    before = load(folder, board)
    original = load(selected, board)
    target, order = recovery(before, original, board, folder.parent)
    transact(reader, board, folder, target, order, original, False)
