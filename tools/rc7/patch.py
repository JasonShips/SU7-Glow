"""Exact-match, offline RC7 patch. No serial ports and no network access."""
from functools import reduce
from hashlib import sha256
import json
from operator import xor
from pathlib import Path
from struct import pack_into, unpack_from

FLASH = 4 * 1024 * 1024
BLOCK = 4096
START, END = 0x170000, 0x2D0000
STOCK_SIZE, SHIFT, TRAILER = 0x156FD0, 2768, 1347
SPLIT = 0x144090
STOCK = 'b2d3a8b7259b6f9225dc6ee97d853f9daace51162b4170593351e5fa3151a682'
RC5 = 'f6f49e1133a72a07b6e91dd405eb69c8efa59f765bac1d9d80c6716c9be47056'
RC7 = '4423543edd3b417ef27a3f1e54530aabdeb19adf71bdb74cd46c4c07361f45b2'
SOURCES = {STOCK: '原厂', RC5: 'RC5'}
SECTIONS = '0f95adbe5e2d62cbe86e945aedd80b00dd7da68ff912339a7b4d50df9b6f94a2'
BOOT = 'e910656d16fa4df7dfb0ba64a272b913ff2ce530a3a8ee1bfb6f4912b3aecda9'
OTA = 'd87f71d753ecba7b9ba7c30a85b12bd162e195fc2955fb117efbc06690f07ccd'
SLOTS = {25: '0bee00f4412778ec57c925dc4a1a0e14839cd580a97f24d828986ea46a6e4338',
         26: '7a840e37d942a0a2e7aa44d3084f66f8247cd543b99c4f7b2986a16346975429'}


def require(ok, reason):
    if not ok:
        raise ValueError(reason)


def digest(data):
    return sha256(data).hexdigest()


def layout(raw, scenes=True):
    require(len(raw) == FLASH, '需要完整的 4 MiB 备份。')
    require(digest(raw[0x1000:0x9000]) == BOOT, '引导程序或分区表不匹配。')
    require(digest(raw[0xD000:0xF000]) == OTA, '启动槽或 OTA 记录不同，不支持此状态。')
    if not scenes:
        return
    pages = [raw[i:i+BLOCK] for i in range(0x3FC000, 0x3FF000, BLOCK)
             if raw[i:i+BLOCK] != b'\xff' * BLOCK]
    require(len(pages) == 1 and pages[0][:4] == bytes.fromhex('00001000'), '灯效记录页不同。')
    page = pages[0]
    end = (len(page.rstrip(b'\xff')) + 3) & ~3
    found = {}
    while end > 4:
        key, size = unpack_from('<HH', page, end - 4)
        offset = end - 4 - (size & 0x7FFF)
        require(offset >= 4 and offset % 4 == 0, '灯效记录损坏。')
        if key in SLOTS:
            found.setdefault(key, digest(page[offset:end-4]) if size == 100 else None)
        end = offset
    require(found == SLOTS, '灯效槽 3 或 4 与测试版不匹配。')


def sections():
    data = Path(__file__).with_name('sections.json').read_bytes().replace(b'\r\n', b'\n')
    require(digest(data) == SECTIONS, '补丁组件校验失败，请重新下载。')
    return {k: bytes.fromhex(v) for k, v in json.loads(data).items()}


def seal(buf):
    pos, checksum = 24, 0xEF
    require(buf[0] == 0xE9 and buf[1] == 7 and buf[23] == 1, '镜像头异常。')
    for _ in range(buf[1]):
        size = unpack_from('<I', buf, pos+4)[0]
        pos += 8
        checksum = reduce(xor, buf[pos:pos+size], checksum)
        pos += size
    end = STOCK_SIZE + SHIFT
    require(pos+48 == end, '镜像段长度异常。')
    buf[end-33] = checksum
    buf[end-32:end] = sha256(buf[:end-32]).digest()


def patch(part):
    src = digest(part)
    require(src != RC7, '已经是 RC7，无需再次写入。')
    require(src in SOURCES, '应用分区不兼容。版本名相同也可能是不同固件。')
    data = sections()
    buf = bytearray(part)
    if src == STOCK:
        # Move the final segment and vendor trailer using this device's bytes.
        tail = STOCK_SIZE + TRAILER
        require(part[tail:tail+SHIFT] == b'\xff' * SHIFT, '尾部没有足够的空闲空间。')
        buf[SPLIT+SHIFT:tail+SHIFT] = part[SPLIT:tail]
        pack_into('<I', buf, 0x40014, unpack_from('<I', part, 0x40014)[0] + SHIFT)
        # Preserve local registry entries in their original order.
        base = 0x34C40
        table = part[base:base+45*20]
        removed = {5, 12, 17, 19, 20, 21, 29, 35, 36, 37, 43}
        buf[base:base+len(table)] = bytes(220) + b''.join(
            table[i*20:i*20+20] for i in range(45) if i not in removed)
        for off in (0x78190, 0xB2D04):
            pack_into('<I', buf, off, 0x3FFC1610)
    for off in (0xBFA0, 0xBFAC, 0xBFB8, 0xBFC4, 0xBFD0, 0xBFF4, 0xC000, 0xC00C, 0xC018, 0xC024):
        pack_into('<I', buf, off, 0x4010E4A4)
    # Calls into the linked Glow sections.
    for off, target in ((0x7344B, 0x4010EB7C), (0x73475, 0x4010E210),
                        (0x734AF, 0x4010E210), (0x74BF3, 0x4010E1DC)):
        delta = target - (0x40090000 + (off & ~3) + 4)
        require(delta % 4 == 0 and abs(delta) < 524288, '跳转范围异常。')
        buf[off:off+3] = (0x25 | ((delta//4 & 0x3FFFF) << 6)).to_bytes(3, 'little')
    offsets = dict(direct1=0x6EBE7, direct2=0x6EC1A, pixels=0x7195A, check=0x72CD9,
                   power_setter=0x72F14, rgb=0x738EE, poll=0x75325, consume=0x75346,
                   code=0x7DBBC, side=0x7EA40, logstart=0x7F187, method=0x7F20C,
                   length=0x7F212, ack=0x7F28B, shared=0x7F2C8, nv=0x7F2F0, studio=SPLIT)
    widths = dict(code=0xA68, side=0x1AC, power_setter=60, studio=SHIFT)
    for name, off in offsets.items():
        code = data[name].ljust(widths.get(name, 0), b'\0')
        buf[off:off+len(code)] = code
    seal(buf)
    require(digest(buf) == RC7, '生成结果与已验证 RC7 不一致，停止。')
    return bytes(buf)


def changes(a, b):
    require(len(a) == len(b) == FLASH, '镜像长度错误。')
    return [i for i in range(0, FLASH, BLOCK) if a[i:i+BLOCK] != b[i:i+BLOCK]]


def generate(raw):
    layout(raw)
    source = raw[START:END]
    out = raw[:START] + patch(source) + raw[END:]
    offsets = changes(raw, out)
    require(len(offsets) == (35 if digest(source) == STOCK else 13)
            and all(START <= i < START+0x158000 for i in offsets), '写入范围异常。')
    return out, offsets
