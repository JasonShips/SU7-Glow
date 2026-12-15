"""Capture only ESP boot markers from the bench RX lead. Never send serial data."""
from pathlib import Path
import os
import re
import time


def markers(line):
    # Avoid forwarding arbitrary serial payloads or network identifiers.
    if match := re.search(rb'rst:0x([a-f0-9]{1,2})\s*\(([A-Z0-9_]{1,36})\)', line, re.I):
        reason = match[2].decode().upper()
        kind = {'POWERON_RESET': '上电复位', 'SW_RESET': '软件复位',
                'SW_CPU_RESET': '软件复位'}.get(reason, '其他复位')
        yield f'{kind} 0x{int(match[1],16):x}'
    if match := re.search(rb'Loaded app from partition at offset 0x([0-9a-f]+)\b', line, re.I):
        slot = {0x10000: '第一槽', 0x170000: '第二槽'}.get(int(match[1], 16), '未知分区')
        yield f'引导已加载{slot}'
    if match := re.search(rb'MIIO APP VER:\s*([0-9._]{3,24})\b', line):
        yield '原厂底包 ' + match[1].decode()
    if re.search(rb'Guru Meditation|abort\(|assert failed|invalid header|digest mismatch|flash read err|brownout detector was triggered', line, re.I):
        yield '检测到启动或运行异常'


def main():
    from serial import Serial, SerialException
    from serial.tools.list_ports import comports

    ports = [p.device for p in comports() if (p.vid,p.pid)==(0x1a86,0x7523) and p.device.startswith('/dev/cu.')]
    if len(ports) != 1:
        raise SystemExit('未找到唯一的 CH340 串口，没有打开设备。')
    os.umask(0o077)
    out = Path(__file__).resolve().parents[2]/'private'/'boot-observer'
    out.mkdir(mode=0o700, parents=True, exist_ok=True)
    port = Serial(port=None, baudrate=115200, timeout=0.2, exclusive=True)
    port.port = ports[0]
    port.dtr = port.rts = False
    filename = out/time.strftime('%Y%m%d-%H%M%S.log')
    with filename.open('x') as log:
        start = time.monotonic()
        def emit(text):
            item = f'{time.strftime("%H:%M:%S")}  +{time.monotonic()-start:6.1f} 秒  {text}'
            print(item, flush=True)
            print(item, file=log, flush=True)

        seen = False
        line = b''
        try:
            port.open()
            emit('开始监听，最长 10 分钟。仅记录启动标记，按 Control+C 可停止。')
            while time.monotonic()-start < 600:
                data = port.read(2048)
                if not data:
                    continue
                *lines, line = (line+data).split(b'\n')
                line = line[-512:]
                for row in lines:
                    for item in markers(row):
                        seen = True
                        emit(item)
        except KeyboardInterrupt:
            emit('用户结束监听。')
        except (SerialException,OSError):
            emit('串口无法打开或已断开。')
        finally:
            port.close()
            if not seen:
                emit('没有捕获到启动标记。仅凭这一项无法判定是否重启。')
            emit('监听结束。')
            print('记录文件', filename)


if __name__ == '__main__':
    main()
