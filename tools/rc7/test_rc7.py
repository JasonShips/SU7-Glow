"""Local simulation only. Optionally set GLOW_BACKUP to a private, supported dump."""
import contextlib
import io
from hashlib import md5
import os
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch as mock
import zlib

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
        return bytes(self.raw[addr:addr+size])

    def flash_md5sum(self, addr, size):
        return md5(self.raw[addr:addr+size]).hexdigest()

    def flash_defl_begin(self, size, compressed, addr):
        if size != 4096 or compressed > self.FLASH_WRITE_SIZE or addr % size:
            raise AssertionError('bad extent')
        self.writes.append(addr)
        self.raw[addr:addr+4096] = b'\xff'*4096
        return 1

    def flash_defl_block(self, data, seq):
        chunk = zlib.decompress(data)
        if seq or len(chunk) != 4096:
            raise AssertionError('bad block')
        addr = self.writes[-1]
        if self.fail == addr:
            self.fail = None
            self.raw[addr:addr+self.progress] = chunk[:self.progress]
            raise OSError('simulated interrupted write')
        self.raw[addr:addr+4096] = chunk

    def flash_defl_finish(self, reboot):
        if reboot:
            raise AssertionError('unexpected reboot')


class Kit(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.raw = bytes(range(256))*(patch.FLASH//256)
        self.flash = Flash(self.raw)
        self.board = device.fingerprint(self.flash)
        self.folder = device.archive(self.board, self.raw, self.root)
        log = contextlib.redirect_stdout(io.StringIO())
        log.__enter__()
        self.addCleanup(log.__exit__, None, None, None)

    def test_reject(self):
        self.assertEqual(len(patch.sections()), 17)
        with self.assertRaises(ValueError):
            device.install(self.flash, self.board, self.folder)
        with self.assertRaises(ValueError):
            device.load(self.folder, 'other')
        with self.assertRaises(ValueError):
            patch.generate(b'wrong')
        with self.assertRaises(ValueError):
            patch.patch(bytes(patch.END-patch.START))
        (self.folder/'before.bin').write_bytes(b'corrupt')
        with self.assertRaises(ValueError):
            device.load(self.folder, self.board)
        self.assertFalse(self.flash.writes)

    def test_scope(self):
        with self.assertRaises(ValueError):
            device.sector(self.flash, 0, bytes(4096), [0])
        with self.assertRaises(ValueError):
            device.sector(self.flash, patch.START, bytes(4096), [])
        self.assertFalse(self.flash.writes)

    def test_default(self):
        with mock('builtins.input', side_effect=['', '']), mock.object(device, 'connect') as link, \
                mock.object(device, 'capture', return_value=(self.folder, self.raw)), \
                mock.object(glow, 'describe', return_value=True), mock.object(device, 'install') as write, \
                mock('sys.argv', ['glow.py']):
            link.return_value.__enter__.return_value = (self.flash, self.board)
            glow.main()
            link.assert_called_once()
            write.assert_not_called()

    def test_protected(self):
        for field in ['secure_download_mode', 'sync_stub_detected', 'stub_is_disabled',
                      'get_flash_encryption_enabled', 'get_secure_boot_enabled']:
            class Rom:
                MAGIC_VALUE = CHIP_DETECT_MAGIC_REG_ADDR = 1
                secure_download_mode = sync_stub_detected = stub_is_disabled = False
                def connect(self, **kw): pass
                def read_reg(self, addr): return 1
                def get_flash_encryption_enabled(self): return False
                def get_secure_boot_enabled(self): return False
            rom = Rom()
            setattr(rom, field, (lambda: True) if field.startswith('get_') else True)
            with self.assertRaises(ValueError):
                device.inspect(rom)

    def test_rollback_without_backup_image(self):
        addr = patch.START+0x1000
        goal = self.raw[:addr]+bytes(4096)+self.raw[addr+4096:]
        with mock.object(device, 'generate', return_value=(goal, [addr])), \
                mock.object(device, 'RC7', patch.digest(goal[patch.START:patch.END])):
            self.flash.fail = addr
            with self.assertRaisesRegex(RuntimeError, '已恢复'):
                device.install(self.flash, self.board, self.folder)
            self.assertEqual(self.flash.writes, [addr, addr])
            self.assertTrue(self.flash.raw == self.raw)

    @unittest.skipUnless(os.getenv('GLOW_BACKUP'), 'optional local hardware fixture')
    def test_exact_backup(self):
        raw = Path(os.environ['GLOW_BACKUP']).read_bytes()
        expected, todo = patch.generate(raw)
        reader = Flash(raw)
        folder, _ = device.capture(reader, self.board, self.root)
        device.install(reader, self.board, folder)
        self.assertTrue(reader.raw == expected)
        self.assertEqual(reader.writes, todo)
        with self.assertRaises(ValueError):
            patch.generate(expected)
        for offset in (0x8000, 0xd000, patch.START, 0x3fc000):
            bad = bytearray(raw)
            bad[offset] ^= 1
            with self.assertRaises(ValueError):
                patch.generate(bytes(bad))
        # The last test may flip the active scene page header or create another page.
        reader.raw[0x9000] ^= 1
        device.restore(reader, self.board, bytes(reader.raw), folder)
        self.assertTrue(reader.raw[0x9000] == (raw[0x9000] ^ 1))
        self.assertTrue(reader.raw[patch.START:patch.END] == raw[patch.START:patch.END])
        bad = bytearray(raw)
        bad[patch.START] ^= 1
        with self.assertRaises(ValueError):
            device.restore_plan(bytes(bad), raw, folder)
        for addr in todo:
            for count in (0, 2048, 4096):
                # Reuse a verified plan here. Exercise the actual transaction on each fault.
                r = Flash(raw, addr, count)
                with tempfile.TemporaryDirectory(dir=self.root) as unique:
                    task = Path(unique)
                    for name in ('device.json','before.bin'):
                        os.link(folder/name, task/name)
                    with mock.object(device, 'generate', return_value=(expected, todo)):
                        with self.assertRaisesRegex(RuntimeError, '已恢复'):
                            device.install(r, self.board, task)
                    self.assertTrue(r.raw == raw)
            interrupted = expected[:addr]+b'\xff'*4096+raw[addr+4096:]
            repair, scope = device.restore_plan(interrupted, raw, folder)
            self.assertTrue(repair == raw and set(scope).issubset(todo))
        # Simulate losing the cable mid-write and reconnecting to the ROM.
        cutoff = todo[len(todo)//2]
        disconnected = Flash(raw, cutoff)
        actual = disconnected.flash_defl_begin
        def drop(*args):
            if cutoff in disconnected.writes:
                raise OSError('disconnected')
            return actual(*args)
        with tempfile.TemporaryDirectory(dir=self.root) as fresh:
            task = device.archive(self.board, raw, Path(fresh))
            with mock.object(disconnected, 'flash_defl_begin', side_effect=drop):
                with self.assertRaisesRegex(RuntimeError, '回退未确认'):
                    device.install(disconnected, self.board, task)
            current = bytes(disconnected.raw)
            device.restore(disconnected, self.board, current, task)
            self.assertTrue(disconnected.raw == raw)


if __name__ == '__main__':
    unittest.main(verbosity=2)
