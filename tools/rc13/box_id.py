"""Read the public hello ID of one user-selected Glow box. No discovery or writes."""

import secrets
import socket
from ipaddress import IPv4Address, IPv4Network

NETWORKS = tuple(map(IPv4Network, ("10.0.0.0/8", "172.16.0.0/12", "192.168.0.0/16")))


def address(text):
    ip = IPv4Address(text.strip())
    if not any(ip in net for net in NETWORKS) or ip.packed[-1] in (0, 255):
        raise ValueError("仅接受单台灯盒的常用局域网 IPv4 地址，请核对路由器中的地址。")
    return str(ip)


def request(ip, port, packet, size):
    with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as client:
        client.settimeout(2)
        client.connect((ip, port))
        client.send(packet)
        return client.recv(size + 1)


def read_id(text):
    ip = address(text)
    nonce = secrets.token_bytes(2)
    status = request(ip, 48632, b"GL\x02\0\0\0" + nonce, 8)
    if (
        len(status) != 8
        or status[:4] != b"GL\x82\0"
        or status[4] > 1
        or status[5] != 0
        or status[6:] != nonce
    ):
        raise ValueError("没有收到匹配的 Glow 灯盒回复。")
    hello = request(ip, 54321, b"\x21\x31\0\x20" + b"\xff" * 28, 32)
    if len(hello) != 32 or hello[:4] != b"\x21\x31\0\x20" or hello[8:12] in (bytes(4), b"\xff" * 4):
        raise ValueError("设备编号未通过格式检查。")
    return hello[8:12].hex().upper()


if __name__ == "__main__":
    try:
        print("只查询自己已安装 Glow 的灯盒。无需接线，不扫描网络，不控制灯光。")
        value = read_id(input("输入路由器里这台灯盒的 IPv4 地址，回车查询 > "))
        print("在底盘灯 App 的「我的 → 设备绑定」输入", value)
        print("请勿公开设备编号。")
    except (EOFError, KeyboardInterrupt):
        print("已取消。")
    except OSError:
        print("未收到完整回复。检查 IP、正常上电状态和同一 Wi-Fi 下的设备互通。")
    except ValueError:
        print("地址或回复不匹配。请核对灯盒的局域网 IPv4 地址和 Glow 安装状态。")
