#!/usr/bin/env python3
"""Bing's picture of the day, for the Bing tab of the Wallpaper page.

  bing.py list
      prints one JSON line: {"items": [...]}, the last 15 days, newest first,
      or {"error": "..."} when it can't reach Bing
  bing.py download ID [--try]
      saves the picture in ~/Wallpapers as ID.jpg (IDs start with bing-) and prints its path;
      one tried before is moved there, not downloaded again. --try saves it in
      ~/.cache/theme/wallhaven-try instead, the folder Wallhaven's tried pictures share
  bing.py measure ID
      the look of a picture, from its smallest size, as JSON

Bing keeps 8 days a request and answers two: today back to 15 days ago. Its pictures are
licensed as wallpapers only, so each one keeps its photographer's credit.
"""
import argparse
import json
import os
import re
import shutil
import sys
import urllib.error
import urllib.request

sys.path.insert(0, os.path.join(os.path.dirname(os.path.realpath(__file__)), "..", "lib"))
from fileio import atomic_write_bytes  # noqa: E402

HOST = "https://www.bing.com"
MARKET = "en-US"
ARCHIVE = HOST + "/HPImageArchive.aspx?format=js&idx={idx}&n=8&mkt=" + MARKET
WALLPAPER_DIR = os.path.expanduser("~/Wallpapers")
TRY_DIR = os.path.expanduser("~/.cache/theme/wallhaven-try")   # also in wallpaper.py
AGENT = "iro-shell-wallpapers/1.0"
MAX_BYTES = 60 * 1024 * 1024
# Bing names a picture like OHR.FourGait_EN-US3037551528; the ID is bing-FourGait_EN-US3037551528.
NAME = re.compile(r"^[A-Za-z0-9]{1,60}_[A-Za-z]{2}-[A-Za-z]{2}\d{1,20}$")
ID = re.compile(r"^bing-(" + NAME.pattern[1:-1] + r")$")


class Failed(Exception):
    """A message for the person, in plain words."""


def _get(url: str, timeout: float = 15) -> bytes:
    request = urllib.request.Request(url, headers={"User-Agent": AGENT})
    try:
        with urllib.request.urlopen(request, timeout=timeout) as answer:
            data = answer.read(MAX_BYTES + 1)
    except urllib.error.HTTPError as e:
        raise Failed(f"Bing answered with an error ({e.code})") from e
    except (urllib.error.URLError, TimeoutError, OSError) as e:
        raise Failed("Couldn't reach Bing: check the connection") from e
    if len(data) > MAX_BYTES:
        raise Failed("That picture is too big to download")
    return data


def _url(name: str, size: str) -> str:
    return f"{HOST}/th?id=OHR.{name}_{size}.jpg"


def _split(copyright_text: str):
    """'Horses at sunset (© Someone/Getty Images)' -> ('Horses at sunset', '© Someone/Getty Images')."""
    found = re.match(r"^(.*?)\s*\((©[^()]*)\)\s*$", copyright_text or "")
    if found:
        return found.group(1), found.group(2)
    return copyright_text or "", ""


def _item(image: dict):
    base = str(image.get("urlbase", ""))
    if not base.startswith("/th?id=OHR."):
        return None
    name = base[len("/th?id=OHR."):]
    date = str(image.get("startdate", ""))
    if not NAME.match(name) or not re.fullmatch(r"\d{8}", date):
        return None
    about, credit = _split(str(image.get("copyright", "")))
    return {
        "id": "bing-" + name,
        "thumb": _url(name, "1280x720"),
        "picture": _url(name, "UHD"),
        "resolution": "3840x2160",
        "date": f"{date[:4]}-{date[4:6]}-{date[6:]}",
        "title": str(image.get("title", "")),
        "about": about,
        "credit": credit,
    }


def listing() -> dict:
    items, dates = [], set()
    for idx in (0, 8):   # 0 to 7, then 8 to 15: Bing answers 8 at most, and nothing older
        try:
            data = json.loads(_get(ARCHIVE.format(idx=idx)))
        except ValueError as e:
            raise Failed("Bing sent something unexpected") from e
        for image in (data.get("images") if isinstance(data, dict) else None) or []:
            it = _item(image) if isinstance(image, dict) else None
            if it and it["date"] not in dates:   # the two answers overlap by a day
                dates.add(it["date"])
                items.append(it)
    items.sort(key=lambda it: it["date"], reverse=True)
    return {"items": items}


def saved_path(picture_id: str, folder: str = ""):
    path = os.path.join(folder or WALLPAPER_DIR, picture_id + ".jpg")
    return path if os.path.isfile(path) else None


def download(picture_id: str, trying: bool = False) -> str:
    found = ID.match(picture_id or "")
    if not found:
        raise Failed("That isn't a Bing picture")
    saved = saved_path(picture_id)
    if saved:
        return saved
    tried = saved_path(picture_id, TRY_DIR)
    if tried and trying:
        os.utime(tried)   # tried again: the newest of the recently tried
        return tried
    if tried:   # kept now: moved, not downloaded again
        os.makedirs(WALLPAPER_DIR, exist_ok=True)
        path = os.path.join(WALLPAPER_DIR, os.path.basename(tried))
        shutil.move(tried, path)
        return path
    picture = _get(_url(found.group(1), "UHD"), timeout=60)
    if not picture.startswith(b"\xff\xd8\xff"):
        raise Failed("Bing sent something unexpected")
    folder = TRY_DIR if trying else WALLPAPER_DIR
    os.makedirs(folder, exist_ok=True)
    path = os.path.join(folder, picture_id + ".jpg")
    atomic_write_bytes(path, picture)   # the gallery never sees half a picture
    return path


def measure(picture_id: str) -> dict:
    """The look of a picture not downloaded, from Bing's smallest size (a few KB)."""
    found = ID.match(picture_id or "")
    if not found:
        raise Failed("That isn't a Bing picture")
    import tempfile
    sys.path.insert(0, os.path.dirname(os.path.realpath(__file__)))
    import wallpaper
    data = _get(_url(found.group(1), "400x240"))
    with tempfile.TemporaryDirectory(prefix="iro-measure-") as folder:
        path = os.path.join(folder, picture_id + ".jpg")
        with open(path, "wb") as f:
            f.write(data)
        measured = wallpaper.measure_look(path)
    if not measured:
        raise Failed("Couldn't read that picture")
    return measured


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    sub = parser.add_subparsers(dest="command", required=True)
    sub.add_parser("list")
    d = sub.add_parser("download")
    d.add_argument("id")
    d.add_argument("--try", dest="trying", action="store_true", help="into the cache, not ~/Wallpapers")
    m = sub.add_parser("measure", help="the look of a picture, from its smallest size, as JSON")
    m.add_argument("id")
    args = parser.parse_args()
    try:
        if args.command == "list":
            print(json.dumps(listing()))
        elif args.command == "measure":
            print(json.dumps(measure(args.id)))
        else:
            print(download(args.id, args.trying))
    except Failed as e:
        if args.command == "list":
            print(json.dumps({"error": str(e)}))
            return 0
        print(e, file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
