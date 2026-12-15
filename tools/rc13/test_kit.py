"""Offline flash simulation. Additional private fixtures are never distributed."""

import contextlib
import io
import json
import os
import struct
import tempfile
import unittest
import zlib
from hashlib import md5
from pathlib import Path
from unittest.mock import MagicMock
from unittest.mock import patch as mock

import base
import cloud
import device
import glow
import patch


class Flash:
    IS_STUB = True
    FLASH_SECTOR_SIZE = 4096
    FLASH_WRITE_SIZE = 16384

    def __init__(self, raw, fail=None, progress=2048):
        self.raw = bytearray(raw)
        self.fail = fail
        self.progress = progress
        self.writes = []

    def read_mac(self):
        return (2, 0, 0, 0, 0, 1)

    def read_flash(self, addr, size):
        return bytes(self.raw[addr : addr + size])

    def flash_md5sum(self, addr, size):
        return md5(self.raw[addr : addr + size]).hexdigest()

    def flash_defl_begin(self, size, compressed, addr):
        if size != 4096 or compressed > self.FLASH_WRITE_SIZE or addr % size:
            raise AssertionError("bad extent")
        self.writes.append(addr)
        self.raw[addr : addr + 4096] = b"\xff" * 4096
        return 1

    def flash_defl_block(self, data, seq):
        chunk = zlib.decompress(data)
        if seq or len(chunk) != 4096:
            raise AssertionError("bad block")
        addr = self.writes[-1]
        if self.fail == addr:
            self.fail = None
            self.raw[addr : addr + self.progress] = chunk[: self.progress]
            raise OSError("simulated interrupted write")
        self.raw[addr : addr + 4096] = chunk

    def flash_defl_finish(self, reboot):
        if reboot:
            raise AssertionError("unexpected reboot")


class Checks(unittest.TestCase):
    def test_rejected(self):
        for data in [b"bad", bytes(patch.OEM_SIZE)]:
            with self.assertRaises(ValueError):
                patch.application(data)
        for k in [0, 1, 0x8000, 0x9000, 0xF000, 0x10001, patch.END, patch.FLASH]:
            self.assertFalse(device.allowed(k))
        for url in [
            "https://mi.com.evil.test",
            "https://a@mi.com",
            "http://mi.com",
            "https://x.mi.com:8080",
            "https://x.mi.com\\@mi.com",
            "https://evilmi.com",
        ]:
            self.assertFalse(cloud.allowed(url, ("mi.com",)))
        self.assertTrue(cloud.allowed("https://files.mi.com/file.bin", ("mi.com",)))
        with self.assertRaises(cloud.DownloadError):
            cloud.check(False, "download")

    def test_no_write(self):
        with (
            mock("builtins.input", side_effect=["", ""]),
            mock.object(device, "connect") as link,
            mock.object(device, "capture", return_value=(None, bytes(patch.FLASH))),
            mock.object(device, "sector") as writer,
            mock("start.prepare", return_value="python3"),
            mock("subprocess.Popen") as launch,
        ):
            with self.assertRaises(SystemExit):
                glow.main()
            self.assertEqual(launch.call_args[0][0][-1], "1")
            with self.assertRaises(ValueError):
                glow.serial("1")
            link.assert_called_once()
            writer.assert_not_called()

    def test_status(self):
        def reply(ip, port, request, size):
            self.assertEqual((port, size), (48633, 64))
            state = (1, 13) if request[4] == 6 else (0, 0)
            return request + struct.pack("<4I", 13, *state, 0) + bytes.fromhex(patch.TARGET)

        with mock("box_id.read_id", return_value="test"), mock("box_id.request", side_effect=reply):
            self.assertEqual(glow.check_status("192.168.2.11")[1], [(0, 0, 0), (1, 13, 0)])
        with (
            mock("box_id.read_id", return_value="test"),
            mock("box_id.request", return_value=bytes(64)),
        ):
            with self.assertRaises(ValueError):
                glow.check_status("192.168.2.11")


@unittest.skipUnless(os.getenv("GLOW_STOCK"), "Requires private offline fixtures")
class Rehearsal(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.raw = Path(os.environ["GLOW_STOCK"]).read_bytes()
        self.oem = Path(os.environ["GLOW_BASE"]).read_bytes()
        self.slot = patch.application(self.oem)
        self.flash = Flash(self.raw)
        self.board = device.fingerprint(self.flash)
        log = contextlib.redirect_stdout(io.StringIO())
        log.__enter__()
        self.addCleanup(log.__exit__, None, None, None)

    def capture(self):
        return device.capture(self.flash, self.board, self.root)[0]

    def test_roundtrip(self):
        for name in ("GLOW_STOCK", "GLOW_OTHER", "GLOW_RC7"):
            raw = Path(os.environ[name]).read_bytes()
            self.flash = Flash(raw)
            folder = self.capture()
            device.install(self.flash, self.board, folder, self.slot)
            after = self.flash.raw
            self.assertEqual(len(self.flash.writes), 355)
            self.assertEqual(self.flash.writes[-4:], [0x7000, 0x6000, 0x4000, 0xD000])
            self.assertEqual(after[4096:32768], Path(os.environ["GLOW_BOOT"]).read_bytes())
            self.assertEqual(after[patch.A : patch.B], Path(os.environ["GLOW_SLOT"]).read_bytes())
            self.assertEqual(after[patch.B :], raw[patch.B :])
            after[0xD018:0xD01C] = struct.pack("<I", 2)
            after[0x9000] ^= 1
            after[0x3FD030] ^= 2
            device.restore(self.flash, self.board, self.capture(), folder)
            wanted = bytearray(raw)
            wanted[0x9000] ^= 1
            wanted[0x3FD030] ^= 2
            self.assertTrue(after == wanted)

    def test_backup_and_rejection(self):
        folder = self.capture()
        with self.assertRaises(ValueError):
            device.load(folder, "another")
        (folder / "before.bin").write_bytes(bytes(patch.FLASH))
        with self.assertRaises(ValueError):
            device.install(self.flash, self.board, folder, self.slot)
        for k in (0x4000, 0x8000, 0xD000, 0xE000, 0x10000, 0x170000, 0x3FC000):
            bad = bytearray(self.raw)
            bad[k] ^= 1
            with self.assertRaises(ValueError):
                patch.generate(bytes(bad), self.slot)
        self.assertFalse(self.flash.writes)

    def test_rollback(self):
        for k in (0x12000, 0x7000, 0x4000, 0xD000):
            self.flash = Flash(self.raw, fail=k, progress=11)
            folder = self.capture()
            with self.assertRaisesRegex(RuntimeError, "回到操作前"):
                device.install(self.flash, self.board, folder, self.slot)
            self.assertTrue(self.flash.raw == self.raw)

    def test_torn_write_retry(self):
        for k in (0x11000, 0x6000, 0xD000):
            self.flash = Flash(self.raw, fail=k, progress=9)
            stock = self.capture()
            actual = device.sector

            def power_lost(*args, actual=actual):
                if self.flash.fail is None:
                    raise OSError("offline")
                actual(*args)

            with (
                mock("device.sector", side_effect=power_lost),
                self.assertRaisesRegex(RuntimeError, "回退未确认"),
            ):
                device.install(self.flash, self.board, stock, self.slot)
            self.flash.raw[0x9001] ^= 1
            before = self.capture()
            with self.assertRaises(ValueError):
                device.recovery(bytes(self.flash.raw), self.raw, "other", self.root)
            device.restore(self.flash, self.board, before, stock)
            self.flash.raw[0x9001] ^= 1
            self.assertTrue(self.flash.raw == self.raw)

    def test_post_ota_and_interrupted_restore(self):
        stock = self.capture()
        after, _ = patch.generate(self.raw, self.slot)
        self.flash = Flash(after, fail=patch.B, progress=40)
        self.flash.raw[patch.B : patch.B + 4096] = bytes(4096)
        self.flash.raw[0xD018:0xD01C] = struct.pack("<I", 2)
        self.flash.raw[0xE000:0xE020] = bytes(32)
        current = self.capture()
        actual = device.sector

        def lost(*args):
            if self.flash.fail is None:
                raise OSError("offline")
            actual(*args)

        with (
            mock("device.sector", side_effect=lost),
            self.assertRaisesRegex(RuntimeError, "回退未确认"),
        ):
            device.restore(self.flash, self.board, current, stock)
        device.restore(self.flash, self.board, self.capture(), stock)
        self.assertTrue(self.flash.raw == self.raw)

    def test_scan_and_cache(self):
        info = {"version": cloud.VERSION, "safe_url": "https://download.mi.com/fixture"}
        with (
            mock("requests.Session") as session,
            mock("cloud.query", return_value=info),
            mock("base.CACHE", self.root / "oem.bin"),
        ):
            get = session.return_value.__enter__.return_value.get
            result = get.return_value.__enter__.return_value
            result.status_code = 200
            result.raw.read.return_value = self.oem
            self.assertTrue(base.cache(cloud.fetch()) == self.oem and base.find() == self.oem)
            self.assertFalse(get.call_args.kwargs["allow_redirects"])
            for code, data in ((302, self.oem), (200, b"bad"), (200, self.oem + b"x")):
                result.status_code = code
                result.raw.read.return_value = data
                with self.assertRaises(cloud.DownloadError):
                    cloud.fetch()
            info["version"] = "2.3.0_0211"
            with self.assertRaises(cloud.DownloadError):
                cloud.fetch()
            self.assertEqual(get.call_count, 4)

    def test_legacy_import(self):
        legacy = self.root / "old"
        legacy.mkdir()
        for name in ("read1.bin", "read2.bin"):
            (legacy / name).write_bytes(self.raw)
        report = {
            "both_sha256": [patch.digest(self.raw)] * 2,
            "board": patch.digest(bytes(self.flash.read_mac())),
        }
        (legacy / "report.json").write_text(json.dumps(report))
        folder = device.import_stock(legacy, self.flash, self.board, self.root)
        self.assertTrue(device.load(folder, self.board) == self.raw)
        report.pop("board")
        (legacy / "report.json").write_text(json.dumps(report))
        with self.assertRaises(ValueError):
            device.import_stock(legacy, self.flash, self.board, self.root)

    def test_install_cancel(self):
        capture = device.capture

        def local(reader, board):
            return capture(reader, board, self.root)

        with (
            mock("base.obtain", return_value=self.oem),
            mock("device.connect") as link,
            mock("device.capture", side_effect=local),
            mock("builtins.input", side_effect=["", ""]),
        ):
            link.return_value.__enter__.return_value = (self.flash, self.board)
            glow.serial("2")
            self.assertFalse(self.flash.writes)

    def test_rc7_restore_stock(self):
        original = self.capture()
        self.flash = Flash(Path(os.environ["GLOW_RC7"]).read_bytes())
        first = self.capture()
        device.install(self.flash, self.board, first, self.slot)
        latest = self.capture()
        with mock("builtins.input", return_value="1"):
            src, chosen = glow.choose(self.flash, self.board, self.flash.raw, latest)
            self.assertEqual((src, chosen), (patch.STOCK, original))
        device.restore(self.flash, self.board, latest, original)
        self.assertEqual(patch.source(self.flash.raw), patch.STOCK)

    def test_live_identity(self):
        folder = self.capture()
        with mock.object(self.flash, "read_mac", return_value=(2, 0, 0, 0, 0, 2)):
            with self.assertRaises(ValueError):
                device.install(self.flash, self.board, folder, self.slot)
        with mock.object(self.flash, "flash_md5sum", return_value="bad"):
            with self.assertRaises(ValueError):
                device.install(self.flash, self.board, folder, self.slot)
        self.assertFalse(self.flash.writes)

    def test_cloud_full_mock(self):
        import base64
        import json

        account = "https://account.xiaomi.com/"
        reply = MagicMock()
        reply.status_code = 200
        reply.content = json.dumps(
            {
                "code": 0,
                "result": {"version": cloud.VERSION, "safe_url": "https://files.mi.com/fixture"},
            }
        ).encode()
        fake_auth = {
            "code": 0,
            "location": "https://sts.api.io.mi.com/test",
            "userId": 123,
            "ssecurity": base64.b64encode(bytes(32)).decode(),
        }
        with (
            mock("requests.Session") as sessions,
            mock("subprocess.Popen") as pop,
            mock(
                "cloud.sj",
                side_effect=[
                    {"sid": "xiaomiio", "_sign": "unused"},
                    {"code": 0, "qr": account + "qr", "lp": account + "poll"},
                    fake_auth,
                ],
            ),
        ):
            login, service, cdn = [MagicMock() for i in range(3)]
            sessions.side_effect = [login, service, cdn]
            pop.return_value.__enter__.return_value.poll.return_value = None
            img = MagicMock(status_code=200, headers={"Content-Type": "image/png"}, content=b"qr")
            callback = MagicMock(cookies={"serviceToken": "mock"})
            login.__enter__.return_value.get.side_effect = [img, callback]
            service.__enter__.return_value.post.return_value = reply
            r = cdn.__enter__.return_value.get.return_value.__enter__.return_value
            r.status_code = 200
            r.raw.read.return_value = self.oem
            self.assertTrue(cloud.fetch() == self.oem)
            self.assertFalse(cdn.__enter__.return_value.cookies.update.called)
            self.assertEqual(
                service.__enter__.return_value.post.call_args.args[0],
                "https://api.io.mi.com/app/home/latest_version",
            )

    def test_check_live_diff(self):
        reader = self.flash
        with mock.object(
            reader, "read_flash", side_effect=[b"x" * 65536] * 64 + [b"y" * 65536] * 64
        ):
            with self.assertRaises(ValueError):
                self.capture()
        self.assertFalse(reader.writes)

    def test_torn_restore_without_rc13_record(self):
        stock = self.capture()
        image, _ = patch.generate(self.raw, self.slot)
        self.flash = Flash(image, fail=0x10000, progress=41)
        start = self.capture()
        actual = device.sector

        def stop(*args):
            if self.flash.fail is None:
                raise OSError("power")
            actual(*args)

        with (
            mock("device.sector", side_effect=stop),
            self.assertRaisesRegex(RuntimeError, "回退未确认"),
        ):
            device.restore(self.flash, self.board, start, stock)
        self.assertFalse(device.recognized(self.flash.raw))
        device.restore(self.flash, self.board, self.capture(), stock)
        self.assertTrue(self.flash.raw == self.raw)

    def test_same_box_recovery_menu(self):
        ref = self.root / ".su7-glow"
        ref.mkdir()
        legacy = self.root / "archive"
        legacy.mkdir()
        for name in ("read1.bin", "read2.bin"):
            (legacy / name).write_bytes(self.raw)
        report = {
            "both_sha256": [patch.digest(self.raw)] * 2,
            "board": patch.digest(bytes(self.flash.read_mac())),
        }
        (legacy / "report.json").write_text(json.dumps(report))
        (ref / "legacy-stock.txt").write_text(str(legacy))
        target, _ = patch.generate(self.raw, self.slot)
        self.flash = Flash(target)
        current = self.capture()
        with (
            mock("glow.Path.home", return_value=self.root),
            mock("builtins.input", return_value="1"),
        ):
            src, chosen = glow.choose(self.flash, self.board, target, current)
            self.assertEqual(src, patch.STOCK)
            self.assertTrue(device.load(chosen, self.board) == self.raw)
