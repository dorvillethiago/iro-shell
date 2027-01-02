"""Tests for theme/shared.py: two computers and the folder between them, all in a temporary folder."""
import contextlib
import importlib.util
import io
import json
import os
import pathlib
import shutil
import tempfile
import unittest
from unittest import mock

SCRIPT = pathlib.Path(__file__).resolve().parent.parent / "theme/shared.py"


class Computer:
    def __init__(self, root, name, cloud):
        self.home = root / name
        (self.home / "Wallpapers").mkdir(parents=True)
        (self.home / ".config/dotfiles").mkdir(parents=True)
        with mock.patch.dict(os.environ, {"HOME": str(self.home)}):
            spec = importlib.util.spec_from_file_location("shared_" + name, SCRIPT)
            self.mod = importlib.util.module_from_spec(spec)
            spec.loader.exec_module(self.mod)
        self.mod.SETTLE = 0
        self.bin = []      # its trash
        self.mod.to_trash = self.into_bin
        self.config = self.home / ".config/dotfiles"
        self.file = self.config / "wallpaper-collections.json"
        self.point(cloud)

    def point(self, cloud):
        (self.config / "settings.json").write_text(json.dumps({"wallpaper_folder": str(cloud)}))

    def add(self, name, data=b"picture"):
        (self.home / "Wallpapers" / name).write_bytes(data)

    def into_bin(self, path):
        os.remove(path)
        self.bin.append(os.path.basename(path))

    def button(self, name):
        """The trash button: the collections first, as the page does."""
        self.sort({n: [p for p in pics if p != name] for n, pics in self.sorted().items()})
        assert self.mod.main(["trash", str(self.home / "Wallpapers" / name)]) == 0

    def uses(self, name):
        (self.home / ".cache/theme").mkdir(parents=True, exist_ok=True)
        (self.home / ".cache/theme/state.json").write_text(json.dumps({"wallpaper": str(self.home / "Wallpapers" / name)}))

    def trash(self, name):
        """Gone by another hand: the file manager, say."""
        (self.home / "Wallpapers" / name).unlink()
        self.sort({n: [p for p in pics if p != name] for n, pics in self.sorted().items()})

    def pictures(self):
        return sorted(os.listdir(self.home / "Wallpapers"))

    def sort(self, collections, **more):
        self.file.write_text(json.dumps({"collections": [{"name": n, "pictures": p} for n, p in collections.items()], "rotates": None, **more}))

    def sorted(self):
        return {c["name"]: c["pictures"] for c in json.loads(self.file.read_text())["collections"]} if self.file.exists() else {}

    def sync(self):
        with contextlib.redirect_stdout(io.StringIO()) as out:
            assert self.mod.main(["sync"]) == 0
        return json.loads(out.getvalue() or "null")


class Case(unittest.TestCase):
    def setUp(self):
        self.root = pathlib.Path(tempfile.mkdtemp(prefix="two computers "))
        self.addCleanup(shutil.rmtree, self.root)
        self.cloud = self.root / "One Drive"
        self.cloud.mkdir()
        self.a, self.b = Computer(self.root, "a", self.cloud), Computer(self.root, "b", self.cloud)
        self.a.mod.use(str(self.cloud))
        self.there = self.cloud / "Iro/Wallpapers"

    def both(self, rounds=2):
        for _ in range(rounds):
            self.a.sync()
            self.b.sync()

    def test_pictures_go_both_ways_and_one_from_a_phone_to_both(self):
        self.a.add("a.jpg", b"from a")
        self.b.add("b.png", b"from b")
        (self.there / "phone.jpg").write_bytes(b"from the phone")
        self.assertEqual(self.a.sync(), {"state": "ok", "got": 1, "gave": 1, "failed": 0})
        self.assertEqual(self.b.sync(), {"state": "ok", "got": 2, "gave": 1, "failed": 0})
        self.a.sync()
        for c in (self.a, self.b):
            self.assertEqual(c.pictures(), ["a.jpg", "b.png", "phone.jpg"])
        self.assertEqual((self.b.home / "Wallpapers/a.jpg").read_bytes(), b"from a")
        self.assertEqual(self.a.sync(), {"state": "ok", "got": 0, "gave": 0, "failed": 0}, "nothing left to do")
        self.assertEqual(sorted(os.listdir(self.there)), ["a.jpg", "b.png", "phone.jpg"], "and nothing half-made")

    def test_a_drive_that_is_not_there_changes_nothing_and_gets_nothing_written_in_its_place(self):
        self.a.add("a.jpg")
        self.a.sort({"Trees": ["a.jpg"]})
        self.both()
        away = self.root / "away"
        self.cloud.rename(away)
        self.cloud.mkdir()    # where it is mounted, empty
        self.a.add("later.jpg")
        self.assertEqual(self.a.sync(), {"state": "missing"})
        self.assertEqual(list(self.cloud.iterdir()), [], "or the drive couldn't be mounted again")
        self.assertEqual((self.a.pictures(), self.a.sorted()), (["a.jpg", "later.jpg"], {"Trees": ["a.jpg"]}))
        self.cloud.rmdir()
        self.assertEqual(self.a.sync(), {"state": "missing"}, "not even the folder")
        away.rename(self.cloud)
        self.both()
        self.assertEqual(self.b.pictures(), ["a.jpg", "later.jpg"])

    def test_a_folder_emptied_from_outside_takes_nothing_from_the_computers(self):
        self.a.add("a.jpg")
        self.a.sort({"Trees": ["a.jpg"]})
        self.both()
        for path in self.there.iterdir():
            path.unlink()
        (self.cloud / "Iro/wallpaper-collections.json").unlink()
        self.both()
        for c in (self.a, self.b):
            self.assertEqual((c.pictures(), c.sorted()), (["a.jpg"], {"Trees": ["a.jpg"]}))

    def test_one_trashed_here_stays_away_here_and_stays_elsewhere_with_its_place(self):
        self.a.add("a.jpg")
        self.a.add("b.jpg")
        self.a.sort({"Trees": ["a.jpg", "b.jpg"]})
        self.both()
        self.a.trash("a.jpg")
        self.both()
        self.assertEqual(self.a.pictures(), ["b.jpg"])
        self.assertEqual(self.b.pictures(), ["a.jpg", "b.jpg"])
        self.assertCountEqual(self.b.sorted()["Trees"], ["a.jpg", "b.jpg"])

    def shared_pictures(self, *names):
        for n in names:
            self.a.add(n, n.encode() * 3)
        self.a.sort({"Trees": list(names)})
        self.both()

    def test_the_trash_button_takes_it_from_the_folder_and_to_the_others_trash(self):
        self.shared_pictures("a.jpg", "b.jpg")
        self.a.button("a.jpg")
        self.both()
        self.assertEqual((self.a.bin, self.b.bin), (["a.jpg"], ["a.jpg"]))
        self.assertEqual(os.listdir(self.there), ["b.jpg"])
        for c in (self.a, self.b):
            self.assertEqual((c.pictures(), c.sorted()), (["b.jpg"], {"Trees": ["b.jpg"]}))
        self.both()
        self.assertEqual(self.b.pictures(), ["b.jpg"], "and it stays away")

    def test_trashed_while_the_drive_was_away_it_goes_once_it_is_back(self):
        self.shared_pictures("a.jpg")
        away = self.root / "away"
        self.cloud.rename(away)
        self.a.button("a.jpg")
        self.both()
        self.assertEqual(self.b.bin, [])
        away.rename(self.cloud)
        self.both()
        self.assertEqual((self.b.bin, os.listdir(self.there)), (["a.jpg"], []))

    def test_the_wallpaper_in_use_elsewhere_waits(self):
        self.shared_pictures("a.jpg", "b.jpg")
        self.b.uses("a.jpg")
        self.a.button("a.jpg")
        self.both()
        self.assertEqual((self.b.bin, self.b.pictures(), os.listdir(self.there)), ([], ["a.jpg", "b.jpg"], ["b.jpg"]))
        self.b.uses("b.jpg")
        self.both()
        self.assertEqual((self.b.bin, self.a.pictures()), (["a.jpg"], ["b.jpg"]))

    def test_another_picture_of_that_name_is_safe(self):
        self.a.add("x.jpg", b"mine")
        self.b.add("x.jpg", b"another one")
        self.both()
        self.b.button("x.jpg")
        self.both()
        self.assertEqual((self.a.bin, self.a.pictures(), os.listdir(self.there)), ([], ["x.jpg"], ["x.jpg"]))

    def test_one_found_again_comes_back_everywhere(self):
        self.shared_pictures("a.jpg")
        self.a.button("a.jpg")
        self.both()
        self.a.add("a.jpg", b"a.jpg" * 3)
        self.both(3)
        self.assertEqual((self.b.pictures(), self.b.bin, self.a.bin), (["a.jpg"], ["a.jpg"], ["a.jpg"]), "trashed once, then back")
        self.a.button("a.jpg")
        self.a.add("a.jpg", b"a.jpg" * 3)
        self.both()
        self.assertEqual((self.b.pictures(), os.listdir(self.there)), (["a.jpg"], ["a.jpg"]), "taken back before the sync")

    def test_a_drive_that_still_shows_it_only_delays(self):
        self.shared_pictures("a.jpg")
        self.a.button("a.jpg")
        self.a.sync()
        (self.there / "a.jpg").write_bytes(b"a.jpg" * 3)    # what b still sees
        self.b.add("new.jpg")
        self.b.sync()
        self.assertEqual(self.b.bin, [])
        (self.there / "a.jpg").unlink()
        self.b.sync()
        self.assertEqual(self.b.bin, ["a.jpg"])

    def test_a_note_ends_when_its_picture_is_added_again(self):
        self.shared_pictures("a.jpg")
        self.a.button("a.jpg")
        self.a.sync()
        self.a.add("a.jpg", b"a.jpg" * 3)
        self.a.sync()       # b was off all the while
        (self.there / "a.jpg").unlink()     # by hand, which deletes nothing elsewhere
        self.b.sync()
        self.assertEqual((self.b.bin, self.b.pictures()), ([], ["a.jpg"]))

    def test_a_computer_that_joins_loses_nothing(self):
        self.a.add("a.jpg", b"same")
        self.a.sync()
        self.a.button("a.jpg")
        self.a.sync()
        self.b.add("a.jpg", b"same")
        self.both()
        self.assertEqual((self.b.bin, self.b.pictures()), ([], ["a.jpg"]))

    def test_notes_that_make_no_sense_trash_nothing_and_are_kept(self):
        self.shared_pictures("a.jpg")
        notes = self.cloud / "Iro/trashed.json"
        for bad in ('{"trashed": [{', '{"trashed": 3}'):
            notes.write_text(bad)
            self.assertEqual(self.b.sync()["state"], "partial")
            self.assertEqual((notes.read_text(), self.b.bin), (bad, []))
        self.a.button("a.jpg")
        self.a.sync()
        notes.write_text('{"trashed": [{"id": "1", "key": "../../x", "size": 1}, {"key": "a.jpg"}, 7]}')
        self.both()
        self.assertEqual(self.b.bin, ["a.jpg"], "passed on once they do")

    def test_when_the_trash_refuses_it_stays_and_is_said(self):
        self.shared_pictures("a.jpg")

        def refuse(path):
            raise self.a.mod.Problem("gio: no trash there")
        with mock.patch.object(self.a.mod, "to_trash", refuse), contextlib.redirect_stderr(io.StringIO()) as err:
            self.assertEqual(self.a.mod.main(["trash", str(self.a.home / "Wallpapers/a.jpg")]), 1)
        self.assertEqual(err.getvalue(), "gio: no trash there\n")
        self.both()
        self.assertEqual(self.b.pictures(), ["a.jpg"])
        self.a.button("a.jpg")
        self.a.sync()

        def refuse_b(path):
            raise self.b.mod.Problem("no")
        with mock.patch.object(self.b.mod, "to_trash", refuse_b):
            self.assertEqual(self.b.sync()["state"], "partial")
        self.b.sync()
        self.assertEqual(self.b.bin, ["a.jpg"], "tried again")

    def test_one_gone_everywhere_can_come_back(self):
        self.a.add("a.jpg")
        self.both()
        self.a.trash("a.jpg")
        self.b.trash("a.jpg")
        (self.there / "a.jpg").unlink()
        self.both()
        self.a.add("a.jpg")
        self.both()
        self.assertEqual(self.b.pictures(), ["a.jpg"])

    def test_two_pictures_with_one_name_are_both_left_alone(self):
        self.a.add("IMG.jpg", b"mine")
        self.b.add("img.jpg", b"another one")
        self.both()
        self.assertEqual((self.a.home / "Wallpapers/IMG.jpg").read_bytes(), b"mine")
        self.assertEqual((self.b.home / "Wallpapers/img.jpg").read_bytes(), b"another one")
        self.assertEqual(os.listdir(self.there), ["IMG.jpg"])

    def test_what_is_not_a_whole_picture_stays_where_it_is(self):
        self.a.add("empty.jpg", b"")
        self.a.add(".hidden.jpg")
        self.a.add("notes.txt")
        self.a.add("good.jpg")
        self.a.add(os.listdir(self.a.mod.SHIPPED)[0])    # comes with every Iro
        self.assertEqual(self.a.sync(), {"state": "partial", "got": 0, "gave": 1, "failed": 1})
        self.assertEqual(os.listdir(self.there), ["good.jpg"])
        real = shutil.copyfile

        def cut(source, dest):
            real(source, dest)
            os.truncate(dest, 2)
        self.a.add("cut.jpg")
        with mock.patch.object(self.a.mod.shutil, "copyfile", cut):
            self.a.sync()
        self.assertEqual(os.listdir(self.there), ["good.jpg"], "a copy cut short is no copy")
        self.a.sync()
        self.assertIn("cut.jpg", os.listdir(self.there), "and is tried again")

    def test_a_copy_never_lands_on_a_picture_that_came_meanwhile(self):
        self.a.add("a.jpg", b"new")
        (self.there / "a.jpg").write_bytes(b"came first")
        self.assertFalse(self.a.mod.copy(str(self.a.home / "Wallpapers/a.jpg"), str(self.there / "a.jpg")))
        self.assertEqual((self.there / "a.jpg").read_bytes(), b"came first")

    def test_its_picture_folder_removed_is_filled_again(self):
        self.a.add("a.jpg")
        self.both()
        shutil.rmtree(self.there)
        self.both()
        self.assertEqual(os.listdir(self.there), ["a.jpg"])

    def test_a_full_drive_is_said_and_the_rest_goes_on(self):
        self.a.add("a.jpg")
        self.a.add("b.jpg")
        (self.there / "c.jpg").write_bytes(b"x")
        real = self.a.mod.copy

        def full(source, dest):
            if dest.startswith(str(self.cloud)):
                raise OSError(28, "No space left on device")
            return real(source, dest)
        with mock.patch.object(self.a.mod, "copy", full):
            self.assertEqual(self.a.sync(), {"state": "partial", "got": 1, "gave": 0, "failed": 1})

    def test_collections_made_on_both_come_together(self):
        for c in (self.a, self.b):
            c.add("x.jpg")
        self.a.sort({"Trees": ["x.jpg"], "Mine": ["x.jpg"]}, rotates="Mine")
        self.b.sort({"trees": ["y.jpg"], "Theirs": []}, rotates="")
        self.both()
        self.assertEqual(self.a.sorted(), {"Trees": ["y.jpg", "x.jpg"], "Mine": ["x.jpg"], "Theirs": []})
        self.assertEqual({k.lower(): sorted(v) for k, v in self.b.sorted().items()}, {"trees": ["x.jpg", "y.jpg"], "theirs": [], "mine": ["x.jpg"]})
        self.assertEqual([json.loads(c.file.read_text())["rotates"] for c in (self.a, self.b)], ["Mine", ""], "each its own")
        self.assertNotIn("rotates", json.loads((self.cloud / "Iro/wallpaper-collections.json").read_text()))

    def test_taking_out_renaming_and_deleting_reach_the_other(self):
        for c in (self.a, self.b):
            c.add("x.jpg")
            c.add("y.jpg")
        self.a.sort({"Trees": ["x.jpg", "y.jpg"], "Old": ["x.jpg"], "Gone": ["y.jpg"]})
        self.both()
        self.b.sort(self.b.sorted(), rotates="Old")
        self.a.sort({"Trees": ["y.jpg"], "New": ["x.jpg"]})
        self.both()
        self.assertEqual(self.b.sorted(), {"Trees": ["y.jpg"], "New": ["x.jpg"]})
        self.assertEqual(json.loads(self.b.file.read_text())["rotates"], "New", "it goes on rotating")
        self.assertEqual(self.a.sorted(), {"Trees": ["y.jpg"], "New": ["x.jpg"]}, "nothing comes back")

    def test_one_deleted_there_and_added_to_here_stays(self):
        self.a.add("x.jpg")
        self.a.sort({"Trees": ["x.jpg"]})
        self.both()
        self.a.sort({})
        self.b.add("z.jpg")
        self.b.sort({"Trees": ["z.jpg", "x.jpg"]})
        self.both()
        self.assertEqual(self.a.sorted(), {"Trees": ["z.jpg", "x.jpg"]})

    def test_collections_that_make_no_sense_are_left_as_they_are(self):
        self.a.sort({"Trees": ["x.jpg"]})
        self.both()
        shared = self.cloud / "Iro/wallpaper-collections.json"
        for broken in (shared, self.a.file):
            good = broken.read_text()
            broken.write_text('{"collections": [{"na')
            self.assertEqual(self.a.sync()["state"], "partial")
            self.assertEqual(broken.read_text(), '{"collections": [{"na')
            broken.write_text(good)
        self.assertEqual(self.a.sorted(), {"Trees": ["x.jpg"]})

    def test_the_stars_of_before_come_along(self):
        (self.a.config / "wallpaper-favorites.json").write_text('{"favorites": ["s.jpg"]}')
        self.b.sort({"Trees": []})
        self.b.sync()
        self.both()
        self.assertEqual(self.a.sorted(), {"Favorites": ["s.jpg"], "Trees": []})
        self.assertEqual(self.b.sorted(), {"Trees": [], "Favorites": ["s.jpg"]})

    def test_another_folder_starts_afresh(self):
        self.a.add("a.jpg")
        self.both()
        other = self.root / "other"
        other.mkdir()
        self.a.mod.use(str(other))
        self.a.point(other)
        self.a.sync()
        self.assertEqual(os.listdir(other / "Iro/Wallpapers"), ["a.jpg"])

    def test_choosing_makes_the_folder_or_says_why_not(self):
        home = self.a.home
        (home / "Cloud").mkdir()
        self.assertEqual(self.a.mod.use(str(home / "Cloud")), "~/Cloud")
        self.assertEqual(self.a.mod.use(str(home / "Cloud/Iro")), "~/Cloud", "the Iro folder itself")
        self.assertTrue((home / "Cloud/Iro/Wallpapers").is_dir())
        for bad in (home / "nowhere", home / "Wallpapers", home / ".config/dotfiles"):
            with self.assertRaises(self.a.mod.Problem):
                self.a.mod.use(str(bad))
        self.assertEqual(self.a.pictures(), [])

    def test_off_does_nothing_and_a_second_one_does_not_wait(self):
        self.a.point("")
        self.assertEqual(self.a.sync(), {"state": "off"})
        self.a.point(self.cloud)
        self.a.add("a.jpg")
        import fcntl
        with open(self.a.mod.LAST + ".lock", "a") as lock:
            fcntl.flock(lock, fcntl.LOCK_EX)
            self.assertIsNone(self.a.sync())
        self.assertEqual(os.listdir(self.there), [])


if __name__ == "__main__":
    unittest.main()
