"""Exact-match, offline RC13 first installation. No serial ports and no network access."""

import json
import zlib
from hashlib import sha256
from pathlib import Path
from struct import pack, unpack_from

FLASH = 4 * 1024 * 1024
BLOCK = 4096
START, END = 0x170000, 0x2D0000
STOCK = "b2d3a8b7259b6f9225dc6ee97d853f9daace51162b4170593351e5fa3151a682"
RC7 = "4423543edd3b417ef27a3f1e54530aabdeb19adf71bdb74cd46c4c07361f45b2"
BOOT = "e910656d16fa4df7dfb0ba64a272b913ff2ce530a3a8ee1bfb6f4912b3aecda9"
OTA = "d87f71d753ecba7b9ba7c30a85b12bd162e195fc2955fb117efbc06690f07ccd"
SLOTS = {
    25: "0bee00f4412778ec57c925dc4a1a0e14839cd580a97f24d828986ea46a6e4338",
    26: "7a840e37d942a0a2e7aa44d3084f66f8247cd543b99c4f7b2986a16346975429",
}


def require(ok, reason):
    if not ok:
        raise ValueError(reason)


def digest(data):
    return sha256(data).hexdigest()


def layout(raw, scenes=True):
    require(len(raw) == FLASH, "需要完整的 4 MiB 备份。")
    require(digest(raw[0x1000:0x9000]) == BOOT, "引导程序或分区表不匹配。")
    require(digest(raw[0xD000:0xF000]) == OTA, "启动记录非 0199 或 RC7，拒绝覆盖。")
    if not scenes:
        return
    pages = [
        raw[i : i + BLOCK]
        for i in range(0x3FC000, 0x3FF000, BLOCK)
        if raw[i : i + BLOCK] != b"\xff" * BLOCK
    ]
    require(len(pages) == 1 and pages[0][:4] == bytes.fromhex("00001000"), "灯效记录页不同。")
    page = pages[0]
    end = (len(page.rstrip(b"\xff")) + 3) & ~3
    found = {}
    while end > 4:
        key, size = unpack_from("<HH", page, end - 4)
        offset = end - 4 - (size & 0x7FFF)
        require(offset >= 4 and offset % 4 == 0, "灯效记录损坏。")
        if key in SLOTS:
            found.setdefault(key, digest(page[offset : end - 4]) if size == 100 else None)
        end = offset
    require(found == SLOTS, "灯效槽 3 或 4 与测试版不匹配。")


A, B, META = 0x10000, START, 0xD000
BOOT_ORDER = (0x7000, 0x6000, 0x4000)
TABLE = "6b4bf897f39d3e294809b3c4fe1a86f6385b58ae7de9a9f0585c1b8d37673af1"
GUARD = "1c01bed296b8579326db5a84f7b378da6e26e5cae3efc89b268583f89a242e8e"
OLD = "6dc8a3a02b1760c90d5ca4003b49d7281bfafe383ede978d18871b01a7a72e39"
TARGET = "aaab2ee0dd61a079482c33a4bdfc625649adf9c125d227127a95e78baa59c54c"
OEM = "d506c99ddfd1cd79ae458f5d90a38789bafaa49bc4480a523148132d9bba31c9"
EDITS = "5f8227d7c3366a188e7f493a5624222c5377da2ff08cff57b4be2ef65aed09f6"
SOURCES = {STOCK: "原厂 0199", RC7: "RC7"}
OEM_SIZE = 1399780


def source(raw):
    require(len(raw) == FLASH, "需要 4 MiB 全片备份。")
    if digest(raw[BLOCK:0x8000]) == GUARD:
        raise ValueError("已有 Glow 双槽引导。请在 App 查询状态，勿重复安装。")
    layout(raw)
    require(digest(raw[A:B]) == OLD, "旧副本与验证样本不同。")
    src = digest(raw[B:END])
    require(src in SOURCES, "不支持此应用。仅接受已核对的原厂 0199 或 RC7。")
    return src


def apply(data, section, offset, extra, size, expected):
    raw = Path(__file__).with_name("edits.json").read_bytes().replace(b"\r\n", b"\n")
    require(digest(raw) == EDITS, "补丁文件损坏，请重新解压。")
    buf = bytearray((data[:offset] + bytes(extra) + data[offset:])[:size].ljust(size, b"\xff"))
    end = 0
    for i, hexdata in json.loads(raw)[section]:
        block = bytes.fromhex(hexdata)
        require(end <= i and i + len(block) <= size, "补丁越界。")
        end = i + len(block)
        buf[i:end] = block
    require(len(buf) == size and digest(buf) == expected, "目标校验未通过。")
    return bytes(buf)


def application(data):
    require(
        len(data) == OEM_SIZE and digest(data) == OEM,
        "需要完整原厂 2.3.0_0210 下载文件，摘要不匹配。",
    )
    buf = bytearray(data)
    table = data[212880:213800]
    removed = {5, 12, 17, 19, 20, 21, 29, 35, 36, 37, 43}
    buf[212880:213800] = bytes(220) + b"".join(
        table[k * 20 : k * 20 + 20] for k in range(46) if k not in removed
    )
    return apply(bytes(buf), "app", 1332528, 14096, B - A, TARGET)


def trial():
    seq = 5
    crc = zlib.crc32(pack("<I", seq), 0xFFFFFFFF)
    return pack(
        "<8I", seq, 0x39574C47, 0xFFFFFFFF - seq, 13, 0xFFFFFFFF - 13, 0xFFFFFFFF, 0x7FFFFFFF, crc
    ).ljust(BLOCK, b"\xff")


def changes(a, b):
    require(len(a) == len(b) == FLASH, "全片长度无效。")
    return [k for k in range(0, FLASH, BLOCK) if a[k : k + BLOCK] != b[k : k + BLOCK]]


def generate(raw, slot):
    source(raw)
    require(len(slot) == B - A and digest(slot) == TARGET, "RC13 应用不匹配。")
    result = bytearray(raw)
    result[A:B] = slot
    result[BLOCK:0x8000] = apply(raw[BLOCK:0x8000], "boot", 25000, 204, 0x7000, GUARD)
    result[META : META + BLOCK] = trial()
    todo = list(range(A, B - BLOCK, BLOCK)) + list(BOOT_ORDER) + [META]
    require(changes(raw, result) == sorted(todo) and raw[B:] == result[B:], "实际改动范围异常。")
    return bytes(result), todo
