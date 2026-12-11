#!/usr/bin/env python3
"""Wallhaven search and download, for the Search tab of the Wallpaper page.

  wallhaven.py search [--query Q] [--tags mountains,night] [--sorting top|relevance|latest|random|views|favorites] [--range week|month|year]
                      [--kinds general,anime,people] [--color HEX] [--ratios 16x9,21x9|portrait]
                      [--like ID] [--page N] [--seed S] [--atleast WxH|screens]
      prints one JSON line: {"items": [...], "page": N, "last_page": N, "total": N, "seed": S},
      or {"error": "..."} when it can't search
  wallhaven.py download ID [--try]
      saves the picture in ~/Wallpapers as wallhaven-ID.EXT and prints its path; one tried
      before is moved there, not downloaded again. --try saves it in ~/.cache/theme/wallhaven-try
      instead, to be shown without joining the gallery (wallpaper.py keeps the last few)

Safe for work only: no API key is used, and a download is checked again before it's saved.
Wallhaven allows 45 requests a minute: https://wallhaven.cc/help/api
"""
import argparse
import json
import os
import re
import shutil
import sys
import urllib.error
import urllib.parse
import urllib.request

sys.path.insert(0, os.path.join(os.path.dirname(os.path.realpath(__file__)), "..", "lib"))
from fileio import atomic_write_bytes  # noqa: E402

API = "https://wallhaven.cc/api/v1"
PICTURE_HOST = "w.wallhaven.cc"
THUMB_HOST = "th.wallhaven.cc"
WALLPAPER_DIR = os.path.expanduser("~/Wallpapers")
TRY_DIR = os.path.expanduser("~/.cache/theme/wallhaven-try")   # also in wallpaper.py
AGENT = "iro-shell-wallpapers/1.0"
SORTING = {"top": "toplist", "relevance": "relevance", "latest": "date_added", "random": "random", "views": "views", "favorites": "favorites"}
RANGES = {"week": "1w", "month": "1M", "year": "1y"}
KINDS = ("general", "anime", "people")
# Wallhaven's own palette: it searches by these colors only.
COLORS = ("660000", "990000", "cc0000", "cc3333", "ea4c88", "993399", "663399", "333399", "0066cc", "0099cc",
          "66cccc", "77cc33", "669900", "336600", "666600", "999900", "cccc33", "ffff00", "ffcc33", "ff9900",
          "ff6600", "cc6633", "996633", "663300", "000000", "999999", "cccccc", "ffffff", "424153")
PORTRAIT = "9x16,10x16,9x18"

TYPES = {"image/jpeg": ".jpg", "image/png": ".png"}
MAX_BYTES = 60 * 1024 * 1024
ID = re.compile(r"^[a-z0-9]{4,12}$")


class Failed(Exception):
    """A message for the person, in plain words."""


def _get(url: str, timeout: float = 15) -> bytes:
    request = urllib.request.Request(url, headers={"User-Agent": AGENT})
    try:
        with urllib.request.urlopen(request, timeout=timeout) as answer:
            data = answer.read(MAX_BYTES + 1)
    except urllib.error.HTTPError as e:
        if e.code == 429:
            raise Failed("Wallhaven asks to wait a minute before searching again") from e
        raise Failed(f"Wallhaven answered with an error ({e.code})") from e
    except (urllib.error.URLError, TimeoutError, OSError) as e:
        raise Failed("Couldn't reach Wallhaven: check the connection") from e
    if len(data) > MAX_BYTES:
        raise Failed("That picture is too big to download")
    return data


def _json(url: str) -> dict:
    try:
        data = json.loads(_get(url))
    except ValueError as e:
        raise Failed("Wallhaven sent something unexpected") from e
    if not isinstance(data, dict):
        raise Failed("Wallhaven sent something unexpected")
    return data


def search(query: str = "", sorting: str = "top", page: int = 1, seed: str = "", atleast: str = "",
           top_range: str = "year", kinds: str = "", color: str = "", ratios: str = "", like: str = "",
           tags: str = "") -> dict:
    wanted = [k for k in (kinds or "").split(",") if k in KINDS] or list(KINDS)
    params = {"categories": "".join("1" if k in wanted else "0" for k in KINDS), "purity": "100",
              "sorting": SORTING.get(sorting, "toplist"), "page": str(max(1, page))}
    # Categories are tags; with the typed words, a picture needs all of them.
    words = [t.strip() for t in (tags or "").split(",") if re.fullmatch(r"[a-z][a-z -]{1,30}", t.strip())]
    if query.strip():
        words.append(query.strip())
    if ID.match(like or ""):
        words = [f"like:{like}"]   # it can't be combined with other words
    if words:
        params["q"] = " ".join(words)
    if params["sorting"] == "toplist":
        params["topRange"] = RANGES.get(top_range, "1y")
    if params["sorting"] == "random" and re.fullmatch(r"[a-zA-Z0-9]{6}", seed or ""):
        params["seed"] = seed
    if atleast == "screens":
        atleast = biggest_screen()
    if re.fullmatch(r"\d{3,5}x\d{3,5}", atleast or ""):
        params["atleast"] = atleast
    if color.lstrip("#").lower() in COLORS:
        params["colors"] = color.lstrip("#").lower()
    if ratios == "portrait":
        params["ratios"] = PORTRAIT
    elif re.fullmatch(r"\d{1,2}x\d{1,2}(,\d{1,2}x\d{1,2})*", ratios or ""):
        params["ratios"] = ratios
    data = _json(f"{API}/search?{urllib.parse.urlencode(params)}")
    items = []
    for w in data.get("data") or []:
        if not isinstance(w, dict) or w.get("purity") != "sfw" or not ID.match(str(w.get("id", ""))):
            continue
        thumbs = w.get("thumbs") or {}
        items.append({
            "id": w["id"],
            "thumb": thumbs.get("large") or thumbs.get("small") or "",
            "picture": w.get("path", ""),
            "resolution": w.get("resolution", ""),
            "size": w.get("file_size", 0),
            "type": w.get("file_type", ""),
            "page": w.get("url", ""),
        })
    meta = data.get("meta") or {}
    return {"items": items, "page": meta.get("current_page", page), "last_page": meta.get("last_page", page),
            "total": meta.get("total", len(items)), "seed": meta.get("seed") or ""}


def _screen_sizes() -> list:
    here = os.path.dirname(os.path.realpath(__file__))
    if here not in sys.path:
        sys.path.insert(0, here)
    from wallpaper import _screens
    return _screens()


def biggest_screen() -> str:
    """The biggest screen in real pixels, as WxH, from niri's modes: Qt can round a scale
    like 1.75 up to 2 and ask for more than the screen has. Empty outside niri."""
    sizes = _screen_sizes()
    if not sizes:
        return ""
    w, h = max(sizes, key=lambda s: s[0] * s[1])
    return f"{w}x{h}"


def saved_path(wallpaper_id: str, folder: str = ""):
    """The picture, if it was downloaded before (into `folder`, ~/Wallpapers by default)."""
    for ext in TYPES.values():
        path = os.path.join(folder or WALLPAPER_DIR, f"wallhaven-{wallpaper_id}{ext}")
        if os.path.isfile(path):
            return path
    return None


def download(wallpaper_id: str, trying: bool = False) -> str:
    if not ID.match(wallpaper_id or ""):
        raise Failed("That isn't a Wallhaven picture")
    found = saved_path(wallpaper_id)
    if found:
        return found
    tried = saved_path(wallpaper_id, TRY_DIR)
    if tried and trying:
        os.utime(tried)   # tried again: the newest of the recently tried
        return tried
    if tried:   # kept now: moved, not downloaded again
        os.makedirs(WALLPAPER_DIR, exist_ok=True)
        path = os.path.join(WALLPAPER_DIR, os.path.basename(tried))
        shutil.move(tried, path)
        return path
    info = _json(f"{API}/w/{wallpaper_id}").get("data") or {}
    if info.get("purity") != "sfw":
        raise Failed("Only safe-for-work pictures can be downloaded")
    url = str(info.get("path", ""))
    ext = TYPES.get(info.get("file_type", ""))
    if urllib.parse.urlparse(url).scheme != "https" or urllib.parse.urlparse(url).hostname != PICTURE_HOST or not ext:
        raise Failed("Wallhaven sent something unexpected")
    picture = _get(url, timeout=60)
    folder = TRY_DIR if trying else WALLPAPER_DIR
    os.makedirs(folder, exist_ok=True)
    path = os.path.join(folder, f"wallhaven-{wallpaper_id}{ext}")
    atomic_write_bytes(path, picture)   # the gallery never sees half a picture
    return path


def measure(wallpaper_id: str) -> dict:
    """The look of a picture not downloaded, from Wallhaven's small thumbnail (a few KB)."""
    if not ID.match(wallpaper_id or ""):
        raise Failed("That isn't a Wallhaven picture")
    import tempfile
    sys.path.insert(0, os.path.dirname(os.path.realpath(__file__)))
    import wallpaper
    data = _get(f"https://{THUMB_HOST}/small/{wallpaper_id[:2]}/{wallpaper_id}.jpg")
    with tempfile.TemporaryDirectory(prefix="iro-measure-") as folder:
        path = os.path.join(folder, f"{wallpaper_id}.jpg")
        with open(path, "wb") as f:
            f.write(data)
        measured = wallpaper.measure_look(path)
    if not measured:
        raise Failed("Couldn't read that picture")
    return measured


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    sub = parser.add_subparsers(dest="command", required=True)
    s = sub.add_parser("search")
    s.add_argument("--query", default="")
    s.add_argument("--sorting", choices=sorted(SORTING), default="top")
    s.add_argument("--page", type=int, default=1)
    s.add_argument("--seed", default="")
    s.add_argument("--atleast", default="")
    s.add_argument("--range", choices=sorted(RANGES), default="year")
    s.add_argument("--kinds", default="")
    s.add_argument("--color", default="")
    s.add_argument("--ratios", default="")
    s.add_argument("--like", default="")
    s.add_argument("--tags", default="", help="categories, comma separated")
    d = sub.add_parser("download")
    d.add_argument("id")
    d.add_argument("--try", dest="trying", action="store_true", help="into the cache, not ~/Wallpapers")
    m = sub.add_parser("measure", help="the look of a picture, from its thumbnail, as JSON")
    m.add_argument("id")
    args = parser.parse_args()
    try:
        if args.command == "search":
            print(json.dumps(search(args.query, args.sorting, args.page, args.seed, args.atleast, args.range,
                                    args.kinds, args.color, args.ratios, args.like, args.tags)))
        elif args.command == "measure":
            print(json.dumps(measure(args.id)))
        else:
            print(download(args.id, args.trying))
    except Failed as e:
        if args.command == "search":
            print(json.dumps({"error": str(e)}))
            return 0
        print(e, file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
