"""Optional Xiaomi QR flow. No credentials, cookies or temporary links on disk."""

import json
import queue
import re
import secrets
import shutil
import subprocess
import sys
import threading
import time
from pathlib import Path
from urllib.parse import urlsplit

from patch import OEM, OEM_SIZE, digest

HERE = Path(__file__).resolve().parent
MODEL = "xiaomi.carlight.cars1"
VERSION = "2.3.0_0210"


class DownloadError(Exception):
    pass


def check(ok, msg):
    if not ok:
        raise DownloadError(msg)


def allowed(url, roots):
    u = urlsplit(url)
    return (
        not any(ord(c) <= 32 or c == "\\" for c in url)
        and u.scheme == "https"
        and u.username is None
        and u.password is None
        and u.port in (443, None)
        and not u.fragment
        and u.hostname
        and re.fullmatch(r"[a-z0-9.-]+", u.hostname)
        and any(u.hostname == h or u.hostname.endswith("." + h) for h in roots)
    )


def sj(s, url, params=None, timeout=18):
    check(
        allowed(url, ("account.xiaomi.com",)) and urlsplit(url).hostname == "account.xiaomi.com",
        "登录域名不符。",
    )
    resp = s.get(url, params=params, timeout=timeout, allow_redirects=False)
    check(resp.status_code == 200, "Xiaomi login HTTP " + str(resp.status_code))
    return json.loads(resp.content.decode().removeprefix("&&&START&&&"))


def wait_for_scan(session, url, window):
    answer = queue.Queue()

    def poll():
        try:
            answer.put(sj(session, url, timeout=155))
        except Exception:  # noqa: BLE001 - never log session URLs
            answer.put(None)

    threading.Thread(target=poll, daemon=True).start()
    until = time.monotonic() + 160
    while window.poll() is None and time.monotonic() < until:
        try:
            value = answer.get(timeout=0.3)
        except queue.Empty:
            continue
        check(window.poll() is None and value and value.get("code") == 0, "扫码已取消或过期。")
        return value
    raise DownloadError("扫码窗口已关闭或二维码过期。")


def query():
    import requests
    from micloud import miutils

    with requests.Session() as s:
        s.trust_env = False
        s.headers["User-Agent"] = "GlowFirmwareReview/1.0 (macOS)"
        s.cookies.update({"deviceId": secrets.token_hex(8), "sdkVersion": "3.8.6"})
        login = sj(
            s, "https://account.xiaomi.com/pass/serviceLogin", {"sid": "xiaomiio", "_json": "true"}
        )
        params = {k: login[k] for k in ("_sign", "sid", "qs", "callback") if k in login}
        check(params.get("sid") == "xiaomiio" and "_sign" in params, "小米扫码登录不可用。")
        params.update(
            {
                "_group": "DEFAULT",
                "_qrsize": "320",
                "_hasLogo": "false",
                "_locale": "zh_CN",
                "serviceParam": login.get("serviceParam", ""),
                "_dc": str(int(time.time() * 1000)),
                "needTheme": "false",
                "showActiveX": "false",
                "theme": "",
                "bizDeviceType": "",
            }
        )
        qr = sj(s, "https://account.xiaomi.com/longPolling/loginUrl", params)
        check(qr.get("code") == 0 and qr.get("qr") and qr.get("lp"), "小米未返回二维码。")
        check(allowed(qr["qr"], ("account.xiaomi.com",)), "二维码来源不符。")
        img = s.get(qr["qr"], timeout=10, allow_redirects=False)
        check(
            img.status_code == 200
            and len(img.content) <= 512 * 1024
            and img.headers.get("Content-Type", "").startswith("image/"),
            "无法取得二维码。",
        )

        viewer = (
            ["swift", str(HERE / "Display.swift")]
            if sys.platform == "darwin" and shutil.which("swift")
            else [sys.executable, str(HERE / "viewer.py")]
        )
        with subprocess.Popen(viewer, stdin=subprocess.PIPE) as window:
            try:
                window.stdin.write(img.content)
                window.stdin.close()
                print("请用米家扫码确认小米账号登录。只查询此型号，不发起设备升级。", flush=True)
                auth = wait_for_scan(s, qr["lp"], window)
            finally:
                if window.poll() is None:
                    window.terminate()

        redirect = auth["location"]
        check(
            allowed(
                redirect,
                (
                    "sts.api.io.mi.com",
                    "sts.api.io.mi.com.cn",
                    "sts.api.micloud.xiaomi.net",
                    "api.io.mi.com",
                ),
            ),
            "登录回调域名不符。",
        )
        result = s.get(redirect, timeout=15, allow_redirects=False)
        check(result.cookies.get("serviceToken"), "小米账号未确认本次登录。")

        api = "https://api.io.mi.com/app/home/latest_version"
        nonce = miutils.gen_nonce()
        signed = miutils.signed_nonce(auth["ssecurity"], nonce)
        form = miutils.generate_enc_params(
            api, "POST", signed, nonce, {"data": json.dumps({"model": MODEL})}, auth["ssecurity"]
        )
        with requests.Session() as service:
            service.trust_env = False
            service.headers.update(
                {
                    "User-Agent": s.headers["User-Agent"],
                    "MIOT-ENCRYPT-ALGORITHM": "ENCRYPT-RC4",
                    "Accept-Encoding": "identity",
                    "x-xiaomi-protocal-flag-cli": "PROTOCAL-HTTP2",
                }
            )
            service.cookies.update(
                {
                    "userId": str(auth["userId"]),
                    "serviceToken": result.cookies["serviceToken"],
                    "yetAnotherServiceToken": result.cookies["serviceToken"],
                    "locale": "zh_CN",
                    "timezone": "GMT+08:00",
                }
            )
            reply = service.post(api, data=form, timeout=20, allow_redirects=False)
            check(reply.status_code == 200, "Xiaomi firmware HTTP " + str(reply.status_code))
            payload = json.loads(
                reply.content
                if reply.content.startswith(b"{")
                else miutils.decrypt_rc4(signed, reply.text)
            )
            check(
                payload.get("code") == 0 and isinstance(payload.get("result"), dict),
                "没有匹配的版本信息。",
            )
            return payload["result"]


def download(info):
    import requests

    v = info.get("version", "")
    if re.fullmatch(r"[0-9._]{1,20}", str(v)):
        print("小米返回的版本为", v, flush=True)
    check(v == VERSION, "小米未返回指定 0210。已拒绝其他版本，请导入之前保留的文件。")
    url = info.get("safe_url") or info.get("url") or ""
    check(
        allowed(url, ("mi.com", "mi-img.com", "xiaomi.com", "xiaomi.net", "mifile.cn", "miui.com")),
        "未取得受信的小米 HTTPS 下载地址。",
    )
    with requests.Session() as cdn:
        cdn.trust_env = False
        with cdn.get(url, stream=True, timeout=35, allow_redirects=False) as r:
            check(r.status_code == 200, "Xiaomi CDN HTTP " + str(r.status_code))
            blob = r.raw.read(OEM_SIZE + 1)
    check(len(blob) == OEM_SIZE and digest(blob) == OEM, "下载文件与已核对的 0210 不同。")
    return blob


def fetch():
    # Never stringify network exceptions. They may contain session URLs.
    try:
        return download(query())
    except DownloadError:
        raise
    except Exception:  # noqa: BLE001 - never log session URLs
        raise DownloadError("扫码已取消、网络异常或小米接口不可用。可改用本地文件。") from None
