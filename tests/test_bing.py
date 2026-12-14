"""Tests for theme/bing.py: what it asks Bing, and what it keeps of the answers.
The network is replaced: nothing here reaches bing.com."""
import importlib.util
import io
import json
import os
import pathlib
import tempfile
import unittest
import urllib.error
from unittest import mock

SCRIPT = pathlib.Path(__file__).resolve().parent.parent / "theme/bing.py"
JPEG = b"\xff\xd8\xff\xe0" + b"0" * 100


def load(home):
    with mock.patch.dict(os.environ, {"HOME": home}):
        spec = importlib.util.spec_from_file_location("bing_mod", SCRIPT)
        mod = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(mod)
    return mod


def image(name, date, title="A title", copyright="Horses at sunset, Iceland (© Someone/Getty Images)"):
    return {"startdate": date, "urlbase": f"/th?id=OHR.{name}_EN-US123", "title": title, "copyright": copyright}


class Answer(io.BytesIO):
    def __enter__(self):
        return self

    def __exit__(self, *a):
        return False


class Case(unittest.TestCase):
    def setUp(self):
        self.home = tempfile.mkdtemp(prefix="user name ")
        self.mod = load(self.home)
        self.mod.WALLPAPER_DIR = os.path.join(self.home, "Wallpapers")
        self.mod.TRY_DIR = os.path.join(self.home, ".cache/theme/wallhaven-try")
        self.asked = []
        self.answers = {}

    def fake(self, request, timeout=0):
        url = request.full_url
        self.asked.append(url)
        for start, answer in self.answers.items():
            if url.startswith(start):
                if isinstance(answer, Exception):
                    raise answer
                return Answer(answer if isinstance(answer, bytes) else json.dumps(answer).encode())
        raise urllib.error.URLError("no answer for " + url)

    def call(self, fn, *args):
        with mock.patch("urllib.request.urlopen", self.fake):
            return fn(*args)


class ListTests(Case):
    def test_two_answers_make_the_last_fifteen_days_newest_first_once_each(self):
        archive = "https://www.bing.com/HPImageArchive.aspx?format=js&idx="
        self.answers[archive + "0&"] = {"images": [image(f"Day{d}", f"202612{d:02}") for d in range(14, 6, -1)]}
        self.answers[archive + "8&"] = {"images": [image(f"Day{d}", f"202612{d:02}") for d in range(7, 0, -1)]
                                        + [image("Day30", "20261130")]}
        items = self.call(self.mod.listing)["items"]
        self.assertEqual(len(self.asked), 2)
        self.assertTrue(all("mkt=en-US" in u for u in self.asked))
        self.assertEqual([i["date"] for i in items][:3], ["2026-12-14", "2026-12-13", "2026-12-12"])
        self.assertEqual(len(items), 15)
        self.assertEqual(len({i["date"] for i in items}), 15)
        first = items[0]
        self.assertEqual(first["id"], "bing-Day14_EN-US123")
        self.assertEqual(first["picture"], "https://www.bing.com/th?id=OHR.Day14_EN-US123_UHD.jpg")
        self.assertEqual(first["thumb"], "https://www.bing.com/th?id=OHR.Day14_EN-US123_1280x720.jpg")
        self.assertEqual((first["about"], first["credit"]), ("Horses at sunset, Iceland", "© Someone/Getty Images"))

    def test_odd_entries_are_left_out(self):
        self.answers["https://www.bing.com/HPImageArchive.aspx?format=js&idx=0&"] = {"images": [
            image("Good", "20261214"),
            {"startdate": "20261213", "urlbase": "/th?id=OHR.../etc_EN-US1"},
            {"startdate": "20261212", "urlbase": "https://elsewhere.example/x"},
            {"startdate": "nope", "urlbase": "/th?id=OHR.Bad_EN-US1"},
            "not even a dict"]}
        self.answers["https://www.bing.com/HPImageArchive.aspx?format=js&idx=8&"] = {"images": []}
        items = self.call(self.mod.listing)["items"]
        self.assertEqual([i["id"] for i in items], ["bing-Good_EN-US123"])

    def test_a_credit_without_parentheses_is_kept_as_it_is(self):
        self.assertEqual(self.mod._split("Just words"), ("Just words", ""))

    def test_no_connection_says_so(self):
        with self.assertRaises(self.mod.Failed) as caught:
            self.call(self.mod.listing)
        self.assertIn("connection", str(caught.exception))


class DownloadTests(Case):
    ID = "bing-Horses_EN-US123"

    def test_saved_in_wallpapers_by_its_id_from_bing_alone(self):
        self.answers["https://www.bing.com/th?id=OHR.Horses_EN-US123_UHD.jpg"] = JPEG
        path = self.call(self.mod.download, self.ID)
        self.assertEqual(path, os.path.join(self.mod.WALLPAPER_DIR, self.ID + ".jpg"))
        self.assertEqual(pathlib.Path(path).read_bytes(), JPEG)
        self.assertEqual(self.call(self.mod.download, self.ID), path)
        self.assertEqual(len(self.asked), 1, "not downloaded again")

    def test_tried_goes_to_the_cache_and_is_moved_when_kept(self):
        self.answers["https://www.bing.com/th?id=OHR.Horses_EN-US123_UHD.jpg"] = JPEG
        tried = self.call(self.mod.download, self.ID, True)
        self.assertEqual(os.path.dirname(tried), self.mod.TRY_DIR)
        kept = self.call(self.mod.download, self.ID)
        self.assertEqual(os.path.dirname(kept), self.mod.WALLPAPER_DIR)
        self.assertFalse(os.path.exists(tried))
        self.assertEqual(len(self.asked), 1)

    def test_anything_but_a_bing_id_is_refused_before_asking(self):
        for bad in ("aaaa11", "bing-../../etc_EN-US1", "bing-Horses", "bing-Horses_EN-US1/x", ""):
            with self.assertRaises(self.mod.Failed):
                self.call(self.mod.download, bad)
        self.assertEqual(self.asked, [])

    def test_something_that_isnt_a_jpeg_is_not_saved(self):
        self.answers["https://www.bing.com/th?id=OHR.Horses_EN-US123_UHD.jpg"] = b"<html>not found</html>"
        with self.assertRaises(self.mod.Failed):
            self.call(self.mod.download, self.ID)
        self.assertFalse(os.path.exists(self.mod.WALLPAPER_DIR) and os.listdir(self.mod.WALLPAPER_DIR))


if __name__ == "__main__":
    unittest.main()
