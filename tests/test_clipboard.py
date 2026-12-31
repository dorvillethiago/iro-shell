"""clipboard.py, with a stand-in for wl-clipboard: a folder with a file for each type on offer."""
import json
import os
import struct
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

SCRIPT = Path(__file__).parent.parent / "quickshell/.config/quickshell/scripts/clipboard.py"
WL_PASTE = """#!{python}
import os, sys
board = os.environ["BOARD"]
names = sorted(os.listdir(board))
if "--list-types" in sys.argv:
    print("\\n".join(n.replace("_", "/", 1) for n in names))
else:
    sys.stdout.buffer.write(open(os.path.join(board, sys.argv[-1].replace("/", "_", 1)), "rb").read())
"""
WL_COPY = """#!{python}
import os, sys
board = os.environ["BOARD"]
for name in os.listdir(board):
    os.unlink(os.path.join(board, name))
if "--clear" not in sys.argv:
    open(os.path.join(board, sys.argv[-1].replace("/", "_", 1)), "wb").write(sys.stdin.buffer.read())
"""
PNG = b"\x89PNG\r\n\x1a\n" + struct.pack(">I4sII", 13, b"IHDR", 640, 572) + b"\0" * 3000


class Clipboard(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.home = Path(tmp.name)
        for name in ("bin", "board", "run"):
            (self.home / name).mkdir()
        for name, body in (("wl-paste", WL_PASTE), ("wl-copy", WL_COPY), ("sometool", "#!/bin/sh\n")):
            (self.home / "bin" / name).write_text(body.replace("{python}", sys.executable))
            (self.home / "bin" / name).chmod(0o755)
        self.env = {"PATH": str(self.home / "bin"), "HOME": str(self.home), "BOARD": str(self.home / "board"),
                    "XDG_RUNTIME_DIR": str(self.home / "run"), "LANG": "C.UTF-8"}

    def run_it(self, *args, state="data", fails=False):
        res = subprocess.run([sys.executable, "-B", str(SCRIPT), *args], env={**self.env, "CLIPBOARD_STATE": state},
                             input=b"x" * 200000 if args == ("store",) else b"", capture_output=True, timeout=30)
        self.assertEqual(res.returncode != 0, fails, res.stderr.decode())
        return None if fails else json.loads(res.stdout)

    def offer(self, **types):
        for path in (self.home / "board").iterdir():
            path.unlink()
        for name, data in types.items():
            (self.home / "board" / name).write_bytes(data.encode() if isinstance(data, str) else data)

    def copied(self, text):
        self.offer(text_plain=text)
        return self.run_it("store")

    def titles(self, entries):
        return [e["title"] for e in entries]

    def board(self):
        return {p.name: p.read_bytes() for p in (self.home / "board").iterdir()}

    def test_newest_first_and_the_same_only_once(self):
        for text in ("one", "two", "three", "one"):
            got = self.copied(text)
        self.assertEqual(self.titles(got), ["one", "three", "two"])

    def test_what_each_is(self):
        code = 'func Resolve(t Theme) Color {\n\tif t.Accent == "" {\n\t\treturn t.Foreground\n\t}\n\treturn t.Accent\n}\n'
        for text, kind, about in (
                ("https://example.com/a?b=c", "url", "URL · 25 chars"),
                ("see https://example.com", "text", "Text · 23 chars"),
                (code, "code", "6 lines · Code"),
                ("const a = 1;", "code", "Code · 12 chars"),
                ("sudo dnf install foo", "command", "Command · 20 chars"),
                ("sometool --all", "command", "Command · 14 chars"),
                ("sometool is what I use", "text", "Text · 22 chars"),
                ("let me know (if you can)", "text", "Text · 24 chars"),
                ("import json", "code", "Code · 11 chars"),
                ("Class starts at nine; bring a pen", "text", "Text · 33 chars"),
                ("missing --all", "text", "Text · 13 chars"),
                ("Dear all,\n\nfrom Monday on\nwe import tea", "text", "4 lines · Text"),
                ("é", "text", "Text · 1 char")):
            with self.subTest(text):
                self.assertEqual([(e["kind"], e["about"]) for e in self.copied(text)[:1]], [(kind, about)])

    def test_a_title_is_the_first_line_with_words(self):
        entry = self.copied("\n\n   hello <b>\n  there")[0]
        self.assertEqual((entry["title"], entry["text"]), ("hello <b>", "   hello <b>\n  there"))

    def test_pictures_and_files(self):
        self.offer(image_png=PNG)
        shot = self.run_it("store")[0]
        self.assertEqual((shot["kind"], shot["title"], shot["about"]), ("image", "Screenshot", "PNG · 640×572 · 3 KiB"))
        self.assertEqual(Path(shot["file"]).read_bytes(), PNG)
        self.offer(image_png=PNG + b"1", text_html="<img>")
        self.assertEqual(self.run_it("store")[0]["title"], "Image")
        self.offer(**{"text_uri-list": "file:///a/My%20Notes.txt\r\nfile:///b\r\n", "text_plain": "/a/My Notes.txt"})
        got = self.run_it("store")[0]
        self.assertEqual((got["kind"], got["title"], got["text"], got["about"]), ("file", "My Notes.txt and 1 more", "/a/My Notes.txt\n/b", "2 files"))
        self.offer(**{"text_uri-list": "https://example.com", "text_plain": "https://example.com"})
        self.assertEqual(self.run_it("store")[0]["kind"], "url")

    def test_secrets_and_nothing_are_not_kept(self):
        self.offer(**{"text_plain": "hunter2", "x-kde-passwordManagerHint": "secret"})
        self.assertEqual(self.run_it("store", state="sensitive"), [])
        self.assertEqual(self.run_it("store"), [], "also when only the type says so")
        self.assertEqual(self.copied(" \n "), [])
        self.offer()
        self.assertEqual(self.run_it("store", state="nil"), [])
        self.assertNotIn(b"hunter2", b"".join(p.read_bytes() for p in self.home.rglob("run/**/*") if p.is_file()))

    def test_copying_again_gives_the_same_back(self):
        self.offer(image_png=PNG, text_html="<img>")
        picture = self.run_it("store")[0]
        text = "two\nlines \n"
        words = self.copied(text)[0]
        self.run_it("copy", picture["id"])
        self.assertEqual(self.board(), {"image_png": PNG})
        got = self.run_it("store")
        self.assertEqual(self.titles(got), ["Image", "two"], "newest again, and still what it was")
        self.run_it("copy", words["id"])
        self.assertEqual(self.board(), {"text_plain": text.encode()})
        self.run_it("copy", "0" * 32, fails=True)
        self.run_it("copy", "../../../etc/passwd", fails=True)

    def test_only_the_pinned_are_on_disk_and_stay(self):
        one = self.copied("one")[0]["id"]
        self.copied("two")
        got = self.run_it("pin", one)
        self.assertEqual([(e["title"], e["pinned"]) for e in got], [("one", True), ("two", False)])
        self.assertEqual({p.name for p in (self.home / ".local/state/iro/clipboard").iterdir()}, {one, one + ".json"})
        self.assertEqual(self.titles(self.copied("one")), ["one", "two"], "copied again, not twice")
        self.assertEqual(self.titles(self.run_it("clear")), ["one"])
        self.assertEqual([(e["title"], e["pinned"]) for e in self.run_it("unpin", one)], [("one", False)])
        self.assertEqual(list((self.home / ".local/state/iro/clipboard").iterdir()), [])

    def test_only_its_owner_can_read_it(self):
        one = self.copied("one")[0]["id"]
        self.copied("two")
        self.run_it("pin", one)
        for path in [*(self.home / "run").rglob("*"), *(self.home / ".local/state/iro/clipboard").rglob("*")]:
            self.assertEqual(path.stat().st_mode & 0o077, 0, path)
        self.assertEqual((self.home / ".local/state/iro/clipboard").stat().st_mode & 0o077, 0)

    def test_removing_what_is_on_the_clipboard_clears_that_too(self):
        one = self.copied("one")[0]["id"]
        two = self.copied("two")[0]["id"]
        self.assertEqual(self.titles(self.run_it("delete", one)), ["two"])
        self.assertEqual(self.board(), {"text_plain": b"two"}, "another one is on it")
        self.assertEqual(self.run_it("delete", two), [])
        self.assertEqual(self.board(), {})
        self.copied("three")
        self.assertEqual(self.run_it("clear"), [])
        self.assertEqual(self.board(), {})

    def test_the_oldest_go_when_there_are_too_many(self):
        code = "import runpy, sys; m = runpy.run_path(sys.argv[1]); g = m['store'].__globals__; g.update(KEEP=3, KEEP_BYTES=100); m['main'](['store'])"
        for text in ("a", "b", "c", "d", "e" * 98, "f" * 200):
            self.offer(text_plain=text)
            res = subprocess.run([sys.executable, "-B", "-c", code, str(SCRIPT)], env=self.env, stdin=subprocess.DEVNULL, capture_output=True, check=True)
            got = self.titles(json.loads(res.stdout))
            if text == "d":
                self.assertEqual(got, ["d", "c", "b"])
            elif text[0] == "e":
                self.assertEqual(got, ["e" * 98, "d", "c"])
        self.assertEqual(got, ["f" * 200], "the newest stays, whatever its size")
        self.assertEqual(len(os.listdir(self.home / "run/iro-clipboard")), 3, "nothing of the others is left behind")


if __name__ == "__main__":
    unittest.main()
