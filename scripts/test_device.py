"""Installer regression tests. All reads, writes and resets use a RAM image."""
import contextlib
from hashlib import md5, sha256
from io import StringIO
import json
from pathlib import Path
import struct
import tempfile
import unittest
from unittest.mock import Mock, patch

import device as kit


def partition(name, kind, subtype, start, size):
    return struct.pack("<HBBII16sI", 0x50AA, kind, subtype, start, size, name.encode(), 0)


def original_image(model, *, extra=b"", occupied=False):
    offset, name = kit.MODELS[model]
    bank_size = offset - 0x20000
    rows = (partition("nvs", 1, 2, 0x9000, 0x4000)
            + partition("ota_0", 0, 16, 0x20000, bank_size)
            + partition("ota_1", 0, 17, offset, bank_size) + extra)
    image = bytearray(b"\xff") * kit.FLASH
    table = rows + b"\xeb\xeb" + b"\xff"*14 + md5(rows).digest()
    image[kit.TABLE:kit.TABLE + len(table)] = table
    image[0x20020:0x20024] = bytes.fromhex("3254cdab")
    image[0x20050:0x20070] = name.encode().ljust(32, b"\0")
    if occupied:
        image[offset + 3*kit.SECTOR] = 0
    return bytes(image)


def fake_app(model):
    data = bytearray(2 * kit.SECTOR - 32)
    data[0], data[12], data[23] = 0xe9, 9, 1
    data[80:112] = ("tinta_" + model).encode().ljust(32, b"\0")
    return bytes(data) + sha256(data).digest()


class Flash:
    def __init__(self, original):
        self.image = bytearray(original)
        self._port = Mock()
        self.hard_reset = Mock()
        self.writes = []
        self.corrupt_once = None

    def read_flash(self, off, size):
        return bytes(self.image[off:off + size])

    def flash_md5sum(self, off, size):
        return md5(self.read_flash(off, size)).hexdigest()

    def write(self, args):
        (off, reader), = args.addr_filename
        data = reader.read()
        self.writes.append(off)
        self.image[off:off + len(data)] = data
        if off == self.corrupt_once:
            self.image[off] ^= 1
            self.corrupt_once = None


class Installer(unittest.TestCase):
    def fixture(self, model):
        root = Path(self.enterContext(tempfile.TemporaryDirectory()))
        backup = root / model
        backup.mkdir()
        image = original_image(model)
        for name in ("factory.bin", "read2.bin"):
            (backup / name).write_bytes(image)
        (backup / "manifest.json").write_text(json.dumps(
            dict(usb="fake", model=model, sha256=kit.sha(image))))
        build = root / "build" / model
        (build / "partition_table").mkdir(parents=True)
        table = kit.known_table(kit.MODELS[model][0])
        (build / "partition_table" / "partition-table.bin").write_bytes(table)
        (build / f"tinta_{model}.bin").write_bytes(fake_app(model))
        self.enterContext(patch.object(kit, "ROOT", root))
        return root

    def deploy(self, plan, board, action, serial="fake"):
        with (patch.object(kit, "device", return_value=serial),
              patch.object(kit, "connect", return_value=board),
              patch.object(kit, "write_flash", lambda esp, args: esp.write(args)),
              contextlib.redirect_stdout(StringIO())):
            kit.deploy(plan, "memory", action)

    def test_dry_run_install_repeat_and_restore_both_models(self):
        for model in kit.MODELS:
            with self.subTest(model=model):
                root = self.fixture(model)
                plan = kit.plan(model, root)
                board = Flash(plan.original)
                self.deploy(plan, board, "check")
                self.assertEqual(board.writes, [])
                self.deploy(plan, board, "install")
                self.assertEqual(board.writes, [plan.offset, kit.TABLE])
                self.assertEqual(board.read_flash(kit.TABLE, kit.SECTOR), plan.table)
                self.deploy(plan, board, "install")
                self.assertEqual(board.writes, [plan.offset, kit.TABLE])
                # Factory recovery does not depend on a surviving build directory.
                (root / "build" / model / f"tinta_{model}.bin").unlink()
                recovery = kit.plan(model, root, restore=True)
                self.deploy(recovery, board, "restore")
                self.deploy(recovery, board, "restore")
                self.assertEqual(board.writes, [plan.offset, kit.TABLE, kit.TABLE])
                self.assertEqual(board.image[:plan.offset], plan.original[:plan.offset])
                end = plan.offset + len(plan.app)
                self.assertEqual(board.image[end:], plan.original[end:])
                self.assertEqual(board.hard_reset.call_count, 5)
                self.assertEqual(board._port.close.call_count, 5)

    def test_reject_bad_layout_even_with_matching_copies(self):
        bad = bytearray(original_image("note4"))
        bad[kit.TABLE+8] ^= 1
        cases = [bad, original_image("note4c"), original_image("note4", occupied=True),
                 original_image("note4", extra=partition("overlap", 1, 2, 0x610000, 4096)),
                 original_image("note4", extra=partition("nvs", 1, 2, 0xe000, 4096))]
        for image in cases:
            with self.assertRaises(RuntimeError):
                kit.factory_layout(image, "note4")

    def test_reject_wrong_firmware_and_divergent_backup(self):
        root = self.fixture("note4c")
        (root / "build/note4c/tinta_note4c.bin").write_bytes(fake_app("note4"))
        with self.assertRaisesRegex(RuntimeError, "binario"):
            kit.plan("note4c", root)
        (root / "note4c/read2.bin").write_bytes(b"")
        with self.assertRaisesRegex(RuntimeError, "copias"):
            kit.plan("note4c", root, restore=True)

    def test_stop_on_different_usb_or_changed_flash(self):
        plan = kit.plan("note4", self.fixture("note4"))
        board = Flash(plan.original)
        with self.assertRaisesRegex(RuntimeError, "USB"):
            self.deploy(plan, board, "install", serial="other")
        board.hard_reset.assert_not_called()
        for off in (0, 0x20000, kit.TABLE, plan.offset + 2 * kit.SECTOR):
            board.image[off] ^= 1
            with self.assertRaises(RuntimeError):
                self.deploy(plan, board, "install")
            board.image[off] ^= 1
        self.assertEqual(board.writes, [])

    def test_unverified_application_never_selects_the_new_table(self):
        plan = kit.plan("note4", self.fixture("note4"))
        board = Flash(plan.original)
        board.corrupt_once = plan.offset
        with self.assertRaisesRegex(RuntimeError, "verificación"):
            self.deploy(plan, board, "install")
        self.assertEqual(board.writes, [plan.offset])
        self.assertEqual(board.read_flash(kit.TABLE, kit.SECTOR), plan.factory)

    def test_table_readback_failure_restores_factory_table(self):
        plan = kit.plan("note4c", self.fixture("note4c"))
        board = Flash(plan.original)
        board.corrupt_once = kit.TABLE
        with self.assertRaisesRegex(RuntimeError, "verificación"):
            self.deploy(plan, board, "install")
        self.assertEqual(board.writes, [plan.offset, kit.TABLE, kit.TABLE])
        self.assertEqual(board.read_flash(kit.TABLE, kit.SECTOR), plan.factory)


if __name__ == "__main__":
    unittest.main()
