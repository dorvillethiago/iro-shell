"""Tests for lib/fileio.py."""
import os
import pathlib
import sys
import tempfile
import unittest
from unittest import mock

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent.parent / "lib"))
import fileio  # noqa: E402


class AtomicWriteTests(unittest.TestCase):
    def setUp(self):
        self.dir = pathlib.Path(tempfile.mkdtemp(prefix="user name "))
        self.file = self.dir / "f"

    def test_failed_write_keeps_old_content_and_no_temp(self):
        self.file.write_text("old")
        with mock.patch.object(fileio.os, "replace", side_effect=OSError("disk full")):
            with self.assertRaises(OSError):
                fileio.atomic_write_text(self.file, "new")
        self.assertEqual(self.file.read_text(), "old")
        self.assertEqual(os.listdir(self.dir), ["f"])

    def test_keeps_mode(self):
        self.file.write_text("old")
        self.file.chmod(0o600)
        fileio.atomic_write_text(self.file, "new")
        self.assertEqual(self.file.stat().st_mode & 0o777, 0o600)

    def test_new_file_follows_umask(self):
        old = os.umask(0o022)
        try:
            fileio.atomic_write_text(self.file, "new")
        finally:
            os.umask(old)
        self.assertEqual(self.file.stat().st_mode & 0o777, 0o644)

    def test_writes_through_symlink(self):
        self.file.write_text("old")
        link = self.dir / "link"
        link.symlink_to(self.file)
        fileio.atomic_write_text(link, "new")
        self.assertTrue(link.is_symlink())
        self.assertEqual(self.file.read_text(), "new")

    def test_load_missing_and_non_object(self):
        self.assertEqual(fileio.load_json_object(self.file), {})
        self.file.write_text("[1]")
        self.assertEqual(fileio.load_json_object(self.file), {})
        self.assertFalse(self.file.exists())
        self.assertEqual(len(list(self.dir.glob("f.damaged-*"))), 1)


if __name__ == "__main__":
    unittest.main()
