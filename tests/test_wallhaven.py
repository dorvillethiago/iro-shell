"""Tests for theme/wallhaven.py: what it asks Wallhaven, and what it keeps of the answers.
The network is replaced: nothing here reaches wallhaven.cc."""
import importlib.util
import io
import json
import os
import pathlib
import tempfile
import unittest
import urllib.error
import urllib.parse
from unittest import mock

SCRIPT = pathlib.Path(__file__).resolve().parent.parent / "theme/wallhaven.py"


def load(home):
    with mock.patch.dict(os.environ, {"HOME": home}):
        spec = importlib.util.spec_from_file_location("wallhaven_mod", SCRIPT)
        mod = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(mod)
    return mod


def item(wid, purity="sfw"):
    return {"id": wid, "purity": purity, "url": f"https://wallhaven.cc/w/{wid}", "resolution": "3840x2160",
            "file_size": 1000, "file_type": "image/jpeg", "path": f"https://w.wallhaven.cc/full/{wid[:2]}/wallhaven-{wid}.jpg",
            "thumbs": {"large": f"https://th.wallhaven.cc/lg/{wid[:2]}/{wid}.jpg", "small": "x"}}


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

    def params(self, n=-1):
        return dict(urllib.parse.parse_qsl(urllib.parse.urlparse(self.asked[n]).query))

    def search(self, **kw):
        self.answers.setdefault("https://wallhaven.cc/api/v1/search", {"data": [], "meta": {}})
        with mock.patch("urllib.request.urlopen", self.fake):
            return self.mod.search(**kw)


class SearchTests(Case):
    def test_only_safe_for_work_is_asked_for_and_kept(self):
        self.answers["https://wallhaven.cc/api/v1/search"] = {
            "data": [item("aaaa11"), item("bbbb22", "sketchy"), item("../etc")],
            "meta": {"current_page": 1, "last_page": 7, "total": 150, "seed": None}}
        res = self.search()
        self.assertEqual(self.params()["purity"], "100")
        self.assertNotIn("apikey", self.params())
        self.assertEqual([i["id"] for i in res["items"]], ["aaaa11"], "sketchy and odd ids are dropped")
        self.assertEqual((res["page"], res["last_page"], res["total"]), (1, 7, 150))
        self.assertEqual(res["items"][0]["thumb"], "https://th.wallhaven.cc/lg/aa/aaaa11.jpg")

    def test_the_default_is_the_top_of_the_year_in_every_kind(self):
        self.search()
        p = self.params()
        self.assertEqual((p["sorting"], p["topRange"], p["categories"], p["page"]), ("toplist", "1y", "111", "1"))
        self.assertNotIn("q", p)

    def test_filters_become_wallhaven_parameters(self):
        self.search(sorting="top", top_range="week", kinds="general,people", color="#0066CC", ratios="21x9,16x9",
                    atleast="3840x2160", page=3)
        p = self.params()
        self.assertEqual((p["topRange"], p["categories"], p["colors"], p["ratios"], p["atleast"], p["page"]),
                         ("1w", "101", "0066cc", "21x9,16x9", "3840x2160", "3"))
        self.search(ratios="portrait", sorting="latest")
        self.assertEqual((self.params()["ratios"], self.params()["sorting"]), ("9x16,10x16,9x18", "date_added"))
        self.assertNotIn("topRange", self.params(), "only for the top")

    def test_screens_asks_for_the_biggest_screen_in_real_pixels(self):
        with mock.patch.object(self.mod, "_screen_sizes", return_value=[(2560, 1080), (3840, 2160)]):
            self.search(atleast="screens")
        self.assertEqual(self.params()["atleast"], "3840x2160")
        with mock.patch.object(self.mod, "_screen_sizes", return_value=[]):
            self.search(atleast="screens")
        self.assertNotIn("atleast", self.params(), "no screens known: no size asked for")

    def test_relevance_is_wallhavens_own(self):
        self.search(sorting="relevance", query="lake")
        self.assertEqual(self.params()["sorting"], "relevance")
        self.assertNotIn("topRange", self.params())

    def test_what_wallhaven_wouldnt_take_is_left_out(self):
        self.search(color="123456", ratios="wide; rm", atleast="huge", kinds="nope", seed="abc")
        p = self.params()
        for key in ("colors", "ratios", "atleast", "seed"):
            self.assertNotIn(key, p)
        self.assertEqual(p["categories"], "111", "no known kind: all of them")

    def test_categories_and_words_all_have_to_match(self):
        self.search(tags="mountains,digital art", query="night -snow")
        self.assertEqual(self.params()["q"], "mountains digital art night -snow")

    def test_more_like_one_picture_takes_nothing_else(self):
        self.search(tags="mountains", query="night", like="aaaa11")
        self.assertEqual(self.params()["q"], "like:aaaa11")

    def test_random_keeps_its_seed_across_pages(self):
        self.search(sorting="random", seed="Ab12Cd", page=2)
        self.assertEqual(self.params()["seed"], "Ab12Cd")
        self.search(sorting="top", seed="Ab12Cd")
        self.assertNotIn("seed", self.params())

    def test_failures_are_said_in_plain_words(self):
        for error, words in ((urllib.error.HTTPError("u", 429, "", {}, None), "wait a minute"),
                             (urllib.error.URLError("down"), "Couldn't reach Wallhaven"),
                             (b"<html>", "something unexpected")):
            self.answers["https://wallhaven.cc/api/v1/search"] = error
            with self.assertRaises(self.mod.Failed) as caught:
                self.search()
            self.assertIn(words, str(caught.exception))


class DownloadTests(Case):
    def test_it_lands_in_the_wallpapers_folder_under_its_id(self):
        self.answers["https://wallhaven.cc/api/v1/w/aaaa11"] = {"data": item("aaaa11")}
        self.answers["https://w.wallhaven.cc/"] = b"picture"
        with mock.patch("urllib.request.urlopen", self.fake):
            path = self.mod.download("aaaa11")
        self.assertEqual(path, os.path.join(self.mod.WALLPAPER_DIR, "wallhaven-aaaa11.jpg"))
        self.assertEqual(pathlib.Path(path).read_bytes(), b"picture")

    def test_one_it_has_is_not_downloaded_again(self):
        os.makedirs(self.mod.WALLPAPER_DIR)
        have = pathlib.Path(self.mod.WALLPAPER_DIR, "wallhaven-aaaa11.png")
        have.write_bytes(b"x")
        with mock.patch("urllib.request.urlopen", self.fake):
            self.assertEqual(self.mod.download("aaaa11"), str(have))
        self.assertEqual(self.asked, [])

    def test_a_try_lands_in_the_cache_not_the_gallery(self):
        self.answers["https://wallhaven.cc/api/v1/w/aaaa11"] = {"data": item("aaaa11")}
        self.answers["https://w.wallhaven.cc/"] = b"picture"
        with mock.patch("urllib.request.urlopen", self.fake):
            path = self.mod.download("aaaa11", trying=True)
        self.assertEqual(path, os.path.join(self.home, ".cache/theme/wallhaven-try/wallhaven-aaaa11.jpg"))
        self.assertEqual(pathlib.Path(path).read_bytes(), b"picture")
        self.assertFalse(os.path.exists(self.mod.WALLPAPER_DIR) and os.listdir(self.mod.WALLPAPER_DIR))

    def test_a_tried_picture_is_moved_into_the_gallery_not_downloaded_again(self):
        tried = pathlib.Path(self.mod.TRY_DIR, "wallhaven-aaaa11.png")
        tried.parent.mkdir(parents=True)
        tried.write_bytes(b"tried")
        with mock.patch("urllib.request.urlopen", self.fake):
            os.utime(tried, (1_700_000_000, 1_700_000_000))
            self.assertEqual(self.mod.download("aaaa11", trying=True), str(tried), "tried again: the same file")
            self.assertGreater(tried.stat().st_mtime, 1_700_000_000, "and now the newest tried")
            path = self.mod.download("aaaa11")
        self.assertEqual(self.asked, [])
        self.assertEqual(path, os.path.join(self.mod.WALLPAPER_DIR, "wallhaven-aaaa11.png"))
        self.assertEqual(pathlib.Path(path).read_bytes(), b"tried")
        self.assertFalse(tried.exists())

    def test_it_checks_again_that_it_is_safe_for_work(self):
        self.answers["https://wallhaven.cc/api/v1/w/aaaa11"] = {"data": item("aaaa11", "nsfw")}
        self.answers["https://w.wallhaven.cc/"] = b"picture"   # it would come, if it were asked for
        with mock.patch("urllib.request.urlopen", self.fake), self.assertRaises(self.mod.Failed) as caught:
            self.mod.download("aaaa11")
        self.assertIn("safe-for-work", str(caught.exception))
        self.assertFalse(any(u.startswith("https://w.wallhaven.cc/") for u in self.asked), "the picture isn't fetched")
        self.assertFalse(os.path.exists(self.mod.WALLPAPER_DIR) and os.listdir(self.mod.WALLPAPER_DIR))

    def test_only_wallhavens_own_picture_server_is_trusted(self):
        bad = item("aaaa11")
        bad["path"] = "https://example.com/wallhaven-aaaa11.jpg"
        self.answers["https://wallhaven.cc/api/v1/w/aaaa11"] = {"data": bad}
        with mock.patch("urllib.request.urlopen", self.fake), self.assertRaises(self.mod.Failed):
            self.mod.download("aaaa11")
        self.assertFalse(any("example.com" in u for u in self.asked))

    def test_an_id_that_could_be_a_path_is_refused(self):
        for wid in ("../x", "aa/bb", "", "A" * 40):
            with self.assertRaises(self.mod.Failed):
                self.mod.download(wid)
        self.assertEqual(self.asked, [])



class MeasureTests(Case):
    def test_only_the_small_thumbnail_of_a_real_id_is_fetched(self):
        with mock.patch("urllib.request.urlopen", self.fake), self.assertRaises(self.mod.Failed):
            self.mod.measure("../etc")
        self.assertEqual(self.asked, [])
        self.answers["https://th.wallhaven.cc/"] = b"not a picture"
        with mock.patch("urllib.request.urlopen", self.fake), self.assertRaises(self.mod.Failed):
            self.mod.measure("6lykzx")
        self.assertEqual(self.asked, ["https://th.wallhaven.cc/small/6l/6lykzx.jpg"])


if __name__ == "__main__":
    unittest.main()
