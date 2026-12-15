"""Interactive bench assistant. No unattended serial write mode."""

import os
import secrets
import struct
import subprocess
import sys
import time
from pathlib import Path

import base
import box_id
import device
from patch import FLASH, SOURCES, STOCK, TARGET, application, generate, require, source


def check_status(ip):
    box = box_id.read_id(ip)
    replies = []
    for op in (1, 6):
        token = secrets.randbelow(0xFFFFFFFF) + 1
        request = struct.pack("<4I", 0x394F4C47, op, token, 0)
        data = box_id.request(ip, 48633, request, 64)
        require(len(data) == 64 and data[:16] == request, "升级服务回复不匹配。")
        version, status, value, slot = struct.unpack_from("<4I", data, 16)
        require(
            version == 13 and slot in (0, 1) and data[32:].hex() == TARGET,
            "这台灯盒没有返回已知的 RC13 应用摘要，请用 App 查询版本。",
        )
        replies.append((status, value, slot))
    require(replies[0][2] == replies[1][2] and box_id.read_id(ip) == box, "设备或分区发生变化。")
    return box, replies


def confirm():
    ip = box_id.address(input("输入这台灯盒的局域网 IPv4 地址 > "))
    until = time.monotonic() + 150
    while True:
        try:
            box, (live, history) = check_status(ip)
            if live[:2] == (0, 0) and history[:2] == (1, 13):
                print(f"此地址的灯盒已确认 RC13 · 第 {live[2] + 1} 槽 · 应用摘要一致。")
                print("请核对设备编号，在 App「我的 → 设备绑定」输入", box)
                return
            if history[0] != 2:
                print("尚未确认。请在 App 查看启动记录，不要重复安装。")
                return
        except OSError:
            pass
        if time.monotonic() >= until:
            print("未收到确认。检查原 Wi-Fi 和地址，可能已回退。先不要重复安装。")
            return
        print("等待灯盒上线和自检… 按 Ctrl+C 可停止查询。", flush=True)
        time.sleep(3)


def choose(reader, board, current, latest):
    options = []
    for folder in sorted(latest.parent.iterdir(), reverse=True):
        if folder == latest or folder.is_symlink() or not folder.is_dir():
            continue
        try:
            raw = device.load(folder, board)
            src = source(raw)
            _, todo = device.recovery(current, raw, board, latest.parent)
            if todo and src not in [s for s, _ in options]:
                options.append((src, folder))
        except (OSError, ValueError, KeyError, TypeError):
            continue
    # Optional local reference to a pre-kit, independently double-read backup.
    # Nothing from this reference is included in the distribution.
    reference = Path.home() / ".su7-glow" / "legacy-stock.txt"
    if not any(src == STOCK for src, _ in options) and reference.is_file():
        try:
            legacy = Path(reference.read_text(encoding="utf-8").strip())
            stock = device.legacy_stock(legacy, reader, board)
            _, todo = device.recovery(current, stock, board, latest.parent)
            if todo:
                options.append((STOCK, device.archive(board, stock, latest.parent)))
        except (OSError, ValueError, KeyError, TypeError):
            pass
    options.sort(key=lambda item: item[0] != STOCK)
    for i, (src, folder) in enumerate(options, 1):
        print(i, "恢复原厂 0199" if src == STOCK else "退回 RC7（非原厂）", folder.name)
    if not any(src == STOCK for src, _ in options):
        print("没有可用的同机原厂恢复点。RC7 备份只能退回 RC7。")
    print("M  选择其他位置的同机备份文件夹")
    op = input("选择恢复点，回车取消 > ").strip().upper()
    if op == "M":
        text = input("拖入含 device.json 或旧双读 report.json 的目录 > ").strip()
        if not text:
            return
        folder = base.path_from(text)
        if not (folder / "device.json").is_file():
            folder = device.import_stock(folder, reader, board, latest.parent)
        raw = device.load(folder, board)
        return source(raw), folder
    if op in [str(i + 1) for i in range(len(options))]:
        return options[int(op) - 1]


def serial(op):
    slot = None
    if op == "2":
        data = base.obtain()
        if not data:
            return
        slot = application(data)
        print("RC13 已生成，应用 SHA-256 一致。请确保灯盒已配网，原 Wi-Fi 可用。")
    print("只接已离车、断开灯带的备用盒。按接线图进下载模式，松开 TP9，保持原厂供电。")
    if input("已就绪按回车，其他输入取消 > ").strip():
        return
    with device.connect() as (reader, board):
        folder, raw = device.capture(reader, board)
        if op == "1":
            print("只读检查通过。可从", SOURCES[source(raw)], "直装 RC13。本次没有写入。")
            return
        if op == "2":
            _, todo = generate(raw, slot)
            src = source(raw)
            print(f"{SOURCES[src]} → RC13 · {len(todo)} 个扇区 · 保留第二槽用于首次回退。")
            if src != STOCK:
                print("本次自动备份是 RC7。要恢复原厂，请另存同机原厂 0199 备份。")
            print("这是离线测试版。将改写第一槽、二级引导和启动记录，断电可能导致无法启动。")
            print("米家升级停用，所有来源的 3.10 关灯请求将被忽略。局域网灯控无认证，禁止上路。")
            if input("确认接受风险且供电稳定，输入 RC13 安装，回车取消 > ").strip() != "RC13":
                print("已取消，未写入。")
                return
            device.install(reader, board, folder, slot)
            print("RC13 已写入并核对全片，尚未确认运行。")
        else:
            selected = choose(reader, board, raw, folder)
            if not selected:
                return
            src, backup = selected
            original = device.load(backup, board)
            _, todo = device.recovery(raw, original, board, folder.parent)
            require(todo, "已是该版本，未写入。")
            print(f"即将恢复到 {SOURCES[src]}，使用 {backup.name}，共 {len(todo)} 个扇区。")
            print("恢复引导、双应用槽和启动记录。保留当前配网及配置数据。断电可能导致无法启动。")
            if input("输入 RESTORE 确认恢复，回车取消 > ").strip() != "RESTORE":
                print("已取消，未写入。")
                return
            device.restore(reader, board, folder, backup)
            print("已恢复到", SOURCES[src], "，全片核对通过，仍需重启验证。")
    print("两端断电，拆掉串口，确认 TP9 已松开。等 5 秒再用原厂 Type-C 上电。")
    if op == "2":
        print("首次自检需要原 Wi-Fi。稍后可用菜单 5 或 App「我的 → 固件升级 → 查询版本」确认。")
        if input("已上电，输入 5 继续查询，回车退出 > ").strip() == "5":
            confirm()


def main():
    print(" SU7 Glow    RC13 安装助手    ·    车外台架测试版\n")
    print(" 1   只备份和检查兼容性（默认）")
    print(" 2   一键安装 RC13，自动双读备份")
    print(" 3   恢复原厂或退回 RC7")
    print(" 4   准备 0210 底包 / 离线预演")
    print(" 5   查询 RC13 自检和绑定编号（Wi-Fi）\n 0   退出")
    op = input("\n请选择 > ").strip() or "1"
    if op == "0":
        return
    if op == "5":
        return confirm()
    if op == "4":
        data = base.obtain()
        if data:
            slot = application(data)
            print("RC13 应用校验通过。未连接串口。")
            name = input("可选，拖入同机 4 MiB 备份预演，直接回车结束 > ").strip()
            if name:
                path = base.path_from(name)
                require(path.stat().st_size == FLASH, "备份大小错误。")
                raw = path.read_bytes()
                target, order = generate(raw, slot)
                repaired, _ = device.recovery(target, raw, None)
                require(repaired == raw, "恢复预演失败。")
                print(SOURCES[source(raw)], "→ RC13 → 原版本，离线一致。安装扇区数", len(order))
        return
    require(op in ("1", "2", "3"), "无效选项。")
    from start import prepare

    python = prepare()
    # Let the worker finish rolling back if both processes receive Ctrl+C.
    child = subprocess.Popen([str(python), str(Path(__file__).resolve()), op])
    while True:
        try:
            code = child.wait()
            break
        except KeyboardInterrupt:
            print("等待串口助手安全结束，请勿切断电源。")
    raise SystemExit(code)


def run():
    os.umask(0o077)
    try:
        if __name__ == "__main__" and sys.argv[1:] in (["1"], ["2"], ["3"]):
            serial(sys.argv[1])
        else:
            main()
    except (EOFError, KeyboardInterrupt):
        sys.exit("操作已取消。若已开始写入，请先核对恢复状态。")
    except Exception as exc:  # noqa: BLE001 - interactive entry point
        sys.exit(f"已停止。{exc}\n请保留备份。如需重新连串口，先断电重进下载模式。")


if __name__ == "__main__":
    run()
